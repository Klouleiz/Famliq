-- Famliq Calendar (CA1–CA7): shared family events in the family's timezone.
begin;

create table public.family_events (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 120),
  category text not null default 'family'
    check (category in ('family','school','sports','health','work','other')),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  all_day boolean not null default false,
  location text check (location is null or length(location) <= 120),
  notes text check (notes is null or length(notes) <= 1000),
  driver_id uuid references auth.users(id) on delete set null,
  for_ids uuid[] not null default '{}',
  repeat text not null default 'none' check (repeat in ('none','weekly')),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at >= starts_at)
);
create index family_events_circle_start on public.family_events(circle_id, starts_at);

alter table public.family_events enable row level security;
revoke all on public.family_events from public, anon, authenticated;
grant select on public.family_events to authenticated;
create policy event_visibility on public.family_events for select to authenticated
  using (public.is_ayora_circle_member(circle_id));

-- Every event of a family, with start and end as family wall time ('YYYY-MM-DD HH24:MI').
-- Weekly events are returned once; the app repeats them.
create function public.famliq_events(p_circle uuid)
returns table(id uuid, title text, category text, local_start text, local_end text, all_day boolean,
              location text, notes text, driver_id uuid, for_ids uuid[], repeat text, created_by uuid)
language sql stable security invoker set search_path = '' as $$
  select e.id, e.title, e.category,
         to_char(e.starts_at at time zone c.timezone, 'YYYY-MM-DD HH24:MI'),
         to_char(e.ends_at at time zone c.timezone, 'YYYY-MM-DD HH24:MI'),
         e.all_day, e.location, e.notes, e.driver_id, e.for_ids, e.repeat, e.created_by
  from public.family_events e join public.circles c on c.id = e.circle_id
  where e.circle_id = p_circle
  order by e.starts_at, e.id
  limit 2000;
$$;

-- The family's current wall time, so "Today" and "in 2h" are right even when the phone is in another timezone.
create function public.famliq_family_now(p_circle uuid) returns text
language sql stable security invoker set search_path = '' as $$
  select to_char(now() at time zone c.timezone, 'YYYY-MM-DD HH24:MI:SS')
  from public.circles c where c.id = p_circle;
$$;

-- Create (p_event null) or edit an event. Any member can add; only its creator or the organizer can edit.
create function public.save_famliq_event(
  p_circle uuid, p_event uuid, p_title text, p_category text,
  p_local_start timestamp, p_local_end timestamp, p_all_day boolean,
  p_location text, p_notes text, p_driver uuid, p_for uuid[], p_repeat text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare tz text; owner uuid; event_id uuid;
begin
  select timezone, owner_id into tz, owner from public.circles where id = p_circle;
  if not found or not public.is_ayora_circle_member(p_circle) then
    raise exception 'Family unavailable';
  end if;
  if p_title is null or length(btrim(p_title)) not between 1 and 120 then
    raise exception 'Give the event a title (up to 120 characters)';
  end if;
  if coalesce(p_category, 'family') not in ('family','school','sports','health','work','other') then
    raise exception 'Choose a valid category';
  end if;
  if p_local_start is null or p_local_end is null or p_local_end < p_local_start then
    raise exception 'The event must end after it starts';
  end if;
  if p_local_end - p_local_start > interval '14 days' then
    raise exception 'Events can last up to 14 days';
  end if;
  if coalesce(p_repeat, 'none') not in ('none','weekly') then
    raise exception 'Choose a valid repeat';
  end if;
  if p_driver is not null and not exists (
       select 1 from public.circle_members where circle_id = p_circle and user_id = p_driver) then
    raise exception 'The driver must be in the family';
  end if;
  if exists (select unnest(coalesce(p_for, '{}'))
             except select user_id from public.circle_members where circle_id = p_circle) then
    raise exception 'Everyone the event is for must be in the family';
  end if;

  if p_event is null then
    insert into public.family_events(circle_id, title, category, starts_at, ends_at, all_day, location, notes,
                                     driver_id, for_ids, repeat, created_by)
    values (p_circle, btrim(p_title), coalesce(p_category, 'family'),
            p_local_start at time zone tz, p_local_end at time zone tz, coalesce(p_all_day, false),
            nullif(btrim(coalesce(p_location, '')), ''), nullif(btrim(coalesce(p_notes, '')), ''),
            p_driver, coalesce(p_for, '{}'), coalesce(p_repeat, 'none'), auth.uid())
    returning id into event_id;
  else
    update public.family_events set
      title = btrim(p_title), category = coalesce(p_category, 'family'),
      starts_at = p_local_start at time zone tz, ends_at = p_local_end at time zone tz,
      all_day = coalesce(p_all_day, false),
      location = nullif(btrim(coalesce(p_location, '')), ''), notes = nullif(btrim(coalesce(p_notes, '')), ''),
      driver_id = p_driver, for_ids = coalesce(p_for, '{}'), repeat = coalesce(p_repeat, 'none'),
      updated_at = now()
    where id = p_event and circle_id = p_circle and (created_by = auth.uid() or owner = auth.uid())
    returning id into event_id;
    if event_id is null then raise exception 'Only the person who added this event or the organizer can change it'; end if;
  end if;
  return event_id;
end $$;

create function public.delete_famliq_event(p_event uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.family_events e using public.circles c
  where e.id = p_event and c.id = e.circle_id and (e.created_by = auth.uid() or c.owner_id = auth.uid());
  if not found then raise exception 'Only the person who added this event or the organizer can delete it'; end if;
end $$;

-- Account deletion also clears this person from events in other families.
create or replace function public.delete_famliq_account() returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Sign in first'; end if;
  delete from public.circles where owner_id = me;
  delete from public.family_tasks where assignee_id = me;
  update public.family_events set for_ids = array_remove(for_ids, me) where me = any(for_ids);
  delete from public.circle_members where user_id = me;
  delete from auth.users where id = me;
end $$;

revoke execute on function public.famliq_events(uuid), public.famliq_family_now(uuid),
  public.save_famliq_event(uuid,uuid,text,text,timestamp,timestamp,boolean,text,text,uuid,uuid[],text),
  public.delete_famliq_event(uuid) from public, anon, authenticated;
grant execute on function public.famliq_events(uuid), public.famliq_family_now(uuid),
  public.save_famliq_event(uuid,uuid,text,text,timestamp,timestamp,boolean,text,text,uuid,uuid[],text),
  public.delete_famliq_event(uuid) to authenticated;

commit;
