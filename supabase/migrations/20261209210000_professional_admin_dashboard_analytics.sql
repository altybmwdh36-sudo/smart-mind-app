-- SMART MIND: secure dashboard analytics and member activity tracking.
-- Apply after 20261206150000_owner_first_security_hardening.sql.
-- This migration does not assign owner/admin roles or change existing memberships.

alter table public.profiles
  add column if not exists last_active_at timestamptz;

create index if not exists profiles_member_activity_idx
  on public.profiles (last_active_at desc)
  where role = 'member';

-- A signed-in installation can update only its own activity timestamp.
create or replace function public.touch_smart_mind_activity()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.profiles
  set last_active_at = now()
  where id = auth.uid();
$$;

revoke all on function public.touch_smart_mind_activity() from public, anon;
grant execute on function public.touch_smart_mind_activity() to authenticated;

-- One server-side snapshot for the dashboard. No member details are returned
-- by this aggregate RPC, and only a trusted owner/admin may call it.
create or replace function public.get_smart_mind_admin_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  total_members bigint;
  active_members bigint;
  active_day bigint;
  active_week bigint;
  total_videos bigint;
  published_videos bigint;
  pending_videos bigint;
  rejected_videos bigint;
begin
  if not public.is_smart_mind_admin() then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  select count(*) into total_members
  from public.profiles p
  where p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2;

  select count(*) into active_members
  from public.profiles p
  join public.subscriptions s on s.user_id = p.id
  where p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2
    and s.plan = 'free' and s.status = 'active';

  select count(*) into active_day
  from public.profiles p
  join public.subscriptions s on s.user_id = p.id
  where p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2
    and s.plan = 'free' and s.status = 'active'
    and p.last_active_at >= now() - interval '24 hours';

  select count(*) into active_week
  from public.profiles p
  join public.subscriptions s on s.user_id = p.id
  where p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2
    and s.plan = 'free' and s.status = 'active'
    and p.last_active_at >= now() - interval '7 days';

  select count(*) into total_videos from public.video_submissions;
  select count(*) into published_videos from public.video_submissions where status = 'approved';
  select count(*) into pending_videos from public.video_submissions where status = 'pending';
  select count(*) into rejected_videos from public.video_submissions where status = 'rejected';

  return jsonb_build_object(
    'total_subscribers', total_members,
    'active_subscribers', active_members,
    'inactive_subscribers', greatest(total_members - active_members, 0),
    'active_24h', active_day,
    'active_7d', active_week,
    'total_videos', total_videos,
    'published_videos', published_videos,
    'pending_videos', pending_videos,
    'rejected_videos', rejected_videos,
    'generated_at', now()
  );
end;
$$;

revoke all on function public.get_smart_mind_admin_overview() from public, anon;
grant execute on function public.get_smart_mind_admin_overview() to authenticated;

-- Reassert the subscriber directory with a fixed search_path. The function
-- returns member details only after its own server-side role check.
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
  order by p.created_at desc;
$$;
revoke all on function public.get_smart_mind_admin_subscribers() from public, anon;
grant execute on function public.get_smart_mind_admin_subscribers() to authenticated;
