-- SMART MIND: distinguish real subscribers from owner-created test profiles.
-- Existing rows remain real by default; the owner explicitly marks test profiles
-- from the dashboard. Test profiles are excluded from all subscriber totals.

alter table public.profiles
  add column if not exists is_test_account boolean not null default false;

-- Return the flag so the owner can identify and classify test profiles.
drop function if exists public.get_smart_mind_dashboard_subscribers();
create function public.get_smart_mind_dashboard_subscribers()
returns table(
  user_id uuid,
  username text,
  subscription_status text,
  joined_at timestamptz,
  last_seen_at timestamptz,
  app_open_count bigint,
  is_test_account boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  return query
    select p.id,
           coalesce(p.username, ''),
           coalesce(s.status, 'cancelled'),
           p.created_at,
           a.last_seen_at,
           coalesce(a.app_open_count, 0),
           coalesce(p.is_test_account, false)
    from public.profiles p
    left join public.subscriptions s
      on s.user_id = p.id and s.plan = 'free'
    left join public.smart_mind_activity a
      on a.user_id = p.id
    where p.role = 'member'
      and length(trim(coalesce(p.username, ''))) >= 2
    order by a.last_seen_at desc nulls last, p.created_at desc;
end;
$$;

revoke all on function public.get_smart_mind_dashboard_subscribers() from public, anon;
grant execute on function public.get_smart_mind_dashboard_subscribers() to authenticated;

-- Only the verified owner can classify a profile as a test account.
create or replace function public.set_smart_mind_test_account(
  p_user_id uuid,
  p_is_test_account boolean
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

  update public.profiles
  set is_test_account = p_is_test_account
  where id = p_user_id
    and role = 'member';

  if not found then
    raise exception 'member profile not found or protected' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.set_smart_mind_test_account(uuid, boolean) from public, anon;
grant execute on function public.set_smart_mind_test_account(uuid, boolean) to authenticated;

-- Keep all visible subscriber totals consistent by excluding flagged test rows.
create or replace function public.get_smart_mind_subscriber_count()
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)
  from public.subscriptions s
  join public.profiles p on p.id = s.user_id
  where s.plan = 'free'
    and s.status = 'active'
    and p.role = 'member'
    and length(trim(coalesce(p.username, ''))) >= 2
    and not coalesce(p.is_test_account, false);
$$;

create or replace function public.get_smart_mind_admin_subscribers()
returns table(user_id uuid, username text, status text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.username, coalesce(s.status, 'cancelled'), p.created_at
  from public.profiles p
  left join public.subscriptions s on s.user_id = p.id and s.plan = 'free'
  where public.is_smart_mind_admin()
    and p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2
    and not coalesce(p.is_test_account, false)
  order by p.created_at desc;
$$;

create or replace function public.get_smart_mind_manager_candidates()
returns table(user_id uuid, username text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.username, p.created_at
  from public.profiles p
  where p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2
    and not coalesce(p.is_test_account, false)
    and public.is_smart_mind_owner()
  order by p.created_at asc;
$$;

create or replace function public.get_smart_mind_dashboard_summary()
returns table(
  active_subscribers bigint,
  total_subscribers bigint,
  open_reports bigint,
  published_videos bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  return query
    select
      (select count(*)
       from public.subscriptions s
       join public.profiles p on p.id = s.user_id
       where s.plan = 'free'
         and s.status = 'active'
         and p.role = 'member'
         and length(trim(coalesce(p.username, ''))) >= 2
         and not coalesce(p.is_test_account, false)),
      (select count(*)
       from public.profiles p
       where p.role = 'member'
         and length(trim(coalesce(p.username, ''))) >= 2
         and not coalesce(p.is_test_account, false)),
      (select count(*) from public.smart_mind_reports where status = 'open'),
      (select count(*) from public.video_submissions where status = 'approved');
end;
$$;

revoke all on function public.get_smart_mind_subscriber_count() from public, anon;
grant execute on function public.get_smart_mind_subscriber_count() to authenticated;
revoke all on function public.get_smart_mind_admin_subscribers() from public, anon;
grant execute on function public.get_smart_mind_admin_subscribers() to authenticated;
revoke all on function public.get_smart_mind_manager_candidates() from public, anon;
grant execute on function public.get_smart_mind_manager_candidates() to authenticated;
revoke all on function public.get_smart_mind_dashboard_summary() from public, anon;
grant execute on function public.get_smart_mind_dashboard_summary() to authenticated;

-- Refresh PostgREST's schema cache so the updated RPC return shape is visible.
notify pgrst, 'reload schema';
