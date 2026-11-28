#!/usr/bin/env bash
# Famliq server step (28 Nov 2026): database update for the V1 app shell —
# member names, member list, activity times, in-app feedback, account deletion.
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
