-- SMART MIND: finalize owner / assistant-manager authorization.
-- Apply only to the SMART MIND Supabase project after the existing account
-- and owner-first security migrations.

-- Reassert the protected role model. Clients may edit username only.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check
  check (role in ('member', 'admin', 'owner'));

alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
revoke update on public.profiles from anon, authenticated;
grant update (username) on public.profiles to authenticated;

create or replace function public.is_smart_mind_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role in ('admin', 'owner')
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
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'owner'
  );
$$;

revoke all on function public.is_smart_mind_admin() from public, anon;
revoke all on function public.is_smart_mind_owner() from public, anon;
grant execute on function public.is_smart_mind_admin() to authenticated;
grant execute on function public.is_smart_mind_owner() to authenticated;

-- Assistant managers must not read the subscriber directory or subscription rows.
-- Members retain access to their own subscription only; the owner can read all.
alter table public.subscriptions enable row level security;
drop policy if exists "admins read subscriptions" on public.subscriptions;
drop policy if exists "owner reads all subscriptions" on public.subscriptions;
create policy "owner reads all subscriptions"
on public.subscriptions for select to authenticated
using (public.is_smart_mind_owner());

-- Only a verified owner may appoint or revoke an assistant manager.
-- The owner role is never assignable through this RPC.
create or replace function public.set_smart_mind_admin_role(
  p_user_id uuid,
  p_make_admin boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_smart_mind_owner() then
    raise exception 'owner authorization required' using errcode = '42501';
  end if;

  if p_user_id is null or p_user_id = auth.uid() then
    raise exception 'invalid target account' using errcode = '42501';
  end if;

  if p_make_admin then
    update public.profiles p
    set role = 'admin'
    where p.id = p_user_id
      and p.role = 'member'
      and exists (
        select 1
        from public.subscriptions s
        where s.user_id = p.id
          and s.plan = 'free'
          and s.status = 'active'
      );
  else
    update public.profiles p
    set role = 'member'
    where p.id = p_user_id
      and p.role = 'admin';
  end if;

  if not found then
    raise exception 'eligible member or assistant manager not found'
      using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.set_smart_mind_admin_role(uuid, boolean) from public, anon;
grant execute on function public.set_smart_mind_admin_role(uuid, boolean) to authenticated;

-- Owner-only list of assistant managers.
create or replace function public.get_smart_mind_admin_users()
returns table(user_id uuid, username text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.username, p.created_at
  from public.profiles p
  where p.role = 'admin'
    and public.is_smart_mind_owner()
  order by p.created_at asc;
$$;

-- Only active free subscribers can be appointed as assistant managers.
create or replace function public.get_smart_mind_manager_candidates()
returns table(user_id uuid, username text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.username, p.created_at
  from public.profiles p
  join public.subscriptions s on s.user_id = p.id
  where p.role = 'member'
    and s.plan = 'free'
    and s.status = 'active'
    and char_length(trim(coalesce(p.username, ''))) >= 2
    and public.is_smart_mind_owner()
  order by p.created_at asc;
$$;

revoke all on function public.get_smart_mind_admin_users() from public, anon;
revoke all on function public.get_smart_mind_manager_candidates() from public, anon;
grant execute on function public.get_smart_mind_admin_users() to authenticated;
grant execute on function public.get_smart_mind_manager_candidates() to authenticated;

-- Subscribers and subscription controls are owner-only, never assistant-admin.
revoke all on function public.get_smart_mind_admin_subscribers() from public, anon;
grant execute on function public.get_smart_mind_admin_subscribers() to authenticated;
revoke all on function public.set_smart_mind_subscription_status(uuid, text) from public, anon;
grant execute on function public.set_smart_mind_subscription_status(uuid, text) to authenticated;

-- The owner must be promoted manually in the Supabase SQL Editor only after
-- matching the exact Auth user UUID to the owner's signed-in account:
-- update public.profiles set role = 'owner'
-- where id = 'VERIFIED_OWNER_AUTH_UUID' and role in ('member', 'admin');
-- Verify exactly one row was updated. Never promote by username alone.
