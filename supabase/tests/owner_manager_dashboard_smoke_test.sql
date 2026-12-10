-- SMART MIND owner/manager security smoke test.
-- Run only on a disposable/staging database after registering the owner UUID.
-- Replace the two UUID values below. All test changes are rolled back.

begin;

do $$
declare
  v_owner uuid := '00000000-0000-0000-0000-000000000001';
  v_member uuid := '00000000-0000-0000-0000-000000000002';
begin
  if not exists(select 1 from public.smart_mind_owners where user_id=v_owner) then
    raise exception 'TEST BLOCKED: owner UUID is not registered';
  end if;
  if not exists(select 1 from public.profiles where id=v_member and role='member') then
    raise exception 'TEST BLOCKED: test member UUID is not a member profile';
  end if;

  -- A normal member cannot become an owner or administrator.
  perform set_config('request.jwt.claim.sub',v_member::text,true);
  if public.is_smart_mind_owner() or public.is_smart_mind_admin_or_owner() then
    raise exception 'FAIL: ordinary member received staff access';
  end if;

  begin
    update public.profiles set role='admin' where id=v_member;
    raise exception 'FAIL: member role escalation was allowed';
  exception when insufficient_privilege then
    null;
  end;

  begin
    perform public.set_smart_mind_manager(v_member,true);
    raise exception 'FAIL: member assigned a manager';
  exception when insufficient_privilege then
    null;
  end;

  -- The registered owner can manage one test manager, then revoke it.
  perform set_config('request.jwt.claim.sub',v_owner::text,true);
  if not public.is_smart_mind_owner() or not public.is_smart_mind_admin_or_owner() then
    raise exception 'FAIL: registered owner was not recognized';
  end if;

  perform public.set_smart_mind_manager(v_member,true);
  if not exists(select 1 from public.smart_mind_managers where user_id=v_member) then
    raise exception 'FAIL: owner could not grant manager access';
  end if;
  perform public.set_smart_mind_manager(v_member,false);

  -- A normal member cannot ban accounts.
  perform set_config('request.jwt.claim.sub',v_member::text,true);
  begin
    perform public.set_smart_mind_user_ban(v_owner,'unauthorized test',true);
    raise exception 'FAIL: ordinary member was able to ban an account';
  exception when insufficient_privilege then
    null;
  end;

  -- Owner can ban a member; the member gate must detect the active ban.
  perform set_config('request.jwt.claim.sub',v_owner::text,true);
  perform public.set_smart_mind_user_ban(v_member,'staging smoke test',true);
  perform set_config('request.jwt.claim.sub',v_member::text,true);
  if not public.is_smart_mind_user_banned() then
    raise exception 'FAIL: active member ban was not detected';
  end if;

  -- Owner can revoke the ban and restore access.
  perform set_config('request.jwt.claim.sub',v_owner::text,true);
  perform public.set_smart_mind_user_ban(v_member,'',false);
  perform set_config('request.jwt.claim.sub',v_member::text,true);
  if public.is_smart_mind_user_banned() then
    raise exception 'FAIL: revoked member ban still blocks access';
  end if;

  raise notice 'PASS: owner verified; member escalation blocked; owner can grant and revoke manager access.';
end;
$$;

rollback;
