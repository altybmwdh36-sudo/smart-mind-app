-- SMART MIND: restore owner permissions only for the pre-verified owner identity.
-- Username is never used as proof of identity. No new auth account may claim ownership.

alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check
  check (role in ('member', 'admin', 'owner'));

create or replace function public.is_smart_mind_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner', 'admin')
  );
$$;

create or replace function public.is_smart_mind_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'owner'
  );
$$;

-- The UUID is pinned to the owner's already-existing Supabase Auth account.
-- The confirmed email check is an additional proof; this RPC accepts no user-supplied identity.
create or replace function public.restore_smart_mind_owner_access()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text;
  v_confirmed_at timestamptz;
begin
  if auth.uid() is null then
    raise exception 'authentication required' using errcode = '28000';
  end if;

  select lower(coalesce(u.email, '')), u.email_confirmed_at
    into v_email, v_confirmed_at
  from auth.users u
  where u.id = auth.uid();

  if auth.uid() <> '06d4568a-28fa-4b9b-ad99-0359b430e823'::uuid
     or v_email <> 'altybmwdh36@gmail.com'
     or v_confirmed_at is null then
    raise exception 'verified owner identity required' using errcode = '42501';
  end if;

  insert into public.profiles (id, username, phone, role)
  values (auth.uid(), 'أبو الطيب معوضه', null, 'owner')
  on conflict (id) do update
    set role = 'owner';
end;
$$;

revoke all on function public.is_smart_mind_admin() from public, anon;
revoke all on function public.is_smart_mind_owner() from public, anon;
revoke all on function public.restore_smart_mind_owner_access() from public, anon;
grant execute on function public.is_smart_mind_admin() to authenticated;
grant execute on function public.is_smart_mind_owner() to authenticated;
grant execute on function public.restore_smart_mind_owner_access() to authenticated;
