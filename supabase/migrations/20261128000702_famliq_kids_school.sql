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
