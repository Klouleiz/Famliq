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
