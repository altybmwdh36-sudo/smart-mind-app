-- SMART MIND owner-only security layer.
-- Isolated migration: does not modify Flutter code, video playback, publishing,
-- storage buckets, or existing video records.
-- Owner identity is the already-confirmed Supabase Auth email, not a profile
-- username or a client-editable role field.

create or replace function public.is_smart_mind_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from auth.users u
    where u.id = auth.uid()
      and lower(u.email) = 'altybmwdh36@gmail.com'
      and u.email_confirmed_at is not null
  );
$$;

create or replace function public.is_smart_mind_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_smart_mind_owner()
    or exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and p.role = 'admin'
    );
$$;

create or replace function public.is_smart_mind_admin_or_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_smart_mind_admin();
$$;

-- A database trigger prevents clients and ordinary administrators from
-- granting, changing, or removing privileged profile roles directly.
create or replace function public.guard_smart_mind_privileged_profile_role()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.role in ('admin', 'owner', 'super_admin')
       and not public.is_smart_mind_owner() then
      raise exception 'Only the verified SMART MIND owner can create privileged profiles'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if new.role is distinct from old.role
     and not public.is_smart_mind_owner() then
    raise exception 'Only the verified SMART MIND owner can change profile roles'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

drop trigger if exists smart_mind_guard_privileged_profile_role
  on public.profiles;

create trigger smart_mind_guard_privileged_profile_role
before insert or update of role
on public.profiles
for each row
execute function public.guard_smart_mind_privileged_profile_role();

-- The owner-check is safe for authenticated app calls only.
revoke all on function public.is_smart_mind_owner() from public, anon;
revoke all on function public.is_smart_mind_admin() from public, anon;
revoke all on function public.is_smart_mind_admin_or_owner() from public, anon;
revoke all on function public.guard_smart_mind_privileged_profile_role() from public, anon;

grant execute on function public.is_smart_mind_owner() to authenticated;
grant execute on function public.is_smart_mind_admin() to authenticated;
grant execute on function public.is_smart_mind_admin_or_owner() to authenticated;

comment on function public.is_smart_mind_owner() is
  'True only for the authenticated, email-confirmed SMART MIND owner account.';
comment on trigger smart_mind_guard_privileged_profile_role on public.profiles is
  'Blocks non-owner changes to admin/owner/super_admin profile roles.';
