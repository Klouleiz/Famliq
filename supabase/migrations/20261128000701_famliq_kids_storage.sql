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
