-- SMART MIND: align database authorization roles with the app role model.
-- Existing role assignments are preserved; this migration does not promote any account.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check
  check (role in ('member', 'admin', 'owner', 'super_admin'));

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
      and p.role in ('admin', 'owner', 'super_admin')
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
      and p.role in ('owner', 'super_admin')
  );
$$;

revoke all on function public.is_smart_mind_admin() from public, anon;
revoke all on function public.is_smart_mind_owner() from public, anon;
grant execute on function public.is_smart_mind_admin() to authenticated;
grant execute on function public.is_smart_mind_owner() to authenticated;
