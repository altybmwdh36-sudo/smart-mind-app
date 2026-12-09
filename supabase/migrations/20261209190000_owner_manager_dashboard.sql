-- SMART MIND admin/owner dashboard: activity, reports, subscriber controls, moderation.
-- Run in the SMART MIND Supabase SQL Editor after the existing account migrations.

create table if not exists public.smart_mind_owners (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.smart_mind_owners enable row level security;

create table if not exists public.smart_mind_activity (
  user_id uuid primary key references auth.users(id) on delete cascade,
  last_seen_at timestamptz not null default now(),
  app_open_count bigint not null default 0,
  updated_at timestamptz not null default now()
);
alter table public.smart_mind_activity enable row level security;

create table if not exists public.smart_mind_reports (
  id bigint generated always as identity primary key,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  video_id bigint references public.video_submissions(id) on delete set null,
  reason text not null check (char_length(trim(reason)) between 3 and 500),
  status text not null default 'open' check (status in ('open','reviewed','dismissed')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
alter table public.smart_mind_reports enable row level security;

create or replace function public.is_smart_mind_owner()
returns boolean language sql stable security definer
set search_path = public, pg_temp as $$
  select exists(select 1 from public.smart_mind_owners where user_id = auth.uid());
$$;

create or replace function public.is_smart_mind_admin_or_owner()
returns boolean language sql stable security definer
set search_path = public, pg_temp as $$
  select public.is_smart_mind_owner() or exists(
    select 1 from public.profiles where id = auth.uid() and role = 'admin'
  );
$$;

create or replace function public.touch_smart_mind_activity()
returns void language plpgsql security definer
set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  insert into public.smart_mind_activity(user_id,last_seen_at,app_open_count,updated_at)
  values(auth.uid(),now(),1,now())
  on conflict(user_id) do update set
    last_seen_at=now(),
    app_open_count=public.smart_mind_activity.app_open_count+1,
    updated_at=now();
end;
$$;

create or replace function public.get_smart_mind_dashboard_subscribers()
returns table(user_id uuid, username text, subscription_status text, joined_at timestamptz,
              last_seen_at timestamptz, app_open_count bigint)
language plpgsql stable security definer
set search_path = public, pg_temp as $$
begin
  if not public.is_smart_mind_admin_or_owner() then raise exception 'not authorized' using errcode='42501'; end if;
  return query
    select p.id, coalesce(p.username,''), coalesce(s.status,'cancelled'), p.created_at,
           a.last_seen_at, coalesce(a.app_open_count,0)
    from public.profiles p
    left join public.subscriptions s on s.user_id=p.id and s.plan='free'
    left join public.smart_mind_activity a on a.user_id=p.id
    where p.role='member' and length(trim(coalesce(p.username,'')))>=2
    order by a.last_seen_at desc nulls last, p.created_at desc;
end;
$$;

create or replace function public.get_smart_mind_dashboard_reports()
returns table(report_id bigint, reporter_username text, video_id bigint, video_title text,
              reason text, report_status text, reported_at timestamptz)
language plpgsql stable security definer
set search_path = public, pg_temp as $$
begin
  if not public.is_smart_mind_admin_or_owner() then raise exception 'not authorized' using errcode='42501'; end if;
  return query
    select r.id, coalesce(p.username,'عضو'), r.video_id, v.title, r.reason, r.status, r.created_at
    from public.smart_mind_reports r
    left join public.profiles p on p.id=r.reporter_id
    left join public.video_submissions v on v.id=r.video_id
    order by (r.status='open') desc, r.created_at desc;
end;
$$;

create or replace function public.set_smart_mind_report_status(p_report_id bigint,p_status text)
returns void language plpgsql security definer
set search_path = public, pg_temp as $$
begin
  if not public.is_smart_mind_admin_or_owner() then raise exception 'not authorized' using errcode='42501'; end if;
  if p_status not in ('reviewed','dismissed') then raise exception 'invalid status'; end if;
  update public.smart_mind_reports set status=p_status,resolved_at=now() where id=p_report_id;
end;
$$;

create or replace function public.delete_smart_mind_video(p_video_id bigint)
returns void language plpgsql security definer
set search_path = public, pg_temp as $$
begin
  if not public.is_smart_mind_admin_or_owner() then raise exception 'not authorized' using errcode='42501'; end if;
  delete from public.video_submissions where id=p_video_id;
end;
$$;

create or replace function public.get_smart_mind_dashboard_summary()
returns table(active_subscribers bigint,total_subscribers bigint,open_reports bigint,published_videos bigint)
language plpgsql stable security definer
set search_path = public, pg_temp as $$
begin
  if not public.is_smart_mind_admin_or_owner() then raise exception 'not authorized' using errcode='42501'; end if;
  return query
    select
      (select count(*) from public.subscriptions s join public.profiles p on p.id=s.user_id
       where s.plan='free' and s.status='active' and p.role='member'
       and length(trim(coalesce(p.username,'')))>=2),
      (select count(*) from public.profiles where role='member' and length(trim(coalesce(username,'')))>=2),
      (select count(*) from public.smart_mind_reports where status='open'),
      (select count(*) from public.video_submissions where status='approved');
end;
$$;

grant execute on function public.is_smart_mind_owner() to authenticated;
grant execute on function public.is_smart_mind_admin_or_owner() to authenticated;
grant execute on function public.touch_smart_mind_activity() to authenticated;
grant execute on function public.get_smart_mind_dashboard_subscribers() to authenticated;
grant execute on function public.get_smart_mind_dashboard_reports() to authenticated;
grant execute on function public.set_smart_mind_report_status(bigint,text) to authenticated;
grant execute on function public.delete_smart_mind_video(bigint) to authenticated;
grant execute on function public.get_smart_mind_dashboard_summary() to authenticated;

-- IMPORTANT: register the real owner's AUTH UUID here after checking profiles.
-- Never use a username as proof of ownership:
-- insert into public.smart_mind_owners(user_id) values ('OWNER_AUTH_USER_UUID');
