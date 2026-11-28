\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-4000-8000-000000000011','owner@example.test',now()),
 ('00000000-0000-4000-8000-000000000012','member@example.test',now()),
 ('00000000-0000-4000-8000-000000000013','outsider@example.test',now());
set local role authenticated;
do $$
declare
  owner_id constant uuid := '00000000-0000-4000-8000-000000000011';
  member_id constant uuid := '00000000-0000-4000-8000-000000000012';
  outsider_id constant uuid := '00000000-0000-4000-8000-000000000013';
  circle uuid;
  invitation uuid;
  join_code text;
  revoked uuid;
  task uuid;
begin
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  circle := public.create_ayora_circle('Test household','Asia/Dubai');
  revoked := public.create_ayora_invite(circle,'member@example.test');
  perform public.revoke_ayora_invite(revoked);
  join_code := public.create_famliq_invite(circle,'member@example.test');
  select id into invitation from public.circle_invites where code=join_code;
  if invitation is null or join_code !~ '^[A-F0-9]{16}$' then
    raise exception 'Invite did not produce a valid code';
  end if;

  perform set_config('request.jwt.claim.sub',outsider_id::text,true);
  begin
    perform public.accept_famliq_invite(join_code);
    raise exception 'Outsider accepted invite';
  exception when raise_exception then
    if sqlerrm <> 'Invitation is unavailable for this account' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub',member_id::text,true);
  begin
    perform public.accept_ayora_invite(revoked);
    raise exception 'Revoked invite was accepted';
  exception when raise_exception then
    if sqlerrm <> 'Invitation is unavailable for this account' then raise; end if;
  end;
  if public.accept_famliq_invite(lower(substr(join_code,1,4)||'-'||substr(join_code,5))) is distinct from circle then
    raise exception 'Invitation did not return the circle';
  end if;
  begin
    perform public.accept_famliq_invite(join_code);
    raise exception 'Invitation was accepted twice';
  exception when raise_exception then
    if sqlerrm <> 'Invitation is unavailable for this account' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  task := public.assign_ayora_task(circle,member_id,'School pickup','2026-11-20 15:30');
  begin
    perform public.respond_ayora_task(task,true);
    raise exception 'Owner responded for assignee';
  exception when raise_exception then
    if sqlerrm <> 'Pending assignment unavailable' then raise; end if;
  end;
  perform set_config('request.jwt.claim.sub',member_id::text,true);
  if not exists (select 1 from public.ayora_briefing(circle)
      where id=task and status='Pending' and local_due='2026-11-20 15:30') then
    raise exception 'Member briefing does not show pending task at family time';
  end if;
  perform public.respond_ayora_task(task,true);
  perform set_config('request.jwt.claim.sub',owner_id::text,true);
  if not exists (select 1 from public.ayora_briefing(circle) where id=task and status='Accepted') then
    raise exception 'Owner briefing does not show accepted task';
  end if;
  perform set_config('request.jwt.claim.sub',outsider_id::text,true);
  if exists (select 1 from public.circles where id=circle)
     or exists (select 1 from public.circle_invites where id=invitation)
     or exists (select 1 from public.family_tasks where id=task)
     or exists (select 1 from public.ayora_briefing(circle)) then
    raise exception 'Outsider sees private circle records';
  end if;
end $$;
rollback;
