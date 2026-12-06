-- SMART MIND: owner-only subscriber directory and member activity.
-- Apply this migration to the SMART MIND Supabase project only.

-- Ensure the owner role and its authorization helper exist even when the
-- previous hardening migration was not yet applied to an existing project.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check
  check (role in ('member', 'admin', 'owner'));

create or replace function public.is_smart_mind_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role = 'owner'
  );
$$;
revoke all on function public.is_smart_mind_owner() from public, anon;
grant execute on function public.is_smart_mind_owner() to authenticated;

alter table public.profiles
  add column if not exists last_seen_at timestamptz;

create or replace function public.touch_smart_mind_activity()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;

  update public.profiles
  set last_seen_at = now()
  where id = auth.uid();
end;
$$;

revoke all on function public.touch_smart_mind_activity() from public, anon;
grant execute on function public.touch_smart_mind_activity() to authenticated;

-- Replace the prior admin-visible directory with an owner-only directory.
drop function if exists public.get_smart_mind_admin_subscribers();

create function public.get_smart_mind_admin_subscribers()
returns table(
  user_id uuid,
  username text,
  status text,
  created_at timestamptz,
  last_seen_at timestamptz,
  published_video_count bigint
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    p.id,
    p.username,
    coalesce(s.status, 'cancelled'),
    p.created_at,
    p.last_seen_at,
    count(v.id) filter (where v.status = 'approved')
  from public.profiles p
  left join public.subscriptions s
    on s.user_id = p.id and s.plan = 'free'
  left join public.video_submissions v
    on v.user_id = p.id
  where p.role = 'member'
    and public.is_smart_mind_owner()
  group by p.id, p.username, s.status, p.created_at, p.last_seen_at
  order by p.created_at desc;
$$;

revoke all on function public.get_smart_mind_admin_subscribers() from public, anon;
grant execute on function public.get_smart_mind_admin_subscribers() to authenticated;

-- Subscription status changes are reserved for the verified owner, not assistant admins.
create or replace function public.set_smart_mind_subscription_status(
  p_user_id uuid,
  p_status text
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

  if p_status not in ('active', 'cancelled') then
    raise exception 'invalid subscription status' using errcode = '22023';
  end if;

  insert into public.subscriptions (user_id, plan, status)
  select p.id, 'free', p_status
  from public.profiles p
  where p.id = p_user_id
    and p.role = 'member'
  on conflict (user_id) do update
    set plan = excluded.plan,
        status = excluded.status;

  if not found then
    raise exception 'member profile not found' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.set_smart_mind_subscription_status(uuid, text) from public, anon;
grant execute on function public.set_smart_mind_subscription_status(uuid, text) to authenticated;
