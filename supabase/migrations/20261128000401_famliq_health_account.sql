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
