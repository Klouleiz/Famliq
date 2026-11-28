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
