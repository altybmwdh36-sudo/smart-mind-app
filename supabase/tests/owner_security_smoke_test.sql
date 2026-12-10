-- SMART MIND owner-security smoke test.
-- Run manually against a disposable/staging database after the migration.
-- All data changes are inside a transaction and are rolled back at the end.
begin;

do $$
declare
  v_owner_id uuid;
  v_member_id uuid;
begin
  select u.id into v_owner_id
  from auth.users u
  where lower(u.email) = 'altybmwdh36@gmail.com'
    and u.email_confirmed_at is not null;

  if v_owner_id is null then
    raise exception 'TEST BLOCKED: verified owner Auth account was not found';
  end if;

  select p.id into v_member_id
  from public.profiles p
  where p.id <> v_owner_id
    and p.role = 'member'
  order by p.created_at
  limit 1;

  if v_member_id is null then
    raise exception 'TEST BLOCKED: no ordinary member profile is available for the negative test';
  end if;

  -- Simulate a normal member JWT.
  perform set_config('request.jwt.claim.sub', v_member_id::text, true);
  if public.is_smart_mind_owner() then
    raise exception 'FAIL: ordinary member was identified as owner';
  end if;

  begin
    update public.profiles
       set role = 'admin'
     where id = v_member_id;
    raise exception 'FAIL: ordinary member changed their own role';
  exception
    when insufficient_privilege then
      null; -- Expected SQLSTATE 42501 from the database trigger.
  end;

  -- Simulate the verified owner JWT and verify owner-only role management.
  perform set_config('request.jwt.claim.sub', v_owner_id::text, true);
  if not public.is_smart_mind_owner() then
    raise exception 'FAIL: verified owner was not recognized';
  end if;

  update public.profiles
     set role = 'admin'
   where id = v_member_id;

  update public.profiles
     set role = 'member'
   where id = v_member_id;

  raise notice 'PASS: verified owner recognized; ordinary member role escalation blocked; owner role management allowed.';
end;
$$;

rollback;
