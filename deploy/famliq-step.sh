#!/usr/bin/env bash
# Famliq server step (28 Nov 2026): database updates —
# V1 shell, the family Calendar, the Vault, Health (with children and phone numbers), the Pay tracker, School, and Kids.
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
apply 20261128000400_famliq_health.sql <<'SQL'
-- Famliq Health (HE1–HE15), children without their own login, and adults' phone numbers.
begin;

-- ── Children: family members without a login (Kids mode comes later) ─────────
create table public.family_children (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 40),
  born_on date,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index family_children_circle on public.family_children(circle_id);
alter table public.family_children enable row level security;
revoke all on public.family_children from public, anon, authenticated;
grant select on public.family_children to authenticated;
create policy children_visibility on public.family_children for select to authenticated
  using (public.is_ayora_circle_member(circle_id));

-- An adult member or a child of the family.
create function public.is_family_person(p_circle uuid, p_person uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.circle_members where circle_id = p_circle and user_id = p_person)
      or exists (select 1 from public.family_children where circle_id = p_circle and id = p_person);
$$;

create function public.save_family_child(p_circle uuid, p_child uuid, p_name text, p_born_on date)
returns uuid language plpgsql security definer set search_path = '' as $$
declare child_id uuid;
begin
  if not public.is_ayora_circle_member(p_circle) then raise exception 'Family unavailable'; end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 40 then
    raise exception 'Enter a name between 1 and 40 characters';
  end if;
  if p_born_on is not null and p_born_on not between date '1990-01-01' and current_date then
    raise exception 'Check the birthday';
  end if;
  if p_child is null then
    insert into public.family_children(circle_id, name, born_on, created_by)
    values (p_circle, btrim(p_name), p_born_on, auth.uid()) returning id into child_id;
  else
    update public.family_children set name = btrim(p_name), born_on = p_born_on
     where id = p_child and circle_id = p_circle returning id into child_id;
    if child_id is null then raise exception 'Child unavailable'; end if;
  end if;
  return child_id;
end $$;

-- Removing a child removes their health records and unlinks them from events and documents.
create function public.delete_family_child(p_child uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare fam uuid;
begin
  select ch.circle_id into fam from public.family_children ch join public.circles c on c.id = ch.circle_id
   where ch.id = p_child and (c.owner_id = auth.uid() or ch.created_by = auth.uid());
  if fam is null then raise exception 'Only the organizer or the adult who added this child can remove them'; end if;
  delete from public.medicines where circle_id = fam and person_id = p_child;
  delete from public.vaccinations where circle_id = fam and person_id = p_child;
  delete from public.health_profiles where circle_id = fam and person_id = p_child;
  update public.vault_documents set belongs_to = null where circle_id = fam and belongs_to = p_child;
  update public.family_events set for_ids = array_remove(for_ids, p_child) where circle_id = fam and p_child = any(for_ids);
  delete from public.family_children where id = p_child;
end $$;

-- ── Adults' phone numbers (optional; visible to their family for calls) ──────
alter table public.profiles add column phone text check (phone is null or phone ~ '^\+?[0-9 ()-]{6,20}$');

create function public.set_famliq_phone(p_phone text) returns void
language plpgsql security definer set search_path = '' as $$
declare cleaned text := nullif(btrim(coalesce(p_phone, '')), '');
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  if cleaned is not null and cleaned !~ '^\+?[0-9 ()-]{6,20}$' then raise exception 'Check the phone number'; end if;
  update public.profiles set phone = cleaned, updated_at = now() where user_id = auth.uid();
  if not found then raise exception 'Set your name first'; end if;
end $$;

drop function public.famliq_members(uuid);
create function public.famliq_members(p_circle uuid)
returns table(user_id uuid, display_name text, email text, is_owner boolean, joined_at timestamptz, phone text)
language sql stable security definer set search_path = '' as $$
  select m.user_id, p.display_name,
         case when c.owner_id = auth.uid() or m.user_id = auth.uid() then u.email::text end,
         m.user_id = c.owner_id, m.joined_at, p.phone
  from public.circle_members m
  join public.circles c on c.id = m.circle_id
  join auth.users u on u.id = m.user_id
  left join public.profiles p on p.user_id = m.user_id
  where m.circle_id = p_circle and public.is_ayora_circle_member(p_circle)
  order by (m.user_id = c.owner_id) desc, m.joined_at, m.user_id;
$$;

-- ── Health profile, one per person per family ───────────────────────────────
create table public.health_profiles (
  circle_id uuid not null references public.circles on delete cascade,
  person_id uuid not null,
  blood_type text check (blood_type in ('O+','O-','A+','A-','B+','B-','AB+','AB-')),
  born_on date,
  height_cm numeric(5,1) check (height_cm between 20 and 250),
  weight_kg numeric(5,1) check (weight_kg between 1 and 400),
  allergies text[] not null default '{}' check (cardinality(allergies) <= 20),
  doctor_name text check (doctor_name is null or length(doctor_name) <= 80),
  doctor_phone text check (doctor_phone is null or doctor_phone ~ '^\+?[0-9 ()-]{6,20}$'),
  updated_at timestamptz not null default now(),
  primary key (circle_id, person_id)
);
alter table public.health_profiles enable row level security;
revoke all on public.health_profiles from public, anon, authenticated;
grant select on public.health_profiles to authenticated;
create policy health_visibility on public.health_profiles for select to authenticated
  using (public.is_ayora_circle_member(circle_id));

-- Who can change someone's health details: the adult themself, any adult for a child, or the organizer.
create function public.can_edit_health(p_circle uuid, p_person uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.is_ayora_circle_member(p_circle) and (
    p_person = auth.uid()
    or exists (select 1 from public.family_children where circle_id = p_circle and id = p_person)
    or exists (select 1 from public.circles where id = p_circle and owner_id = auth.uid()));
$$;

create function public.save_health_profile(
  p_circle uuid, p_person uuid, p_blood_type text, p_born_on date, p_height_cm numeric, p_weight_kg numeric,
  p_allergies text[], p_doctor_name text, p_doctor_phone text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_family_person(p_circle, p_person) or not public.can_edit_health(p_circle, p_person) then
    raise exception 'You can edit your own health details, a child''s, or anyone''s if you organize the family';
  end if;
  if exists (select 1 from unnest(coalesce(p_allergies, '{}')) a where length(btrim(a)) not between 1 and 40) then
    raise exception 'Each allergy can be up to 40 characters';
  end if;
  insert into public.health_profiles(circle_id, person_id, blood_type, born_on, height_cm, weight_kg, allergies,
                                     doctor_name, doctor_phone, updated_at)
  values (p_circle, p_person, nullif(p_blood_type, ''), p_born_on, p_height_cm, p_weight_kg,
          coalesce((select array_agg(distinct btrim(a)) from unnest(p_allergies) a), '{}'),
          nullif(btrim(coalesce(p_doctor_name, '')), ''), nullif(btrim(coalesce(p_doctor_phone, '')), ''), now())
  on conflict (circle_id, person_id) do update set
    blood_type = excluded.blood_type, born_on = excluded.born_on, height_cm = excluded.height_cm,
    weight_kg = excluded.weight_kg, allergies = excluded.allergies, doctor_name = excluded.doctor_name,
    doctor_phone = excluded.doctor_phone, updated_at = now();
end $$;

-- ── Medicines and doses ─────────────────────────────────────────────────────
create table public.medicines (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  person_id uuid not null,
  name text not null check (length(btrim(name)) between 1 and 80),
  dose text check (dose is null or length(dose) <= 40),
  times text[] not null default '{}' check (cardinality(times) <= 6),
  start_on date not null,
  end_on date,
  giver_id uuid references auth.users(id) on delete set null,
  notes text check (notes is null or length(notes) <= 500),
  active boolean not null default true,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (end_on is null or end_on >= start_on)
);
create index medicines_circle on public.medicines(circle_id, person_id);
alter table public.medicines enable row level security;
revoke all on public.medicines from public, anon, authenticated;
grant select on public.medicines to authenticated;
create policy medicine_visibility on public.medicines for select to authenticated
  using (public.is_ayora_circle_member(circle_id));

create table public.medicine_doses (
  medicine_id uuid not null references public.medicines on delete cascade,
  dose_on date not null,
  dose_time text not null check (dose_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
  status text not null check (status in ('given','skipped')),
  by_user uuid references auth.users(id) on delete set null,
  at timestamptz not null default now(),
  primary key (medicine_id, dose_on, dose_time)
);
alter table public.medicine_doses enable row level security;
revoke all on public.medicine_doses from public, anon, authenticated;
grant select on public.medicine_doses to authenticated;
create policy dose_visibility on public.medicine_doses for select to authenticated
  using (exists (select 1 from public.medicines m where m.id = medicine_id and public.is_ayora_circle_member(m.circle_id)));

create function public.save_medicine(
  p_circle uuid, p_medicine uuid, p_person uuid, p_name text, p_dose text, p_times text[],
  p_start_on date, p_end_on date, p_giver uuid, p_notes text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare med_id uuid; owner uuid; me uuid := auth.uid();
begin
  select owner_id into owner from public.circles where id = p_circle;
  if not found or not public.is_ayora_circle_member(p_circle) then raise exception 'Family unavailable'; end if;
  if not public.is_family_person(p_circle, p_person) then raise exception 'Choose someone in the family'; end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 80 then raise exception 'Give the medicine a name'; end if;
  if exists (select 1 from unnest(coalesce(p_times, '{}')) t where t !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$') then
    raise exception 'Check the times';
  end if;
  if cardinality(coalesce(p_times, '{}')) > 6 then raise exception 'Up to 6 times a day'; end if;
  if p_start_on is null or (p_end_on is not null and p_end_on < p_start_on) then raise exception 'Check the dates'; end if;
  if p_giver is not null and not exists (select 1 from public.circle_members where circle_id = p_circle and user_id = p_giver) then
    raise exception 'The person who gives it must be an adult in the family';
  end if;
  if p_medicine is null then
    insert into public.medicines(circle_id, person_id, name, dose, times, start_on, end_on, giver_id, notes, created_by)
    values (p_circle, p_person, btrim(p_name), nullif(btrim(coalesce(p_dose, '')), ''),
            (select coalesce(array_agg(distinct t order by t), '{}') from unnest(coalesce(p_times, '{}')) t),
            p_start_on, p_end_on, p_giver, nullif(btrim(coalesce(p_notes, '')), ''), me)
    returning id into med_id;
  else
    update public.medicines m set person_id = p_person, name = btrim(p_name), dose = nullif(btrim(coalesce(p_dose, '')), ''),
      times = (select coalesce(array_agg(distinct t order by t), '{}') from unnest(coalesce(p_times, '{}')) t),
      start_on = p_start_on, end_on = p_end_on, giver_id = p_giver, notes = nullif(btrim(coalesce(p_notes, '')), ''),
      updated_at = now()
    where m.id = p_medicine and m.circle_id = p_circle
      and (m.created_by = me or owner = me or m.person_id = me)
    returning m.id into med_id;
    if med_id is null then raise exception 'Only the person who added this medicine or the organizer can change it'; end if;
  end if;
  return med_id;
end $$;

create function public.set_medicine_active(p_medicine uuid, p_active boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.medicines m set active = coalesce(p_active, false), updated_at = now()
   from public.circles c
  where m.id = p_medicine and c.id = m.circle_id and public.is_ayora_circle_member(m.circle_id)
    and (m.created_by = auth.uid() or c.owner_id = auth.uid() or m.person_id = auth.uid());
  if not found then raise exception 'Only the person who added this medicine or the organizer can change it'; end if;
end $$;

-- Mark a dose given or skipped (p_status null undoes it). Anyone in the family can, within the last two weeks.
create function public.log_medicine_dose(p_medicine uuid, p_on date, p_time text, p_status text) returns void
language plpgsql security definer set search_path = '' as $$
declare fam uuid; tz text;
begin
  select m.circle_id, c.timezone into fam, tz from public.medicines m join public.circles c on c.id = m.circle_id
   where m.id = p_medicine;
  if fam is null or not public.is_ayora_circle_member(fam) then raise exception 'Medicine unavailable'; end if;
  if p_time is null or p_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then raise exception 'Check the time'; end if;
  if p_on is null or p_on not between (now() at time zone tz)::date - 14 and (now() at time zone tz)::date + 1 then
    raise exception 'Doses can be marked for the last two weeks';
  end if;
  if p_status is null then
    delete from public.medicine_doses where medicine_id = p_medicine and dose_on = p_on and dose_time = p_time;
  elsif p_status in ('given','skipped') then
    insert into public.medicine_doses(medicine_id, dose_on, dose_time, status, by_user)
    values (p_medicine, p_on, p_time, p_status, auth.uid())
    on conflict (medicine_id, dose_on, dose_time) do update set status = excluded.status, by_user = excluded.by_user, at = now();
  else
    raise exception 'Choose given or skipped';
  end if;
end $$;

-- ── Vaccinations ────────────────────────────────────────────────────────────
create table public.vaccinations (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  person_id uuid not null,
  name text not null check (length(btrim(name)) between 1 and 80),
  given_on date,
  due_on date,
  notes text check (notes is null or length(notes) <= 300),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  check (given_on is not null or due_on is not null)
);
alter table public.vaccinations enable row level security;
revoke all on public.vaccinations from public, anon, authenticated;
grant select on public.vaccinations to authenticated;
create policy vaccination_visibility on public.vaccinations for select to authenticated
  using (public.is_ayora_circle_member(circle_id));

create function public.save_vaccination(p_circle uuid, p_vaccination uuid, p_person uuid, p_name text,
  p_given_on date, p_due_on date, p_notes text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare vac_id uuid;
begin
  if not public.is_family_person(p_circle, p_person) or not public.can_edit_health(p_circle, p_person) then
    raise exception 'You can edit your own health details, a child''s, or anyone''s if you organize the family';
  end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 80 then raise exception 'Give the vaccine a name'; end if;
  if p_given_on is null and p_due_on is null then raise exception 'Add the date it was given or when it''s due'; end if;
  if p_vaccination is null then
    insert into public.vaccinations(circle_id, person_id, name, given_on, due_on, notes, created_by)
    values (p_circle, p_person, btrim(p_name), p_given_on, p_due_on, nullif(btrim(coalesce(p_notes, '')), ''), auth.uid())
    returning id into vac_id;
  else
    update public.vaccinations set person_id = p_person, name = btrim(p_name), given_on = p_given_on, due_on = p_due_on,
      notes = nullif(btrim(coalesce(p_notes, '')), '')
     where id = p_vaccination and circle_id = p_circle returning id into vac_id;
    if vac_id is null then raise exception 'Vaccination unavailable'; end if;
  end if;
  return vac_id;
end $$;

create function public.delete_vaccination(p_vaccination uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.vaccinations v
   where v.id = p_vaccination and public.can_edit_health(v.circle_id, v.person_id);
  if not found then raise exception 'Vaccination unavailable'; end if;
end $$;

-- ── Children in calendar events and Vault documents ─────────────────────────
alter table public.vault_documents drop constraint if exists vault_documents_belongs_to_fkey;

create or replace function public.save_famliq_event(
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
  if exists (select 1 from unnest(coalesce(p_for, '{}')) as p(id) where not public.is_family_person(p_circle, p.id)) then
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

create or replace function public.save_vault_document(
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
  if p_belongs_to is not null and not public.is_family_person(p_circle, p_belongs_to) then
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

revoke execute on function
  public.is_family_person(uuid,uuid), public.can_edit_health(uuid,uuid),
  public.save_family_child(uuid,uuid,text,date), public.delete_family_child(uuid),
  public.set_famliq_phone(text), public.famliq_members(uuid),
  public.save_health_profile(uuid,uuid,text,date,numeric,numeric,text[],text,text),
  public.save_medicine(uuid,uuid,uuid,text,text,text[],date,date,uuid,text),
  public.set_medicine_active(uuid,boolean), public.log_medicine_dose(uuid,date,text,text),
  public.save_vaccination(uuid,uuid,uuid,text,date,date,text), public.delete_vaccination(uuid)
  from public, anon;
grant execute on function
  public.is_family_person(uuid,uuid), public.can_edit_health(uuid,uuid),
  public.save_family_child(uuid,uuid,text,date), public.delete_family_child(uuid),
  public.set_famliq_phone(text), public.famliq_members(uuid),
  public.save_health_profile(uuid,uuid,text,date,numeric,numeric,text[],text,text),
  public.save_medicine(uuid,uuid,uuid,text,text,text[],date,date,uuid,text),
  public.set_medicine_active(uuid,boolean), public.log_medicine_dose(uuid,date,text,text),
  public.save_vaccination(uuid,uuid,uuid,text,date,date,text), public.delete_vaccination(uuid)
  to authenticated;

commit;
SQL
apply 20261128000401_famliq_health_account.sql supabase_admin <<'SQL'
-- Account deletion also removes the adult's own health records everywhere. Applied as supabase_admin.
begin;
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
  delete from public.medicines where person_id = me;
  delete from public.vaccinations where person_id = me;
  delete from public.health_profiles where person_id = me;
  update public.vault_documents set belongs_to = null where belongs_to = me;
  update public.family_events set for_ids = array_remove(for_ids, me) where me = any(for_ids);
  delete from public.circle_members where user_id = me;
  delete from auth.users where id = me;
end $$;
alter function public.delete_famliq_account() owner to supabase_admin;
revoke execute on function public.delete_famliq_account() from public, anon;
grant execute on function public.delete_famliq_account() to authenticated;
commit;
SQL
apply 20261128000500_famliq_pay.sql <<'SQL'
-- Famliq Pay tracker (PT1–PT16): installment plans, regular bills and one-time payments.
-- Famliq only reminds and records — it never moves money. Amounts are what the family types in.
begin;

-- ── Settings and who can see the Pay tracker ───────────────────────────────
create table public.pay_settings (
  circle_id uuid primary key references public.circles on delete cascade,
  currency text not null default 'AED' check (currency ~ '^[A-Z]{3}$'),
  remind_days integer not null default 3 check (remind_days between 0 and 30),
  remind_time time not null default '09:00',
  -- adults who don't see the Pay tracker (never the organizer)
  hidden_from uuid[] not null default '{}',
  updated_at timestamptz not null default now()
);
alter table public.pay_settings enable row level security;
revoke all on public.pay_settings from public, anon, authenticated;
grant select on public.pay_settings to authenticated;
create policy pay_settings_family on public.pay_settings for select to authenticated
  using (public.is_ayora_circle_member(circle_id));

-- The organizer, or an adult in the family the organizer hasn't hidden it from.
create function public.pay_can_see(p_circle uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.circles c where c.id = p_circle and c.owner_id = (select auth.uid()))
      or exists (
        select 1 from public.circle_members m
         where m.circle_id = p_circle and m.user_id = (select auth.uid())
           and not m.user_id = any(coalesce(
             (select s.hidden_from from public.pay_settings s where s.circle_id = p_circle), '{}'::uuid[])));
$$;
revoke execute on function public.pay_can_see(uuid) from public, anon;
grant execute on function public.pay_can_see(uuid) to authenticated;

-- ── What the family pays ──────────────────────────────────────────────────
-- plan: a total paid off monthly (car, phone, furniture, loan) — amount each month, from start_on.
-- bill: the same bill every 1, 3, 6 or 12 months from start_on (amount is typical when it changes).
-- once: one payment on start_on.
create table public.pay_items (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  kind text not null check (kind in ('plan','bill','once')),
  title text not null check (length(btrim(title)) between 1 and 80),
  category text not null check (category in ('rent','power','water','internet','mobile','school','car','phone',
                                             'furniture','loan','insurance','visa','other')),
  amount numeric(12,2) not null check (amount > 0 and amount < 100000000),
  total numeric(14,2) check (total is null or (total > 0 and total < 1000000000)),
  already_paid numeric(14,2) not null default 0 check (already_paid >= 0),
  every_months integer check (every_months is null or every_months in (1,3,6,12)),
  start_on date not null,
  amount_changes boolean not null default false,
  auto_pay boolean not null default false,
  remind_days integer check (remind_days is null or remind_days between 0 and 30),
  payer_id uuid references auth.users(id) on delete set null,
  reference text check (reference is null or length(reference) <= 60),
  vault_doc_id uuid references public.vault_documents(id) on delete set null,
  notes text check (notes is null or length(notes) <= 500),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint pay_plan_total check (kind <> 'plan' or (total is not null and already_paid < total)),
  constraint pay_bill_repeats check (kind <> 'bill' or every_months is not null)
);
create index pay_items_circle on public.pay_items(circle_id);
alter table public.pay_items enable row level security;
revoke all on public.pay_items from public, anon, authenticated;
grant select on public.pay_items to authenticated;
create policy pay_items_visible on public.pay_items for select to authenticated
  using (public.pay_can_see(circle_id));

-- One row per payment made: which due date it covers, when, how much and by whom.
create table public.pay_records (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  item_id uuid not null references public.pay_items on delete cascade,
  due_on date not null,
  paid_on date not null,
  amount numeric(12,2) not null check (amount > 0 and amount < 100000000),
  paid_by uuid references auth.users(id) on delete set null,
  receipt_doc_id uuid references public.vault_documents(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (item_id, due_on)
);
create index pay_records_circle on public.pay_records(circle_id, paid_on);
alter table public.pay_records enable row level security;
revoke all on public.pay_records from public, anon, authenticated;
grant select on public.pay_records to authenticated;
create policy pay_records_visible on public.pay_records for select to authenticated
  using (public.pay_can_see(circle_id));

-- PT3 / PT5 / PT12 — create (p_item null) or edit. The creator or the organizer can edit.
create function public.save_pay_item(
  p_circle uuid, p_item uuid, p_kind text, p_title text, p_category text, p_amount numeric,
  p_total numeric, p_already_paid numeric, p_every_months integer, p_start_on date,
  p_amount_changes boolean, p_auto_pay boolean, p_remind_days integer, p_payer uuid,
  p_reference text, p_vault_doc uuid, p_notes text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare owner uuid; me uuid := auth.uid(); new_id uuid; existing public.pay_items; recorded numeric;
begin
  select owner_id into owner from public.circles where id = p_circle;
  if not found or not public.pay_can_see(p_circle) then raise exception 'Family unavailable'; end if;
  if p_item is not null then
    select * into existing from public.pay_items where id = p_item and circle_id = p_circle;
    if not found then raise exception 'Payment unavailable'; end if;
    if existing.created_by is distinct from me and owner <> me then
      raise exception 'Only the person who added this payment or the organizer can change it';
    end if;
    if existing.kind <> p_kind then raise exception 'Choose what you are adding'; end if;
  end if;
  if p_kind is null or p_kind not in ('plan','bill','once') then raise exception 'Choose what you are adding'; end if;
  if p_title is null or length(btrim(p_title)) not between 1 and 80 then
    raise exception 'Give it a name (up to 80 characters)';
  end if;
  if p_category is null or p_category not in ('rent','power','water','internet','mobile','school','car','phone',
                                              'furniture','loan','insurance','visa','other') then
    raise exception 'Choose a category';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount >= 100000000 then raise exception 'Enter an amount above 0'; end if;
  if p_start_on is null or p_start_on not between date '2000-01-01' and date '2100-12-31' then
    raise exception 'Check the date';
  end if;
  if p_kind = 'plan' then
    if p_total is null or p_total <= 0 or p_total >= 1000000000 then raise exception 'Enter the total to pay off'; end if;
    if coalesce(p_already_paid, 0) < 0 or coalesce(p_already_paid, 0) >= p_total then
      raise exception 'Already paid must be less than the total';
    end if;
    if (p_total - coalesce(p_already_paid, 0)) / p_amount > 600 then
      raise exception 'That is more than 50 years of payments — check the amounts';
    end if;
    if p_item is not null then
      select coalesce(sum(amount), 0) into recorded from public.pay_records where item_id = p_item;
      if coalesce(p_already_paid, 0) + recorded > p_total then
        raise exception 'The total is less than what is already paid';
      end if;
    end if;
  end if;
  if p_kind = 'bill' and (p_every_months is null or p_every_months not in (1,3,6,12)) then
    raise exception 'Choose how often it repeats';
  end if;
  if p_remind_days is not null and p_remind_days not between 0 and 30 then
    raise exception 'Reminders can be up to 30 days before';
  end if;
  if p_payer is not null then
    if not exists (select 1 from public.circle_members where circle_id = p_circle and user_id = p_payer)
       and p_payer <> owner then
      raise exception 'The person who pays must be an adult in the family';
    end if;
    if p_payer <> owner and p_payer = any(coalesce(
         (select hidden_from from public.pay_settings where circle_id = p_circle), '{}'::uuid[])) then
      raise exception 'That person can''t see the Pay tracker';
    end if;
  end if;
  if p_reference is not null and length(btrim(p_reference)) > 60 then raise exception 'The reference is too long'; end if;
  if p_notes is not null and length(btrim(p_notes)) > 500 then raise exception 'Notes are too long'; end if;
  if p_vault_doc is not null and not exists (
       select 1 from public.vault_documents d
        where d.id = p_vault_doc and d.circle_id = p_circle and d.visibility = 'family') then
    raise exception 'Link a family document from the Vault';
  end if;

  if p_item is null then
    insert into public.pay_items(circle_id, kind, title, category, amount, total, already_paid, every_months, start_on,
                                 amount_changes, auto_pay, remind_days, payer_id, reference, vault_doc_id, notes, created_by)
    values (p_circle, p_kind, btrim(p_title), p_category, round(p_amount, 2),
            case when p_kind = 'plan' then round(p_total, 2) end,
            case when p_kind = 'plan' then round(coalesce(p_already_paid, 0), 2) else 0 end,
            case when p_kind = 'bill' then p_every_months end,
            p_start_on,
            p_kind = 'bill' and coalesce(p_amount_changes, false),
            p_kind <> 'once' and coalesce(p_auto_pay, false),
            p_remind_days, p_payer,
            nullif(btrim(coalesce(p_reference, '')), ''), p_vault_doc, nullif(btrim(coalesce(p_notes, '')), ''), me)
    returning id into new_id;
  else
    update public.pay_items set
      title = btrim(p_title), category = p_category, amount = round(p_amount, 2),
      total = case when p_kind = 'plan' then round(p_total, 2) end,
      already_paid = case when p_kind = 'plan' then round(coalesce(p_already_paid, 0), 2) else 0 end,
      every_months = case when p_kind = 'bill' then p_every_months end,
      start_on = p_start_on,
      amount_changes = p_kind = 'bill' and coalesce(p_amount_changes, false),
      auto_pay = p_kind <> 'once' and coalesce(p_auto_pay, false),
      remind_days = p_remind_days, payer_id = p_payer,
      reference = nullif(btrim(coalesce(p_reference, '')), ''), vault_doc_id = p_vault_doc,
      notes = nullif(btrim(coalesce(p_notes, '')), ''), updated_at = now()
    where id = p_item
    returning id into new_id;
  end if;
  return new_id;
end $$;

create function public.delete_pay_item(p_item uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.pay_items i using public.circles c
   where i.id = p_item and c.id = i.circle_id and public.pay_can_see(i.circle_id)
     and (i.created_by = auth.uid() or c.owner_id = auth.uid());
  if not found then raise exception 'Only the person who added this payment or the organizer can remove it'; end if;
end $$;

-- PT7 — record a payment for one due date (again for the same date replaces it).
create function public.mark_pay_paid(p_item uuid, p_due_on date, p_paid_on date, p_amount numeric,
                                     p_paid_by uuid, p_receipt_doc uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare it public.pay_items; owner uuid; rec_id uuid; earlier numeric;
begin
  select * into it from public.pay_items where id = p_item;
  if not found or not public.pay_can_see(it.circle_id) then raise exception 'Payment unavailable'; end if;
  select owner_id into owner from public.circles where id = it.circle_id;
  if p_due_on is null or p_due_on < it.start_on or p_due_on > it.start_on + interval '60 years'
     or (it.kind = 'once' and p_due_on <> it.start_on) then
    raise exception 'That payment date doesn''t belong to this payment';
  end if;
  if p_paid_on is null or p_paid_on not between date '2000-01-01' and current_date + 1 then
    raise exception 'The paid date can''t be in the future';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount >= 100000000 then raise exception 'Enter an amount above 0'; end if;
  if p_paid_by is not null and p_paid_by <> owner
     and not exists (select 1 from public.circle_members where circle_id = it.circle_id and user_id = p_paid_by) then
    raise exception 'The person who paid must be an adult in the family';
  end if;
  if p_receipt_doc is not null and not exists (
       select 1 from public.vault_documents d
        where d.id = p_receipt_doc and d.circle_id = it.circle_id and d.visibility = 'family') then
    raise exception 'Link a family document from the Vault';
  end if;
  if it.kind = 'plan' then
    select coalesce(sum(amount), 0) into earlier from public.pay_records where item_id = p_item and due_on <> p_due_on;
    if it.already_paid + earlier >= it.total then raise exception 'This plan is already paid off'; end if;
  end if;
  insert into public.pay_records(circle_id, item_id, due_on, paid_on, amount, paid_by, receipt_doc_id, created_by)
  values (it.circle_id, p_item, p_due_on, p_paid_on, round(p_amount, 2), p_paid_by, p_receipt_doc, auth.uid())
  on conflict (item_id, due_on) do update set
    paid_on = excluded.paid_on, amount = excluded.amount, paid_by = excluded.paid_by,
    receipt_doc_id = coalesce(excluded.receipt_doc_id, public.pay_records.receipt_doc_id),
    created_by = excluded.created_by, created_at = now()
  returning id into rec_id;
  return rec_id;
end $$;

-- Undo a payment: whoever recorded it, whoever paid, whoever added the payment, or the organizer.
create function public.undo_pay_record(p_record uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  delete from public.pay_records r using public.pay_items i, public.circles c
   where r.id = p_record and i.id = r.item_id and c.id = r.circle_id and public.pay_can_see(r.circle_id)
     and (r.created_by = me or r.paid_by = me or i.created_by = me or c.owner_id = me);
  if not found then raise exception 'Only the person who recorded this payment or the organizer can undo it'; end if;
end $$;

-- PT10 — settings (organizer only).
create function public.save_pay_settings(p_circle uuid, p_currency text, p_remind_days integer,
                                         p_remind_time time, p_hidden_from uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare owner uuid; hidden uuid[];
begin
  select owner_id into owner from public.circles where id = p_circle;
  if not found or owner <> auth.uid() then raise exception 'Only the organizer can change Pay tracker settings'; end if;
  if p_currency is null or upper(btrim(p_currency)) !~ '^[A-Z]{3}$' then raise exception 'Choose a currency'; end if;
  if p_remind_days is null or p_remind_days not between 0 and 30 then
    raise exception 'Reminders can be up to 30 days before';
  end if;
  select coalesce(array_agg(distinct m.user_id), '{}') into hidden
    from public.circle_members m
   where m.circle_id = p_circle and m.user_id <> owner and m.user_id = any(coalesce(p_hidden_from, '{}'));
  if exists (select 1 from public.pay_items where circle_id = p_circle and payer_id = any(hidden)) then
    raise exception 'Someone you are hiding it from pays for something — change who pays first';
  end if;
  insert into public.pay_settings(circle_id, currency, remind_days, remind_time, hidden_from, updated_at)
  values (p_circle, upper(btrim(p_currency)), p_remind_days, coalesce(p_remind_time, '09:00'), hidden, now())
  on conflict (circle_id) do update set
    currency = excluded.currency, remind_days = excluded.remind_days, remind_time = excluded.remind_time,
    hidden_from = excluded.hidden_from, updated_at = now();
end $$;

revoke execute on function
  public.save_pay_item(uuid,uuid,text,text,text,numeric,numeric,numeric,integer,date,boolean,boolean,integer,uuid,text,uuid,text),
  public.delete_pay_item(uuid),
  public.mark_pay_paid(uuid,date,date,numeric,uuid,uuid),
  public.undo_pay_record(uuid),
  public.save_pay_settings(uuid,text,integer,time,uuid[])
  from public, anon, authenticated;
grant execute on function
  public.save_pay_item(uuid,uuid,text,text,text,numeric,numeric,numeric,integer,date,boolean,boolean,integer,uuid,text,uuid,text),
  public.delete_pay_item(uuid),
  public.mark_pay_paid(uuid,date,date,numeric,uuid,uuid),
  public.undo_pay_record(uuid),
  public.save_pay_settings(uuid,text,integer,time,uuid[])
  to authenticated;

commit;
SQL
apply 20261128000600_famliq_school.sql <<'SQL'
-- Famliq School (SC1–SC13): subjects, homework, exams with prep plans, timetables and notes from school,
-- for each child in the family. Any adult in the family can add and update these; children have no login yet.
-- Dates and times are the family's wall clock (date + time, no timezone).
begin;

create function public.is_family_child(p_circle uuid, p_child uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.family_children where circle_id = p_circle and id = p_child);
$$;

-- Who added a row stays as it was, a row can't move to another family, and changes are stamped.
create function public.famliq_school_stamp() returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
    new.created_at := now();
  else
    new.created_by := old.created_by;
    new.created_at := old.created_at;
    new.circle_id := old.circle_id;
  end if;
  new.updated_at := now();
  return new;
end $$;

-- ── Subjects (per child) ──────────────────────────────────────────────────
create table public.school_subjects (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 40),
  kind text not null default 'other' check (kind in ('math','science','english','arabic','art','music','sport',
                                                     'social','religion','language','computing','other')),
  teacher text check (teacher is null or length(teacher) <= 60),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index school_subjects_name on public.school_subjects(child_id, lower(btrim(name)));

-- ── Homework ──────────────────────────────────────────────────────────────
create table public.school_homework (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  subject_id uuid references public.school_subjects on delete set null,
  title text not null check (length(btrim(title)) between 1 and 120),
  details text check (details is null or length(details) <= 1000),
  due_on date not null check (due_on between date '2000-01-01' and date '2100-12-31'),
  minutes integer check (minutes is null or minutes between 1 and 600),
  -- [{"text": "Questions 1–6", "done": true}]
  steps jsonb not null default '[]' check (jsonb_typeof(steps) = 'array' and jsonb_array_length(steps) <= 20),
  remind text not null default 'day_before' check (remind in ('none','day_before','same_day')),
  vault_doc_id uuid references public.vault_documents(id) on delete set null,
  done_at timestamptz,
  done_by uuid references auth.users(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index school_homework_circle on public.school_homework(circle_id, due_on);

-- ── Exams, prep plans and results ─────────────────────────────────────────
create table public.school_exams (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  subject_id uuid references public.school_subjects on delete set null,
  topic text not null check (length(btrim(topic)) between 1 and 120),
  exam_on date not null check (exam_on between date '2000-01-01' and date '2100-12-31'),
  exam_time time,
  -- [{"on": "2026-11-25", "at": "18:30", "min": 30, "title": "Practice test", "done": false}]
  prep jsonb not null default '[]' check (jsonb_typeof(prep) = 'array' and jsonb_array_length(prep) <= 12),
  score numeric(5,2) check (score is null or score between 0 and 100),
  grade text check (grade is null or length(btrim(grade)) between 1 and 3),
  notes text check (notes is null or length(notes) <= 500),
  event_id uuid references public.family_events(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index school_exams_circle on public.school_exams(circle_id, exam_on);

-- ── Timetable (one per child) ─────────────────────────────────────────────
create table public.school_timetables (
  child_id uuid primary key references public.family_children on delete cascade,
  circle_id uuid not null references public.circles on delete cascade,
  -- school days, 1 = Monday … 7 = Sunday
  days integer[] not null default '{1,2,3,4,5}'
    check (days <@ array[1,2,3,4,5,6,7] and cardinality(days) between 1 and 7),
  -- [{"d": 1, "t": "07:30", "s": "<subject id>", "r": "Room 4B"}]
  slots jsonb not null default '[]' check (jsonb_typeof(slots) = 'array' and jsonb_array_length(slots) <= 120),
  ends_at time,
  -- weekly "School pick-up" events Famliq added to the calendar, one per school day
  pickup_event_ids uuid[] not null default '{}' check (cardinality(pickup_event_ids) <= 7),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ── From school: permission slips, meetings, reports, notices ─────────────
create table public.school_notes (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid references public.family_children on delete cascade,   -- null: all the children
  kind text not null check (kind in ('permission','meeting','report','notice')),
  title text not null check (length(btrim(title)) between 1 and 120),
  details text check (details is null or length(details) <= 2000),
  event_on date check (event_on is null or event_on between date '2000-01-01' and date '2100-12-31'),
  event_start time,
  event_end time,
  action_by date,
  response text check (response is null or response in ('signed','going','not_going','done')),
  responded_by uuid references auth.users(id) on delete set null,
  responded_at timestamptz,
  vault_doc_id uuid references public.vault_documents(id) on delete set null,
  signed_doc_id uuid references public.vault_documents(id) on delete set null,
  event_id uuid references public.family_events(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint school_notes_times check (event_end is null or event_start is null or event_end > event_start)
);
create index school_notes_circle on public.school_notes(circle_id, created_at);

-- A row's child, subject, linked documents and calendar event all belong to the same family (and child).
create function public.school_links_ok(p_circle uuid, p_child uuid, p_subject uuid, p_docs uuid[], p_events uuid[])
returns boolean language sql stable security definer set search_path = '' as $$
  select (p_child is null or public.is_family_child(p_circle, p_child))
     and (p_subject is null or exists (select 1 from public.school_subjects s
                                        where s.id = p_subject and s.circle_id = p_circle
                                          and s.child_id is not distinct from p_child))
     and not exists (select 1 from unnest(coalesce(p_docs, '{}'::uuid[])) as d(id)
                      where d.id is not null
                        and not exists (select 1 from public.vault_documents v
                                         where v.id = d.id and v.circle_id = p_circle and v.visibility = 'family'))
     -- calendar events: none may belong to another family (ones since removed are fine)
     and not exists (select 1 from unnest(coalesce(p_events, '{}'::uuid[])) as x(id)
                      join public.family_events e on e.id = x.id where e.circle_id <> p_circle);
$$;

-- ── Access: adults in the family read and write; links must stay inside the family ──
do $$
declare t text;
begin
  foreach t in array array['school_subjects','school_homework','school_exams','school_timetables','school_notes'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('create trigger %I before insert or update on public.%I for each row execute function public.famliq_school_stamp()',
                   t || '_stamp', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_ayora_circle_member(circle_id))',
                   t || '_read', t);
    execute format('create policy %I on public.%I for delete to authenticated using (public.is_ayora_circle_member(circle_id))',
                   t || '_delete', t);
  end loop;
end $$;

create policy school_subjects_write on public.school_subjects for insert to authenticated
  with check (public.is_ayora_circle_member(circle_id) and public.school_links_ok(circle_id, child_id, null, null, null));
create policy school_subjects_update on public.school_subjects for update to authenticated
  using (public.is_ayora_circle_member(circle_id))
  with check (public.school_links_ok(circle_id, child_id, null, null, null));

create policy school_homework_write on public.school_homework for insert to authenticated
  with check (public.is_ayora_circle_member(circle_id)
              and public.school_links_ok(circle_id, child_id, subject_id, array[vault_doc_id], null));
create policy school_homework_update on public.school_homework for update to authenticated
  using (public.is_ayora_circle_member(circle_id))
  with check (public.school_links_ok(circle_id, child_id, subject_id, array[vault_doc_id], null));

create policy school_exams_write on public.school_exams for insert to authenticated
  with check (public.is_ayora_circle_member(circle_id)
              and public.school_links_ok(circle_id, child_id, subject_id, null, array[event_id]));
create policy school_exams_update on public.school_exams for update to authenticated
  using (public.is_ayora_circle_member(circle_id))
  with check (public.school_links_ok(circle_id, child_id, subject_id, null, array[event_id]));

create policy school_timetables_write on public.school_timetables for insert to authenticated
  with check (public.is_ayora_circle_member(circle_id)
              and public.school_links_ok(circle_id, child_id, null, null, pickup_event_ids));
create policy school_timetables_update on public.school_timetables for update to authenticated
  using (public.is_ayora_circle_member(circle_id))
  with check (public.school_links_ok(circle_id, child_id, null, null, pickup_event_ids));

create policy school_notes_write on public.school_notes for insert to authenticated
  with check (public.is_ayora_circle_member(circle_id)
              and public.school_links_ok(circle_id, child_id, null, array[vault_doc_id, signed_doc_id], array[event_id]));
create policy school_notes_update on public.school_notes for update to authenticated
  using (public.is_ayora_circle_member(circle_id))
  with check (public.school_links_ok(circle_id, child_id, null, array[vault_doc_id, signed_doc_id], array[event_id]));

revoke execute on function public.is_family_child(uuid, uuid), public.school_links_ok(uuid, uuid, uuid, uuid[], uuid[])
  from public, anon;
grant execute on function public.is_family_child(uuid, uuid), public.school_links_ok(uuid, uuid, uuid, uuid[], uuid[])
  to authenticated;
revoke execute on function public.famliq_school_stamp() from public, anon, authenticated;

commit;
SQL
apply 20261128000700_famliq_kids.sql <<'SQL'
-- Famliq Kids (KD1–KD24, ON16): missions, points, rewards, cheers, family challenges, quiet time,
-- and kid devices. A child uses Famliq either in Kids mode on a parent's phone (the parent's sign-in,
-- locked with a PIN on that phone) or on their own device, signed in without an email and linked to
-- the child with a one-time code from a parent. Points only change through the functions below.
begin;

-- ── Each child's kid app settings ─────────────────────────────────────────
alter table public.family_children
  add column mode text not null default 'play' check (mode in ('play','pro')),
  add column pro_on date,
  add column quiet jsonb not null default
    '{"lock": true, "school": ["20:30", "07:00"], "weekend": ["21:30", "08:00"], "limit": 45, "break": 20}'
    check (jsonb_typeof(quiet) = 'object');

-- ── Kid devices ───────────────────────────────────────────────────────────
create table public.kid_devices (
  user_id uuid primary key references auth.users(id) on delete cascade,
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  label text check (label is null or length(label) <= 40),
  created_at timestamptz not null default now(),
  last_seen timestamptz not null default now()
);
create table public.kid_device_codes (
  code text primary key,
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  created_by uuid not null references auth.users(id) on delete cascade,
  expires_at timestamptz not null,
  used_at timestamptz
);
alter table public.kid_devices enable row level security;
alter table public.kid_device_codes enable row level security;
revoke all on public.kid_devices, public.kid_device_codes from public, anon, authenticated;
grant select on public.kid_devices to authenticated;
create policy kid_devices_family on public.kid_devices for select to authenticated
  using (public.is_ayora_circle_member(circle_id) or user_id = (select auth.uid()));

-- The child this signed-in kid device belongs to (null for everyone else).
create function public.famliq_kid_child() returns uuid
language sql stable security definer set search_path = '' as $$
  select child_id from public.kid_devices where user_id = (select auth.uid());
$$;

-- An adult in the child's family, or the child's own device.
create function public.can_act_for_child(p_child uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.family_children c
                  where c.id = p_child and public.is_ayora_circle_member(c.circle_id))
      or exists (select 1 from public.kid_devices d where d.child_id = p_child and d.user_id = (select auth.uid()));
$$;

-- Email-less sign-ins are only for kid devices: they can't start families or send feedback.
create function public.famliq_block_anonymous() returns trigger language plpgsql set search_path = '' as $$
begin
  if coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) then
    raise exception 'Sign in with an account first';
  end if;
  return new;
end $$;
create trigger circles_need_account before insert on public.circles
  for each row execute function public.famliq_block_anonymous();
create trigger feedback_needs_account before insert on public.famliq_feedback
  for each row execute function public.famliq_block_anonymous();
create trigger members_need_account before insert on public.circle_members
  for each row execute function public.famliq_block_anonymous();

-- ── Missions and points ───────────────────────────────────────────────────
create table public.kid_missions (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 80),
  points integer not null check (points between 1 and 500),
  -- repeats on these days (1 = Monday … 7 = Sunday); none: once, on due_on
  days integer[] not null default '{}' check (days <@ array[1,2,3,4,5,6,7]),
  due_on date,
  due_time time,
  needs_photo boolean not null default false,
  active boolean not null default true,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint kid_missions_when check (cardinality(days) > 0 or due_on is not null)
);
create index kid_missions_child on public.kid_missions(child_id);

create table public.kid_mission_runs (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  mission_id uuid not null references public.kid_missions on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  on_date date not null,
  status text not null check (status in ('review','approved','redo')),
  photo_path text check (photo_path is null or length(photo_path) <= 300),
  kid_note text check (kid_note is null or length(kid_note) <= 300),
  parent_note text check (parent_note is null or length(parent_note) <= 300),
  keep_points boolean not null default true,
  points integer not null default 0,
  done_at timestamptz not null default now(),
  done_by uuid references auth.users(id) on delete set null,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  unique (mission_id, on_date)
);
create index kid_runs_child on public.kid_mission_runs(child_id, on_date);

create table public.kid_points (
  id bigint generated always as identity primary key,
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  delta integer not null,
  reason text not null check (reason in ('mission','reward','cheer','challenge','adjust')),
  ref uuid,
  note text,
  by_user uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index kid_points_child on public.kid_points(child_id);

create function public.kid_balance(p_child uuid) returns integer
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(delta), 0)::int from public.kid_points where child_id = p_child;
$$;

-- ── Rewards ───────────────────────────────────────────────────────────────
create table public.kid_rewards (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 60),
  icon text not null default 'gift' check (icon in ('gift','star','moon','trophy','phone','food','ticket','game')),
  cost integer not null check (cost between 1 and 100000),
  for_ids uuid[] not null default '{}',     -- children it's for; none: every child
  needs_ok boolean not null default true,
  active boolean not null default true,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.kid_reward_requests (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  reward_id uuid not null references public.kid_rewards on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  cost integer not null,
  status text not null default 'pending' check (status in ('pending','approved','declined')),
  created_at timestamptz not null default now(),
  decided_by uuid references auth.users(id) on delete set null,
  decided_at timestamptz
);

-- ── Cheers from parents ───────────────────────────────────────────────────
create table public.kid_cheers (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  child_id uuid not null references public.family_children on delete cascade,
  from_user uuid references auth.users(id) on delete set null,
  badge text check (badge is null or badge in ('hard_worker','focused','kind','helpful')),
  points integer not null default 0 check (points between 0 and 100),
  note text check (note is null or length(note) <= 300),
  created_at timestamptz not null default now(),
  seen_at timestamptz
);

-- ── Family challenges ─────────────────────────────────────────────────────
create table public.family_challenges (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 80),
  days integer not null check (days in (3,5,7)),
  starts_on date not null,
  people uuid[] not null check (cardinality(people) between 1 and 20),   -- adults' user ids and child ids
  reward text check (reward is null or length(reward) <= 60),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.challenge_checkins (
  challenge_id uuid not null references public.family_challenges on delete cascade,
  person_id uuid not null,
  on_date date not null,
  circle_id uuid not null references public.circles on delete cascade,
  by_user uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (challenge_id, person_id, on_date)
);

-- ── Access ────────────────────────────────────────────────────────────────
do $$
declare t text;
begin
  foreach t in array array['kid_missions','kid_mission_runs','kid_points','kid_rewards','kid_reward_requests',
                           'kid_cheers','family_challenges','challenge_checkins'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;
grant insert, update, delete on public.kid_missions, public.kid_rewards, public.family_challenges to authenticated;

create policy kid_missions_read on public.kid_missions for select to authenticated
  using (public.is_ayora_circle_member(circle_id) or child_id = public.famliq_kid_child());
create policy kid_runs_read on public.kid_mission_runs for select to authenticated
  using (public.is_ayora_circle_member(circle_id) or child_id = public.famliq_kid_child());
create policy kid_points_read on public.kid_points for select to authenticated
  using (public.is_ayora_circle_member(circle_id) or child_id = public.famliq_kid_child());
create policy kid_rewards_read on public.kid_rewards for select to authenticated
  using (public.is_ayora_circle_member(circle_id)
         or (active and exists (select 1 from public.kid_devices d where d.user_id = (select auth.uid())
                                  and d.circle_id = kid_rewards.circle_id
                                  and (cardinality(kid_rewards.for_ids) = 0 or d.child_id = any(kid_rewards.for_ids)))));
create policy kid_requests_read on public.kid_reward_requests for select to authenticated
  using (public.is_ayora_circle_member(circle_id) or child_id = public.famliq_kid_child());
create policy kid_cheers_read on public.kid_cheers for select to authenticated
  using (public.is_ayora_circle_member(circle_id) or child_id = public.famliq_kid_child());
create policy challenges_read on public.family_challenges for select to authenticated
  using (public.is_ayora_circle_member(circle_id) or public.famliq_kid_child() = any(people));
create policy checkins_read on public.challenge_checkins for select to authenticated
  using (public.is_ayora_circle_member(circle_id)
         or exists (select 1 from public.family_challenges c
                     where c.id = challenge_id and public.famliq_kid_child() = any(c.people)));

-- Adults add and change missions, rewards and challenges directly.
create policy kid_missions_write on public.kid_missions for insert to authenticated
  with check (public.is_ayora_circle_member(circle_id) and public.is_family_child(circle_id, child_id)
              and created_by = (select auth.uid()));
create policy kid_missions_update on public.kid_missions for update to authenticated
  using (public.is_ayora_circle_member(circle_id))
  with check (public.is_ayora_circle_member(circle_id) and public.is_family_child(circle_id, child_id));
create policy kid_missions_delete on public.kid_missions for delete to authenticated
  using (public.is_ayora_circle_member(circle_id));
create policy kid_rewards_write on public.kid_rewards for insert to authenticated
  with check (public.is_ayora_circle_member(circle_id) and created_by = (select auth.uid())
              and not exists (select 1 from unnest(for_ids) x(id) where not public.is_family_child(circle_id, x.id)));
create policy kid_rewards_update on public.kid_rewards for update to authenticated
  using (public.is_ayora_circle_member(circle_id))
  with check (public.is_ayora_circle_member(circle_id)
              and not exists (select 1 from unnest(for_ids) x(id) where not public.is_family_child(circle_id, x.id)));
create policy kid_rewards_delete on public.kid_rewards for delete to authenticated
  using (public.is_ayora_circle_member(circle_id));
create policy challenges_write on public.family_challenges for insert to authenticated
  with check (public.is_ayora_circle_member(circle_id) and created_by = (select auth.uid())
              and not exists (select 1 from unnest(people) x(id)
                               where not public.is_family_person(circle_id, x.id)));
create policy challenges_update on public.family_challenges for update to authenticated
  using (public.is_ayora_circle_member(circle_id))
  with check (public.is_ayora_circle_member(circle_id)
              and not exists (select 1 from unnest(people) x(id) where not public.is_family_person(circle_id, x.id)));
create policy challenges_delete on public.family_challenges for delete to authenticated
  using (public.is_ayora_circle_member(circle_id));

-- ── Functions ─────────────────────────────────────────────────────────────

-- ON16 — a parent makes a one-time code (15 minutes) for a child's own phone or tablet.
create function public.create_kid_device_code(p_child uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare fam uuid; c text; alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea; i int;
begin
  select circle_id into fam from public.family_children where id = p_child;
  if fam is null or not public.is_ayora_circle_member(fam) then raise exception 'Child unavailable'; end if;
  delete from public.kid_device_codes where child_id = p_child and used_at is null;
  loop
    -- 8 characters from the random bits of a fresh UUID (bytes 6 and 8 carry its version and variant)
    b := uuid_send(gen_random_uuid());
    c := '';
    foreach i in array array[0, 1, 2, 3, 4, 5, 10, 11] loop
      c := c || substr(alphabet, 1 + get_byte(b, i) % 32, 1);
    end loop;
    exit when not exists (select 1 from public.kid_device_codes where code = c);
  end loop;
  insert into public.kid_device_codes(code, circle_id, child_id, created_by, expires_at)
  values (c, fam, p_child, auth.uid(), now() + interval '15 minutes');
  return c;
end $$;

-- The kid's device (signed in without an email) links itself to the child with the code.
create function public.claim_kid_device(p_code text, p_label text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare k public.kid_device_codes; me uuid := auth.uid(); kid public.family_children;
begin
  if me is null then raise exception 'Sign in first'; end if;
  if not coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) then
    raise exception 'Use this on the child''s own device';
  end if;
  select * into k from public.kid_device_codes
   where code = upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')) for update;
  if not found or k.used_at is not null or k.expires_at < now() then
    raise exception 'That code didn''t work. Ask a parent for a new one';
  end if;
  update public.kid_device_codes set used_at = now() where code = k.code;
  insert into public.kid_devices(user_id, circle_id, child_id, label)
  values (me, k.circle_id, k.child_id, nullif(btrim(coalesce(p_label, '')), ''))
  on conflict (user_id) do update set circle_id = excluded.circle_id, child_id = excluded.child_id,
                                     label = excluded.label, last_seen = now();
  select * into kid from public.family_children where id = k.child_id;
  return jsonb_build_object('child_id', kid.id, 'name', kid.name, 'circle_id', kid.circle_id);
end $$;

create function public.remove_kid_device(p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.kid_devices d where d.user_id = p_user
     and (public.is_ayora_circle_member(d.circle_id) or d.user_id = auth.uid());
  if not found then raise exception 'Device unavailable'; end if;
end $$;

-- What a kid device needs about itself and its family (names only).
create function public.famliq_kid_profile() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'child', jsonb_build_object('id', c.id, 'name', c.name, 'born_on', c.born_on, 'mode', c.mode,
                                'pro_on', c.pro_on, 'quiet', c.quiet, 'circle_id', c.circle_id),
    'family', jsonb_build_object('id', f.id, 'name', f.name, 'timezone', f.timezone,
                                 'now', to_char(now() at time zone coalesce(f.timezone, 'UTC'), 'YYYY-MM-DD HH24:MI')),
    'adults', coalesce((select jsonb_agg(jsonb_build_object('id', m.user_id,
                          'name', coalesce(p.display_name, 'Parent')) order by m.joined_at)
                          from public.circle_members m left join public.profiles p on p.user_id = m.user_id
                         where m.circle_id = f.id), '[]'::jsonb),
    'kids', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name) order by k.created_at)
                        from public.family_children k where k.circle_id = f.id), '[]'::jsonb),
    'points', public.kid_balance(c.id))
  from public.kid_devices d
  join public.family_children c on c.id = d.child_id
  join public.circles f on f.id = c.circle_id
  where d.user_id = (select auth.uid());
$$;

-- A mission done (by the child, or by a parent). With "needs a photo" from a child, it waits for review.
create function public.kid_mark_done(p_mission uuid, p_on date, p_photo text, p_note text, p_by_kid boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare m public.kid_missions; r public.kid_mission_runs; kid boolean; review boolean; run_id uuid;
begin
  select * into m from public.kid_missions where id = p_mission and active;
  if not found or not public.can_act_for_child(m.child_id) then raise exception 'Mission unavailable'; end if;
  kid := coalesce(p_by_kid, false) or public.famliq_kid_child() = m.child_id;
  if p_on is null or p_on not between current_date - 2 and current_date + 1 then
    raise exception 'That day is too far away';
  end if;
  if (cardinality(m.days) > 0 and not extract(isodow from p_on)::int = any(m.days))
     or (cardinality(m.days) = 0 and p_on <> m.due_on) then
    raise exception 'This mission isn''t for that day';
  end if;
  if p_photo is not null and p_photo not like m.circle_id::text || '/' || m.child_id::text || '/%' then
    raise exception 'Photo unavailable';
  end if;
  review := kid and m.needs_photo;
  if review and p_photo is null then raise exception 'Add a photo first'; end if;
  select * into r from public.kid_mission_runs where mission_id = m.id and on_date = p_on for update;
  if found and r.status <> 'redo' then raise exception 'Already done'; end if;
  if found then
    update public.kid_mission_runs set
      status = case when review then 'review' else 'approved' end,
      photo_path = coalesce(p_photo, photo_path), kid_note = coalesce(nullif(btrim(p_note), ''), kid_note),
      points = case when review then 0 when r.keep_points then m.points else 0 end,
      done_at = now(), done_by = auth.uid()
    where id = r.id returning id into run_id;
    if not review and r.keep_points then
      insert into public.kid_points(circle_id, child_id, delta, reason, ref, by_user)
      values (m.circle_id, m.child_id, m.points, 'mission', run_id, auth.uid());
    end if;
  else
    insert into public.kid_mission_runs(circle_id, mission_id, child_id, on_date, status, photo_path, kid_note, points, done_by)
    values (m.circle_id, m.id, m.child_id, p_on, case when review then 'review' else 'approved' end, p_photo,
            nullif(btrim(coalesce(p_note, '')), ''), case when review then 0 else m.points end, auth.uid())
    returning id into run_id;
    if not review then
      insert into public.kid_points(circle_id, child_id, delta, reason, ref, by_user)
      values (m.circle_id, m.child_id, m.points, 'mission', run_id, auth.uid());
    end if;
  end if;
  return run_id;
end $$;

-- KD4 / KD18 — a parent approves the photo (points land) or asks to redo.
create function public.review_kid_run(p_run uuid, p_approve boolean, p_note text, p_keep_points boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare r public.kid_mission_runs; m public.kid_missions;
begin
  select * into r from public.kid_mission_runs where id = p_run for update;
  if not found or not public.is_ayora_circle_member(r.circle_id) then raise exception 'Mission unavailable'; end if;
  if r.status <> 'review' then raise exception 'This was already reviewed'; end if;
  select * into m from public.kid_missions where id = r.mission_id;
  if p_approve then
    update public.kid_mission_runs set status = 'approved', points = case when r.keep_points then m.points else 0 end,
           parent_note = nullif(btrim(coalesce(p_note, '')), ''), reviewed_by = auth.uid(), reviewed_at = now()
     where id = r.id;
    if r.keep_points then
      insert into public.kid_points(circle_id, child_id, delta, reason, ref, by_user)
      values (r.circle_id, r.child_id, m.points, 'mission', r.id, auth.uid());
    end if;
  else
    update public.kid_mission_runs set status = 'redo', parent_note = nullif(btrim(coalesce(p_note, '')), ''),
           keep_points = coalesce(p_keep_points, true), reviewed_by = auth.uid(), reviewed_at = now()
     where id = r.id;
  end if;
end $$;

-- A child asks for a reward (it waits for a parent's OK, unless the reward doesn't need one).
create function public.kid_request_reward(p_reward uuid, p_child uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare w public.kid_rewards; held int; req uuid; fam uuid;
begin
  select circle_id into fam from public.family_children where id = p_child;
  select * into w from public.kid_rewards where id = p_reward and active and circle_id = fam;
  if not found or not public.can_act_for_child(p_child)
     or (cardinality(w.for_ids) > 0 and not p_child = any(w.for_ids)) then
    raise exception 'Reward unavailable';
  end if;
  if exists (select 1 from public.kid_reward_requests where reward_id = w.id and child_id = p_child and status = 'pending') then
    raise exception 'Already asked — waiting for a parent';
  end if;
  select coalesce(sum(cost), 0) into held from public.kid_reward_requests where child_id = p_child and status = 'pending';
  if public.kid_balance(p_child) - held < w.cost then raise exception 'Not enough points yet'; end if;
  insert into public.kid_reward_requests(circle_id, reward_id, child_id, cost, status, decided_at)
  values (fam, w.id, p_child, w.cost, case when w.needs_ok then 'pending' else 'approved' end,
          case when w.needs_ok then null else now() end)
  returning id into req;
  if not w.needs_ok then
    insert into public.kid_points(circle_id, child_id, delta, reason, ref, by_user)
    values (fam, p_child, -w.cost, 'reward', req, auth.uid());
  end if;
  return req;
end $$;

create function public.decide_reward_request(p_request uuid, p_approve boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare q public.kid_reward_requests;
begin
  select * into q from public.kid_reward_requests where id = p_request for update;
  if not found or not public.is_ayora_circle_member(q.circle_id) then raise exception 'Request unavailable'; end if;
  if q.status <> 'pending' then raise exception 'This was already answered'; end if;
  if p_approve and public.kid_balance(q.child_id) < q.cost then raise exception 'Not enough points any more'; end if;
  update public.kid_reward_requests set status = case when p_approve then 'approved' else 'declined' end,
         decided_by = auth.uid(), decided_at = now() where id = q.id;
  if p_approve then
    insert into public.kid_points(circle_id, child_id, delta, reason, ref, by_user)
    values (q.circle_id, q.child_id, -q.cost, 'reward', q.id, auth.uid());
  end if;
end $$;

-- KD19 — a cheer from a parent, with a badge and optional bonus points.
create function public.send_kid_cheer(p_child uuid, p_badge text, p_points integer, p_note text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare fam uuid; id_ uuid;
begin
  select circle_id into fam from public.family_children where id = p_child;
  if fam is null or not public.is_ayora_circle_member(fam) then raise exception 'Child unavailable'; end if;
  if p_badge is null and nullif(btrim(coalesce(p_note, '')), '') is null then raise exception 'Pick a badge or write a note'; end if;
  insert into public.kid_cheers(circle_id, child_id, from_user, badge, points, note)
  values (fam, p_child, auth.uid(), p_badge, coalesce(p_points, 0), nullif(btrim(coalesce(p_note, '')), ''))
  returning id into id_;
  if coalesce(p_points, 0) > 0 then
    insert into public.kid_points(circle_id, child_id, delta, reason, ref, by_user)
    values (fam, p_child, p_points, 'cheer', id_, auth.uid());
  end if;
  return id_;
end $$;

create function public.mark_kid_cheers_seen(p_child uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.can_act_for_child(p_child) then raise exception 'Child unavailable'; end if;
  update public.kid_cheers set seen_at = now() where child_id = p_child and seen_at is null;
end $$;

-- KD22 — "done today" for one person in a family challenge. Kids check in for themselves only.
create function public.challenge_checkin(p_challenge uuid, p_person uuid, p_on date, p_done boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.family_challenges; kid uuid := public.famliq_kid_child();
begin
  select * into c from public.family_challenges where id = p_challenge;
  if not found or not (public.is_ayora_circle_member(c.circle_id) or (kid is not null and kid = p_person)) then
    raise exception 'Challenge unavailable';
  end if;
  if not p_person = any(c.people) then raise exception 'They aren''t in this challenge'; end if;
  if p_on is null or p_on < c.starts_on or p_on >= c.starts_on + c.days or p_on > current_date + 1 then
    raise exception 'That day isn''t part of the challenge';
  end if;
  if p_done then
    insert into public.challenge_checkins(challenge_id, person_id, on_date, circle_id, by_user)
    values (c.id, p_person, p_on, c.circle_id, auth.uid()) on conflict do nothing;
  else
    delete from public.challenge_checkins where challenge_id = c.id and person_id = p_person and on_date = p_on;
  end if;
end $$;

-- KD23 / KD24 — quiet time, Play or Pro (now, or on a date), keeping points or starting fresh.
create function public.save_kid_settings(p_child uuid, p_mode text, p_pro_on date, p_quiet jsonb, p_reset_points boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare fam uuid; bal int;
begin
  select circle_id into fam from public.family_children where id = p_child;
  if fam is null or not public.is_ayora_circle_member(fam) then raise exception 'Child unavailable'; end if;
  if p_mode is null or p_mode not in ('play','pro') then raise exception 'Choose Play or Pro'; end if;
  if p_quiet is null or jsonb_typeof(p_quiet) <> 'object' then raise exception 'Check the quiet time'; end if;
  update public.family_children set mode = p_mode, pro_on = case when p_mode = 'pro' then null else p_pro_on end,
         quiet = p_quiet where id = p_child;
  if coalesce(p_reset_points, false) then
    bal := public.kid_balance(p_child);
    if bal <> 0 then
      insert into public.kid_points(circle_id, child_id, delta, reason, note, by_user)
      values (fam, p_child, -bal, 'adjust', 'Started fresh', auth.uid());
    end if;
  end if;
end $$;

revoke execute on function public.famliq_kid_child(), public.can_act_for_child(uuid), public.kid_balance(uuid),
  public.create_kid_device_code(uuid), public.claim_kid_device(text, text), public.remove_kid_device(uuid),
  public.famliq_kid_profile(), public.kid_mark_done(uuid, date, text, text, boolean),
  public.review_kid_run(uuid, boolean, text, boolean), public.kid_request_reward(uuid, uuid),
  public.decide_reward_request(uuid, boolean), public.send_kid_cheer(uuid, text, integer, text),
  public.mark_kid_cheers_seen(uuid), public.challenge_checkin(uuid, uuid, date, boolean),
  public.save_kid_settings(uuid, text, date, jsonb, boolean)
  from public, anon;
grant execute on function public.famliq_kid_child(), public.can_act_for_child(uuid), public.kid_balance(uuid),
  public.create_kid_device_code(uuid), public.claim_kid_device(text, text), public.remove_kid_device(uuid),
  public.famliq_kid_profile(), public.kid_mark_done(uuid, date, text, text, boolean),
  public.review_kid_run(uuid, boolean, text, boolean), public.kid_request_reward(uuid, uuid),
  public.decide_reward_request(uuid, boolean), public.send_kid_cheer(uuid, text, integer, text),
  public.mark_kid_cheers_seen(uuid), public.challenge_checkin(uuid, uuid, date, boolean),
  public.save_kid_settings(uuid, text, date, jsonb, boolean)
  to authenticated;
revoke execute on function public.famliq_block_anonymous() from public, anon, authenticated;

commit;
SQL
apply 20261128000701_famliq_kids_storage.sql supabase_admin <<'SQL'
-- Famliq Kids: mission proof photos. Applied as supabase_admin (policies on storage.objects).
-- Files live at <family id>/<child id>/<name>; the child's own device and the family's adults can see them.
begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('kids', 'kids', false, 10485760, array['image/jpeg','image/png','image/webp','image/heic','image/heif'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
                               allowed_mime_types = excluded.allowed_mime_types;

create function public.kids_file_ok(p_name text, p_adults_only boolean) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_name !~ '\.\.' and exists (
    select 1 from public.family_children c
     where split_part(p_name, '/', 1) = c.circle_id::text
       and split_part(p_name, '/', 2) = c.id::text
       and split_part(p_name, '/', 3) <> ''
       and (public.is_ayora_circle_member(c.circle_id)
            or (not p_adults_only and exists (select 1 from public.kid_devices d
                                               where d.child_id = c.id and d.user_id = (select auth.uid())))));
$$;
revoke execute on function public.kids_file_ok(text, boolean) from public, anon;
grant execute on function public.kids_file_ok(text, boolean) to authenticated;

drop policy if exists famliq_kids_read on storage.objects;
drop policy if exists famliq_kids_upload on storage.objects;
drop policy if exists famliq_kids_delete on storage.objects;
create policy famliq_kids_read on storage.objects for select to authenticated
  using (bucket_id = 'kids' and public.kids_file_ok(name, false));
create policy famliq_kids_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'kids' and public.kids_file_ok(name, false));
create policy famliq_kids_delete on storage.objects for delete to authenticated
  using (bucket_id = 'kids' and public.kids_file_ok(name, true));

commit;
SQL
apply 20261128000702_famliq_kids_school.sql <<'SQL'
-- Famliq Kids Pro (KP3, KP18): a child's own device can read that child's subjects, homework,
-- exams and timetable. Notes from school stay with the adults.
begin;

create policy school_subjects_kid on public.school_subjects for select to authenticated
  using (child_id = public.famliq_kid_child());
create policy school_homework_kid on public.school_homework for select to authenticated
  using (child_id = public.famliq_kid_child());
create policy school_exams_kid on public.school_exams for select to authenticated
  using (child_id = public.famliq_kid_child());
create policy school_timetables_kid on public.school_timetables for select to authenticated
  using (child_id = public.famliq_kid_child());

commit;
SQL
# Kid devices sign in without an email (an anonymous sign-in), then link to a child with a parent's one-time code.
if grep -q 'GOTRUE_EXTERNAL_ANONYMOUS_USERS_ENABLED' docker-compose.yml; then
  if ! grep -q '^ENABLE_ANONYMOUS_USERS=true' .env; then
    if grep -q '^ENABLE_ANONYMOUS_USERS=' .env; then sed -i 's/^ENABLE_ANONYMOUS_USERS=.*/ENABLE_ANONYMOUS_USERS=true/' .env
    else echo 'ENABLE_ANONYMOUS_USERS=true' >> .env; fi
    docker compose up -d auth >/dev/null 2>&1 && sleep 8
  fi
  echo "   kid devices: sign-in without email is on"
else
  echo "   kid devices: this server's auth service has no anonymous sign-in setting (Kids mode on a parent's phone still works)"
fi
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
