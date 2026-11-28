#!/usr/bin/env bash
# Famliq server step (28 Nov 2026): database updates —
# V1 shell (names, members, activity, feedback, account deletion) and the family Calendar.
# Safe to run twice: each migration is applied once and recorded in public.famliq_migrations.
main() {
exec 2>&1
set -Eeuo pipefail
cd /opt/famliq
trap 'echo "!! DATABASE UPDATE STOPPED at line $LINENO (nothing half-applied: each migration runs in one transaction)"' ERR
echo "== Famliq database update"
psql_() { docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 "$@"; }
psql_ -qc "create table if not exists public.famliq_migrations(name text primary key, applied_at timestamptz default now()); revoke all on public.famliq_migrations from anon, authenticated;"
apply() {  # apply NAME  (SQL on stdin)
  local n="$1" f; f="$(mktemp)"; cat > "$f"
  if psql_ -tAc "select 1 from public.famliq_migrations where name='$n'" | grep -q 1; then
    echo "   skip $n (already applied)"
  else
    psql_ -q < "$f"
    psql_ -qc "insert into public.famliq_migrations(name) values ('$n')"
    echo "   applied $n"
  fi
  mkdir -p /root/famliq-setup/migrations && cp "$f" "/root/famliq-setup/migrations/$n" && rm -f "$f"
}
apply 20261128000100_famliq_profiles_activity.sql <<'SQL'
-- Famliq V1 shell: names, member list, activity times, feedback, account deletion.
begin;

-- ST7 Edit profile: the name the family sees. Each adult can read only their own row;
-- other members' names are exposed through famliq_members() to fellow members only.
create table public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (length(btrim(display_name)) between 1 and 40),
  updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
revoke all on public.profiles from public, anon, authenticated;
grant select on public.profiles to authenticated;
create policy own_profile on public.profiles for select to authenticated
  using (user_id = (select auth.uid()));

-- ST1 Notifications: when things happened.
alter table public.circle_members add column joined_at timestamptz not null default now();
alter table public.family_tasks add column created_at timestamptz not null default now();
alter table public.family_tasks add column responded_at timestamptz;

create function public.set_famliq_name(p_name text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 40 then
    raise exception 'Enter a name between 1 and 40 characters';
  end if;
  insert into public.profiles(user_id, display_name) values (auth.uid(), btrim(p_name))
  on conflict (user_id) do update set display_name = excluded.display_name, updated_at = now();
end $$;

-- ST5 Family members: every member sees names and roles; emails only for yourself, or for everyone if you own the family.
create function public.famliq_members(p_circle uuid)
returns table(user_id uuid, display_name text, email text, is_owner boolean, joined_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select m.user_id, p.display_name,
         case when c.owner_id = auth.uid() or m.user_id = auth.uid() then u.email::text end,
         m.user_id = c.owner_id, m.joined_at
  from public.circle_members m
  join public.circles c on c.id = m.circle_id
  join auth.users u on u.id = m.user_id
  left join public.profiles p on p.user_id = m.user_id
  where m.circle_id = p_circle and public.is_ayora_circle_member(p_circle)
  order by (m.user_id = c.owner_id) desc, m.joined_at, m.user_id;
$$;

-- Pickups with their activity times (ayora_briefing stays as is for older app builds).
create function public.famliq_pickups(p_circle uuid)
returns table(id uuid, title text, status text, assignee_id uuid, local_due text, created_at timestamptz, responded_at timestamptz)
language sql stable security invoker set search_path = '' as $$
  select t.id, t.title, t.status, t.assignee_id,
         to_char(t.due_at at time zone c.timezone, 'YYYY-MM-DD HH24:MI'), t.created_at, t.responded_at
  from public.family_tasks t join public.circles c on c.id = t.circle_id
  where t.circle_id = p_circle order by t.due_at, t.id;
$$;

create or replace function public.respond_ayora_task(p_task uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_accept is null then raise exception 'Choose accept or decline'; end if;
  update public.family_tasks
     set status = case when p_accept then 'Accepted' else 'Declined' end, responded_at = now()
   where id = p_task and assignee_id = auth.uid() and status = 'Pending';
  if not found then raise exception 'Pending assignment unavailable'; end if;
end $$;

-- ST10 Help & feedback: write-only; the team reads it in Studio.
create table public.famliq_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  message text not null check (length(btrim(message)) between 1 and 2000),
  created_at timestamptz not null default now()
);
alter table public.famliq_feedback enable row level security;
revoke all on public.famliq_feedback from public, anon, authenticated;

create function public.send_famliq_feedback(p_message text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  if p_message is null or length(btrim(p_message)) not between 1 and 2000 then
    raise exception 'Write between 1 and 2000 characters';
  end if;
  if (select count(*) from public.famliq_feedback
       where user_id = auth.uid() and created_at > now() - interval '1 hour') >= 10 then
    raise exception 'Too many messages. Try again later';
  end if;
  insert into public.famliq_feedback(user_id, message) values (auth.uid(), btrim(p_message));
end $$;

-- ST13 Delete account: removes families you own (with their pickups and invitations),
-- your pickups and memberships elsewhere, your profile, and your sign-in.
create function public.delete_famliq_account() returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Sign in first'; end if;
  delete from public.circles where owner_id = me;
  delete from public.family_tasks where assignee_id = me;
  delete from public.circle_members where user_id = me;
  delete from auth.users where id = me;
end $$;

revoke execute on function public.set_famliq_name(text), public.famliq_members(uuid), public.famliq_pickups(uuid),
  public.send_famliq_feedback(text), public.delete_famliq_account() from public, anon, authenticated;
grant execute on function public.set_famliq_name(text), public.famliq_members(uuid), public.famliq_pickups(uuid),
  public.send_famliq_feedback(text), public.delete_famliq_account() to authenticated;

commit;
SQL
apply 20261128000200_famliq_calendar.sql <<'SQL'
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
SQL
# Account deletion removes the sign-in row in auth.users, which needs delete rights there.
if [ "$(psql_ -tAc "select has_table_privilege('postgres','auth.users','DELETE')")" = "t" ]; then
  echo "   account deletion: ready"
else
  docker exec supabase-db psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -qc \
    "alter function public.delete_famliq_account() owner to supabase_admin"
  echo "   account deletion: ready (runs as supabase_admin)"
fi
psql_ -tAc "select '   migrations applied: ' || string_agg(name, ', ' order by name) from public.famliq_migrations"
docker compose restart rest >/dev/null 2>&1 || true   # reload the API's view of new functions
sleep 5
trap - ERR
set +e
echo
}
main </dev/null
