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
