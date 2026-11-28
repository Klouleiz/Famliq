#!/usr/bin/env bash
# Famliq server step (28 Nov 2026): database updates —
# V1 shell (names, members, activity, feedback, account deletion), the family Calendar, and the Vault.
# Safe to run twice: each migration is applied once and recorded in public.famliq_migrations.
main() {
exec 2>&1
set -Eeuo pipefail
cd /opt/famliq
trap 'echo "!! DATABASE UPDATE STOPPED at line $LINENO (nothing half-applied: each migration runs in one transaction)"' ERR
echo "== Famliq database update"
psql_() { docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 "$@"; }
psql_ -qc "create table if not exists public.famliq_migrations(name text primary key, applied_at timestamptz default now()); revoke all on public.famliq_migrations from anon, authenticated;"
apply() {  # apply NAME [DB_USER]  (SQL on stdin)
  local n="$1" u="${2:-postgres}" f; f="$(mktemp)"; cat > "$f"
  if psql_ -tAc "select 1 from public.famliq_migrations where name='$n'" | grep -q 1; then
    echo "   skip $n (already applied)"
  else
    docker exec -i supabase-db psql -U "$u" -d postgres -v ON_ERROR_STOP=1 -q < "$f"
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
apply 20261128000300_famliq_vault.sql <<'SQL'
-- Famliq Vault (VA1–VA7, VA12, VA13): family documents with expiry and visibility.
-- Files live in the private Storage bucket 'vault' at '<family id>/<document id>/<file name>';
-- the Storage rules are in 20261128000301_famliq_vault_storage.sql (applied as supabase_admin).
begin;

create table public.vault_documents (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 120),
  folder text not null check (folder in ('ids','medical','school','home','bills','warranties')),
  belongs_to uuid references auth.users(id) on delete set null,
  expires_on date,
  doc_number text check (doc_number is null or length(doc_number) <= 64),
  notes text check (notes is null or length(notes) <= 1000),
  visibility text not null default 'family' check (visibility in ('family','private')),
  remind boolean not null default true,
  storage_path text unique,
  mime_type text,
  size_bytes integer check (size_bytes is null or size_bytes between 1 and 20971520),
  original_name text check (original_name is null or length(original_name) <= 200),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index vault_documents_circle on public.vault_documents(circle_id, folder);

alter table public.vault_documents enable row level security;
revoke all on public.vault_documents from public, anon, authenticated;
grant select on public.vault_documents to authenticated;
-- 'family' documents: everyone in the family. 'private': only the person who added it.
create policy vault_visibility on public.vault_documents for select to authenticated
  using (public.is_ayora_circle_member(circle_id) and (visibility = 'family' or created_by = (select auth.uid())));

-- VA5 — create (p_doc null) or edit details. The creator can edit; the organizer can edit family documents.
create function public.save_vault_document(
  p_circle uuid, p_doc uuid, p_title text, p_folder text, p_belongs_to uuid, p_expires_on date,
  p_doc_number text, p_notes text, p_visibility text, p_remind boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare owner uuid; doc_id uuid; me uuid := auth.uid();
begin
  select owner_id into owner from public.circles where id = p_circle;
  if not found or not public.is_ayora_circle_member(p_circle) then raise exception 'Family unavailable'; end if;
  if p_title is null or length(btrim(p_title)) not between 1 and 120 then
    raise exception 'Give the document a name (up to 120 characters)';
  end if;
  if p_folder is null or p_folder not in ('ids','medical','school','home','bills','warranties') then
    raise exception 'Choose a folder';
  end if;
  if coalesce(p_visibility, 'family') not in ('family','private') then raise exception 'Choose who can see it'; end if;
  if p_belongs_to is not null and not exists (
       select 1 from public.circle_members where circle_id = p_circle and user_id = p_belongs_to) then
    raise exception 'The document must belong to someone in the family';
  end if;
  if p_expires_on is not null and p_expires_on not between date '2000-01-01' and date '2100-12-31' then
    raise exception 'Check the expiry date';
  end if;
  if p_doc_number is not null and length(btrim(p_doc_number)) > 64 then raise exception 'Document number is too long'; end if;

  if p_doc is null then
    insert into public.vault_documents(circle_id, title, folder, belongs_to, expires_on, doc_number, notes,
                                       visibility, remind, created_by)
    values (p_circle, btrim(p_title), p_folder, p_belongs_to, p_expires_on,
            nullif(btrim(coalesce(p_doc_number, '')), ''), nullif(btrim(coalesce(p_notes, '')), ''),
            coalesce(p_visibility, 'family'), coalesce(p_remind, true), me)
    returning id into doc_id;
  else
    update public.vault_documents d set
      title = btrim(p_title), folder = p_folder, belongs_to = p_belongs_to, expires_on = p_expires_on,
      doc_number = nullif(btrim(coalesce(p_doc_number, '')), ''), notes = nullif(btrim(coalesce(p_notes, '')), ''),
      -- only the person who added it can make it private (or family) again
      visibility = case when d.created_by = me then coalesce(p_visibility, 'family') else d.visibility end,
      remind = coalesce(p_remind, true), updated_at = now()
    where d.id = p_doc and d.circle_id = p_circle
      and (d.created_by = me or (owner = me and d.visibility = 'family'))
    returning d.id into doc_id;
    if doc_id is null then raise exception 'Only the person who added this document or the organizer can change it'; end if;
  end if;
  return doc_id;
end $$;

-- After the upload succeeds, record the file on the document (once).
create function public.attach_vault_file(p_doc uuid, p_path text, p_mime text, p_size integer, p_name text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_mime is null or p_mime not in ('image/jpeg','image/png','image/webp','image/heic','image/heif','application/pdf') then
    raise exception 'Use a photo or a PDF';
  end if;
  if p_size is null or p_size not between 1 and 20971520 then raise exception 'Files can be up to 20 MB'; end if;
  update public.vault_documents d
     set storage_path = p_path, mime_type = p_mime, size_bytes = p_size, original_name = left(p_name, 200), updated_at = now()
   where d.id = p_doc and d.created_by = auth.uid() and d.storage_path is null
     and p_path like d.circle_id::text || '/' || d.id::text || '/%' and p_path !~ '\.\.';
  if not found then raise exception 'Document unavailable'; end if;
end $$;

revoke execute on function public.save_vault_document(uuid,uuid,text,text,uuid,date,text,text,text,boolean),
  public.attach_vault_file(uuid,text,text,integer,text) from public, anon, authenticated;
grant execute on function public.save_vault_document(uuid,uuid,text,text,uuid,date,text,text,text,boolean),
  public.attach_vault_file(uuid,text,text,integer,text) to authenticated;

commit;
SQL
apply 20261128000301_famliq_vault_storage.sql supabase_admin <<'SQL'
-- Famliq Vault storage rules. Applied as supabase_admin: it creates policies on storage.objects
-- and functions that check storage before deleting documents or accounts.
begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('vault', 'vault', false, 20971520,
        array['image/jpeg','image/png','image/webp','image/heic','image/heif','application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
                               allowed_mime_types = excluded.allowed_mime_types;

-- Who can open a stored file: the same people who can see its document,
-- plus the uploader while the document is still waiting for its file.
create function public.vault_can_read(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.vault_documents d
    where public.is_ayora_circle_member(d.circle_id)
      and ((d.storage_path = p_name and (d.visibility = 'family' or d.created_by = auth.uid()))
        or (d.storage_path is null and d.created_by = auth.uid()
            and p_name like d.circle_id::text || '/' || d.id::text || '/%')));
$$;

-- Upload only into a document you created that has no file yet.
create function public.vault_can_upload(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_name !~ '\.\.' and exists (
    select 1 from public.vault_documents d
    where d.created_by = auth.uid() and d.storage_path is null
      and public.is_ayora_circle_member(d.circle_id)
      and p_name like d.circle_id::text || '/' || d.id::text || '/%');
$$;

-- Delete: the person who added it, or the organizer for family documents.
create function public.vault_can_delete(p_name text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.vault_documents d join public.circles c on c.id = d.circle_id
    where (d.storage_path = p_name
           or (d.storage_path is null and p_name like d.circle_id::text || '/' || d.id::text || '/%'))
      and (d.created_by = auth.uid() or (c.owner_id = auth.uid() and d.visibility = 'family')));
$$;

revoke execute on function public.vault_can_read(text), public.vault_can_upload(text), public.vault_can_delete(text)
  from public, anon;
grant execute on function public.vault_can_read(text), public.vault_can_upload(text), public.vault_can_delete(text)
  to authenticated;

drop policy if exists famliq_vault_read on storage.objects;
drop policy if exists famliq_vault_upload on storage.objects;
drop policy if exists famliq_vault_delete on storage.objects;
create policy famliq_vault_read on storage.objects for select to authenticated
  using (bucket_id = 'vault' and public.vault_can_read(name));
create policy famliq_vault_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'vault' and public.vault_can_upload(name));
create policy famliq_vault_delete on storage.objects for delete to authenticated
  using (bucket_id = 'vault' and public.vault_can_delete(name));

-- Delete a document only after its file is gone from Storage (no orphaned files on the server).
create function public.delete_vault_document(p_doc uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare path text;
begin
  select d.storage_path into path from public.vault_documents d join public.circles c on c.id = d.circle_id
   where d.id = p_doc and (d.created_by = auth.uid() or (c.owner_id = auth.uid() and d.visibility = 'family'));
  if not found then raise exception 'Only the person who added this document or the organizer can delete it'; end if;
  if path is not null and exists (select 1 from storage.objects where bucket_id = 'vault' and name = path) then
    raise exception 'Remove the file first';
  end if;
  delete from public.vault_documents where id = p_doc;
end $$;
revoke execute on function public.delete_vault_document(uuid) from public, anon, authenticated;
grant execute on function public.delete_vault_document(uuid) to authenticated;

-- Account deletion: the app removes your Vault files first; this refuses if any would be left behind.
create or replace function public.delete_famliq_account() returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Sign in first'; end if;
  if exists (
    select 1 from public.vault_documents d join public.circles c on c.id = d.circle_id
    join storage.objects o on o.bucket_id = 'vault' and o.name = d.storage_path
    where d.created_by = me or c.owner_id = me) then
    raise exception 'VAULT_FILES_LEFT';
  end if;
  delete from public.circles where owner_id = me;
  delete from public.family_tasks where assignee_id = me;
  update public.family_events set for_ids = array_remove(for_ids, me) where me = any(for_ids);
  delete from public.circle_members where user_id = me;
  delete from auth.users where id = me;
end $$;
-- Runs as supabase_admin so it can check Storage and remove the sign-in row.
alter function public.delete_famliq_account() owner to supabase_admin;
revoke execute on function public.delete_famliq_account() from public, anon;
grant execute on function public.delete_famliq_account() to authenticated;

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
docker compose restart rest storage >/dev/null 2>&1 || true   # reload the API's view of new functions and buckets
sleep 5
trap - ERR
set +e
echo
}
main </dev/null
