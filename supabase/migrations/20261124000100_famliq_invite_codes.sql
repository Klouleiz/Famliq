begin;

alter table public.circle_invites add column code text
  generated always as (upper(right(replace(id::text, '-', ''), 16))) stored;
alter table public.circle_invites add constraint circle_invites_code_key unique(code);

create function public.create_famliq_invite(p_circle uuid, p_email text)
returns text language plpgsql security definer set search_path = '' as $$
declare invitation uuid;
begin
  invitation := public.create_ayora_invite(p_circle,p_email);
  return (select code from public.circle_invites where id=invitation);
end $$;

create function public.accept_famliq_invite(p_code text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare invitation uuid;
begin
  select id into invitation from public.circle_invites
    where code=upper(regexp_replace(btrim(p_code),'[[:space:]-]','','g'));
  return public.accept_ayora_invite(invitation);
end $$;

revoke execute on function public.create_famliq_invite(uuid,text),
  public.accept_famliq_invite(text) from public, anon, authenticated;
grant execute on function public.create_famliq_invite(uuid,text),
  public.accept_famliq_invite(text) to authenticated;

commit;
