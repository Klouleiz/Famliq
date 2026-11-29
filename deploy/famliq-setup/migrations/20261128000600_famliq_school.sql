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
