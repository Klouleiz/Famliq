begin;
create table public.circles (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 80),
  timezone text not null,
  owner_id uuid not null references auth.users(id)
);
create table public.circle_members (
  circle_id uuid references public.circles on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  primary key (circle_id,user_id)
);
create table public.circle_invites (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  email text not null,
  expires_at timestamptz not null default (now() + interval '48 hours'),
  accepted_at timestamptz,
  accepted_by uuid references auth.users(id) on delete set null,
  revoked_at timestamptz
);
create table public.family_tasks (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  assignee_id uuid not null,
  title text not null check (length(btrim(title)) between 1 and 120),
  due_at timestamptz not null,
  status text not null default 'Pending' check (status in ('Pending','Accepted','Declined')),
  foreign key (circle_id,assignee_id) references public.circle_members(circle_id,user_id)
);

alter table public.circles enable row level security;
alter table public.circle_members enable row level security;
alter table public.circle_invites enable row level security;
alter table public.family_tasks enable row level security;
revoke all on public.circles, public.circle_members, public.circle_invites, public.family_tasks from public, anon, authenticated;
grant select on public.circles, public.circle_members, public.circle_invites, public.family_tasks to authenticated;

create policy own_membership on public.circle_members for select to authenticated
using (user_id = (select auth.uid()) or exists (
  select 1 from public.circles c where c.id = circle_id and c.owner_id = (select auth.uid())
));
-- The helper bypasses membership RLS to avoid policy recursion. It checks only the caller.
create function public.is_ayora_circle_member(p_circle uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.circle_members where circle_id=p_circle and user_id=auth.uid());
$$;
create policy circle_visibility on public.circles for select to authenticated
using (public.is_ayora_circle_member(id));
create policy task_visibility on public.family_tasks for select to authenticated
using (public.is_ayora_circle_member(circle_id));
create policy invitation_owner_visibility on public.circle_invites for select to authenticated
using (exists (select 1 from public.circles c where c.id=circle_id and c.owner_id=(select auth.uid())));

create function public.create_ayora_circle(p_name text, p_timezone text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare new_circle uuid;
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  if not exists(select 1 from pg_catalog.pg_timezone_names where name=p_timezone) then
    raise exception 'Choose a valid timezone';
  end if;
  insert into public.circles(name,timezone,owner_id)
    values (btrim(p_name),p_timezone,auth.uid()) returning id into new_circle;
  insert into public.circle_members values (new_circle,auth.uid());
  return new_circle;
end $$;

create function public.create_ayora_invite(p_circle uuid, p_email text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare invite_id uuid;
begin
  if not exists(select 1 from public.circles where id=p_circle and owner_id=auth.uid()) then
    raise exception 'Only the circle owner can invite';
  end if;
  if p_email is null or length(p_email)>254 or btrim(p_email) !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then
    raise exception 'Enter a valid email address';
  end if;
  insert into public.circle_invites(circle_id,email)
    values(p_circle,lower(btrim(p_email))) returning id into invite_id;
  return invite_id;
end $$;

create function public.accept_ayora_invite(p_invite uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare target_circle uuid;
begin
  update public.circle_invites i set accepted_at=now(), accepted_by=auth.uid()
  from auth.users u
  where i.id=p_invite and i.accepted_at is null and i.revoked_at is null
    and i.expires_at > statement_timestamp() and u.id=auth.uid()
    and u.email_confirmed_at is not null and lower(u.email)=i.email
  returning i.circle_id into target_circle;
  if not found then raise exception 'Invitation is unavailable for this account'; end if;
  insert into public.circle_members values(target_circle,auth.uid()) on conflict do nothing;
  return target_circle;
end $$;

create function public.revoke_ayora_invite(p_invite uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.circle_invites i set revoked_at=now()
  from public.circles c where i.id=p_invite and i.circle_id=c.id
    and c.owner_id=auth.uid() and i.accepted_at is null and i.revoked_at is null;
  if not found then raise exception 'Pending invitation unavailable'; end if;
end $$;

create function public.assign_ayora_task(p_circle uuid, p_assignee uuid, p_title text, p_local_due timestamp) returns uuid
language plpgsql security definer set search_path = '' as $$
declare family_timezone text; task_id uuid;
begin
  select timezone into family_timezone from public.circles where id=p_circle and owner_id=auth.uid();
  if not found then raise exception 'Only the circle owner can assign tasks'; end if;
  if not exists(select 1 from public.circle_members where circle_id=p_circle and user_id=p_assignee) then
    raise exception 'Choose a circle member';
  end if;
  insert into public.family_tasks(circle_id,assignee_id,title,due_at)
    values(p_circle,p_assignee,btrim(p_title),p_local_due at time zone family_timezone) returning id into task_id;
  return task_id;
end $$;

create function public.respond_ayora_task(p_task uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_accept is null then raise exception 'Choose accept or decline'; end if;
  update public.family_tasks set status=case when p_accept then 'Accepted' else 'Declined' end
    where id=p_task and assignee_id=auth.uid() and status='Pending';
  if not found then raise exception 'Pending assignment unavailable'; end if;
end $$;

create function public.ayora_briefing(p_circle uuid)
returns table(id uuid, title text, status text, assignee_id uuid, local_due text)
language sql stable security invoker set search_path = '' as $$
  select t.id,t.title,t.status,t.assignee_id,to_char(t.due_at at time zone c.timezone,'YYYY-MM-DD HH24:MI')
  from public.family_tasks t join public.circles c on c.id=t.circle_id
  where t.circle_id=p_circle order by t.due_at,t.id;
$$;

revoke execute on function public.is_ayora_circle_member(uuid), public.create_ayora_circle(text,text),
  public.create_ayora_invite(uuid,text), public.accept_ayora_invite(uuid), public.revoke_ayora_invite(uuid),
  public.assign_ayora_task(uuid,uuid,text,timestamp), public.respond_ayora_task(uuid,boolean),
  public.ayora_briefing(uuid) from public, anon, authenticated;
grant execute on function public.is_ayora_circle_member(uuid), public.create_ayora_circle(text,text),
  public.create_ayora_invite(uuid,text), public.accept_ayora_invite(uuid), public.revoke_ayora_invite(uuid),
  public.assign_ayora_task(uuid,uuid,text,timestamp), public.respond_ayora_task(uuid,boolean),
  public.ayora_briefing(uuid) to authenticated;
commit;
