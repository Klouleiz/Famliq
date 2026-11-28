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
