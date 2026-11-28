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
