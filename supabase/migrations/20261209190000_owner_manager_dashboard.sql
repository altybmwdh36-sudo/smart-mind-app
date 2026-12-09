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

-- Preserve the live four-role model (member/admin/owner/super_admin).
-- Owner identity is accepted only from a protected profile role or an exact UUID
-- explicitly inserted into smart_mind_owners; usernames are never used.
create or replace function public.is_smart_mind_owner()
returns boolean language sql stable security definer
set search_path = '' as $$
  select
    exists (
      select 1 from public.profiles
      where id = auth.uid() and role in ('owner', 'super_admin')
    )
    or exists (
      select 1 from public.smart_mind_owners
      where user_id = auth.uid()
    );
$$;

create or replace function public.is_smart_mind_admin_or_owner()
returns boolean language sql stable security definer
set search_path = '' as $$
  select public.is_smart_mind_owner() or exists(
    select 1 from public.profiles
    where id = auth.uid() and role in ('admin', 'owner', 'super_admin')
  );
$$;

create or replace function public.touch_smart_mind_activity()
returns void language plpgsql security definer
set search_path = '' as $$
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
set search_path = '' as $$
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
set search_path = '' as $$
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
set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then raise exception 'not authorized' using errcode='42501'; end if;
  if p_status not in ('reviewed','dismissed') then raise exception 'invalid status'; end if;
  update public.smart_mind_reports set status=p_status,resolved_at=now() where id=p_report_id;
end;
$$;

create or replace function public.delete_smart_mind_video(p_video_id bigint)
returns void language plpgsql security definer
set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then raise exception 'not authorized' using errcode='42501'; end if;
  delete from public.video_submissions where id=p_video_id;
end;
$$;

create or replace function public.get_smart_mind_dashboard_summary()
returns table(active_subscribers bigint,total_subscribers bigint,open_reports bigint,published_videos bigint)
language plpgsql stable security definer
set search_path = '' as $$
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

-- These RPCs are authenticated-only; remove PostgreSQL's default PUBLIC execute.
revoke all on function public.is_smart_mind_owner() from public, anon;
revoke all on function public.is_smart_mind_admin_or_owner() from public, anon;
revoke all on function public.touch_smart_mind_activity() from public, anon;
revoke all on function public.get_smart_mind_dashboard_subscribers() from public, anon;
revoke all on function public.get_smart_mind_dashboard_reports() from public, anon;
revoke all on function public.set_smart_mind_report_status(bigint,text) from public, anon;
revoke all on function public.delete_smart_mind_video(bigint) from public, anon;
revoke all on function public.get_smart_mind_dashboard_summary() from public, anon;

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

-- Reports can be submitted by signed-in members; only staff can read or resolve them.
create or replace function public.submit_smart_mind_video_report(p_video_id bigint,p_reason text)
returns void language plpgsql security definer
set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if length(trim(coalesce(p_reason,''))) < 3 or length(trim(p_reason)) > 500 then
    raise exception 'invalid report reason';
  end if;
  if not exists(select 1 from public.video_submissions where id=p_video_id and status='approved') then
    raise exception 'video not found';
  end if;
  insert into public.smart_mind_reports(reporter_id,video_id,reason)
  values(auth.uid(),p_video_id,trim(p_reason));
end;
$$;
revoke all on function public.submit_smart_mind_video_report(bigint,text) from public, anon;
grant execute on function public.submit_smart_mind_video_report(bigint,text) to authenticated;

drop policy if exists "staff read video submissions dashboard" on public.video_submissions;
create policy "staff read video submissions dashboard" on public.video_submissions
for select to authenticated using (public.is_smart_mind_admin_or_owner());
drop policy if exists "staff update video submissions dashboard" on public.video_submissions;
create policy "staff update video submissions dashboard" on public.video_submissions
for update to authenticated using (public.is_smart_mind_admin_or_owner())
with check (public.is_smart_mind_admin_or_owner());
drop policy if exists "staff delete video submissions dashboard" on public.video_submissions;
create policy "staff delete video submissions dashboard" on public.video_submissions
for delete to authenticated using (public.is_smart_mind_admin_or_owner());

-- Allow authorized staff to remove stored community videos as well as their rows.
drop policy if exists "staff delete SMART MIND video objects" on storage.objects;
create policy "staff delete SMART MIND video objects" on storage.objects
for delete to authenticated
using (
  bucket_id = 'smart-mind-videos'
  and public.is_smart_mind_admin_or_owner()
);

drop policy if exists "staff read reports dashboard" on public.smart_mind_reports;
create policy "staff read reports dashboard" on public.smart_mind_reports
for select to authenticated using (public.is_smart_mind_admin_or_owner());

-- The application and dashboard treat subscriptions as one current row per user.
-- Fail safely instead of choosing an arbitrary row if historical duplicates exist.
do $guard$
begin
  if exists (
    select 1 from public.subscriptions
    group by user_id
    having count(*) > 1
  ) then
    raise exception 'Duplicate subscriptions.user_id values exist; resolve duplicates before applying the SMART MIND dashboard migration.';
  end if;
end;
$guard$;
create unique index if not exists subscriptions_user_id_unique_idx
  on public.subscriptions(user_id);

create or replace function public.set_smart_mind_subscription_status(p_user_id uuid,p_status text)
returns void language plpgsql security definer
set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then raise exception 'not authorized' using errcode='42501'; end if;
  if p_status not in ('active','cancelled') then raise exception 'invalid subscription status'; end if;
  insert into public.subscriptions(user_id,plan,status)
  select p.id,'free',p_status from public.profiles p
  where p.id=p_user_id and p.role='member'
  on conflict(user_id) do update set plan=excluded.plan,status=excluded.status;
end;
$$;
revoke all on function public.set_smart_mind_subscription_status(uuid,text) from public, anon;
grant execute on function public.set_smart_mind_subscription_status(uuid,text) to authenticated;
