-- SMART MIND: isolated owner/manager dashboard security layer.
-- Apply only after review on a staging project. Do not run against production yet.
-- Owner identity is an exact Auth UUID registered by the project owner, never a username.
-- No existing subscription rows, video files, or service keys are changed.

create table if not exists public.smart_mind_owners (
  user_id uuid primary key references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);
create table if not exists public.smart_mind_managers (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  granted_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);
create table if not exists public.smart_mind_activity (
  user_id uuid primary key references auth.users(id) on delete cascade,
  last_seen_at timestamptz not null default now(),
  app_open_count bigint not null default 0,
  updated_at timestamptz not null default now()
);
create table if not exists public.smart_mind_reports (
  id bigint generated always as identity primary key,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  video_id bigint references public.video_submissions(id) on delete set null,
  reason text not null check (char_length(trim(reason)) between 3 and 500),
  status text not null default 'open' check (status in ('open','reviewed','dismissed')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);

alter table public.smart_mind_owners enable row level security;
alter table public.smart_mind_managers enable row level security;
alter table public.smart_mind_activity enable row level security;
alter table public.smart_mind_reports enable row level security;

create or replace function public.is_smart_mind_owner()
returns boolean language sql stable security definer
set search_path = '' as $$
  select exists (
    select 1 from public.smart_mind_owners o where o.user_id = auth.uid()
  );
$$;

create or replace function public.is_smart_mind_admin_or_owner()
returns boolean language sql stable security definer
set search_path = '' as $$
  select public.is_smart_mind_owner() or exists (
    select 1 from public.smart_mind_managers m where m.user_id = auth.uid()
  );
$$;

create or replace function public.guard_smart_mind_privileged_profile_role()
returns trigger language plpgsql security definer
set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.role in ('admin','owner','super_admin')
       and not public.is_smart_mind_owner() then
      raise exception 'Only the registered SMART MIND owner can create privileged profile roles'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if new.role is distinct from old.role
     and new.role in ('admin','owner','super_admin')
     and not public.is_smart_mind_owner() then
    raise exception 'Only the registered SMART MIND owner can grant privileged profile roles'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists smart_mind_guard_privileged_profile_role on public.profiles;
create trigger smart_mind_guard_privileged_profile_role
before insert or update of role on public.profiles
for each row execute function public.guard_smart_mind_privileged_profile_role();

create or replace function public.get_smart_mind_dashboard_summary()
returns table(active_subscribers bigint,total_subscribers bigint,open_reports bigint,published_videos bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  -- Multiple historical profiles with the same subscriber name are shown as
  -- one subscriber, avoiding inflated counts after app reinstalls/updates.
  return query
    select
      (select count(distinct lower(trim(p.username))) from public.profiles p
        where p.role='member' and length(trim(coalesce(p.username,''))) >= 2
          and exists (
            select 1 from public.profiles duplicate_profile
            join public.subscriptions s on s.user_id=duplicate_profile.id
            where duplicate_profile.role='member'
              and lower(trim(duplicate_profile.username))=lower(trim(p.username))
              and s.plan='free' and s.status='active'
          )),
      (select count(distinct lower(trim(p.username))) from public.profiles p
        where p.role='member' and length(trim(coalesce(p.username,''))) >= 2),
      (select count(*) from public.smart_mind_reports r where r.status='open'),
      (select count(*) from public.video_submissions v where v.status='approved');
end;
$$;

create or replace function public.get_smart_mind_dashboard_subscribers()
returns table(user_id uuid,username text,subscription_status text,joined_at timestamptz,
              last_seen_at timestamptz,app_open_count bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  return query
    with unique_members as (
      select distinct on (lower(trim(p.username)))
        p.id,p.username,p.created_at
      from public.profiles p
      where p.role='member' and length(trim(coalesce(p.username,''))) >= 2
      order by lower(trim(p.username)),p.created_at desc
    )
    select p.id,p.username,
      coalesce(s.status,'inactive'),p.created_at,a.last_seen_at,
      coalesce(a.app_open_count,0)
    from unique_members p
    left join lateral (
      select case when bool_or(sub.status='active' and sub.plan='free') then 'active'
                  when count(sub.user_id) > 0 then 'inactive' else null end as status
      from public.profiles duplicate_profile
      left join public.subscriptions sub on sub.user_id=duplicate_profile.id
      where duplicate_profile.role='member'
        and lower(trim(duplicate_profile.username))=lower(trim(p.username))
    ) s on true
    left join public.smart_mind_activity a on a.user_id=p.id
    order by a.last_seen_at desc nulls last,p.created_at desc;
end;
$$;

create or replace function public.get_smart_mind_dashboard_videos()
returns table(id bigint,title text,status text,created_at timestamptz,video_url text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  return query select v.id,v.title,v.status,v.created_at,v.video_url
    from public.video_submissions v order by v.created_at desc limit 100;
end;
$$;

create or replace function public.get_smart_mind_dashboard_reports()
returns table(report_id bigint,reporter_username text,video_id bigint,video_title text,
              reason text,report_status text,reported_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  return query
    select r.id,coalesce(p.username,'عضو'),r.video_id,v.title,r.reason,r.status,r.created_at
    from public.smart_mind_reports r
    left join public.profiles p on p.id=r.reporter_id
    left join public.video_submissions v on v.id=r.video_id
    order by (r.status='open') desc,r.created_at desc;
end;
$$;

create or replace function public.touch_smart_mind_activity()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode='42501'; end if;
  insert into public.smart_mind_activity(user_id,last_seen_at,app_open_count,updated_at)
  values(auth.uid(),now(),1,now())
  on conflict(user_id) do update set
    last_seen_at=now(),
    app_open_count=public.smart_mind_activity.app_open_count+1,
    updated_at=now();
end;
$$;

create or replace function public.submit_smart_mind_video_report(p_video_id bigint,p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode='42501'; end if;
  if char_length(trim(coalesce(p_reason,''))) not between 3 and 500 then
    raise exception 'invalid report reason';
  end if;
  if not exists(select 1 from public.video_submissions where id=p_video_id and status='approved') then
    raise exception 'video not found';
  end if;
  insert into public.smart_mind_reports(reporter_id,video_id,reason)
  values(auth.uid(),p_video_id,trim(p_reason));
end;
$$;

create or replace function public.set_smart_mind_subscription_status(p_user_id uuid,p_status text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode='42501';
  end if;
  if p_status not in ('active','cancelled') then raise exception 'invalid status'; end if;
  if not exists(select 1 from public.profiles where id=p_user_id and role='member') then
    raise exception 'member not found';
  end if;
  update public.subscriptions set plan='free',status=p_status where user_id=p_user_id;
  if not found then
    insert into public.subscriptions(user_id,plan,status) values(p_user_id,'free',p_status);
  end if;
end;
$$;

create or replace function public.set_smart_mind_report_status(p_report_id bigint,p_status text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode='42501';
  end if;
  if p_status not in ('reviewed','dismissed') then raise exception 'invalid status'; end if;
  update public.smart_mind_reports set status=p_status,resolved_at=now() where id=p_report_id;
end;
$$;

create or replace function public.delete_smart_mind_video(p_video_id bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode='42501';
  end if;
  delete from public.video_submissions where id=p_video_id;
end;
$$;

create or replace function public.get_smart_mind_managers()
returns table(user_id uuid,username text,created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_owner() then
    raise exception 'owner only' using errcode = '42501';
  end if;
  return query select m.user_id,coalesce(p.username,''),m.created_at
    from public.smart_mind_managers m join public.profiles p on p.id=m.user_id
    order by m.created_at;
end;
$$;

create or replace function public.set_smart_mind_manager(p_user_id uuid,p_make_manager boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_smart_mind_owner() then
    raise exception 'owner only' using errcode = '42501';
  end if;
  if p_user_id = auth.uid() then raise exception 'owner cannot be assigned as manager'; end if;
  if not exists(select 1 from public.profiles where id=p_user_id and role='member') then
    raise exception 'member not found';
  end if;
  if p_make_manager then
    insert into public.smart_mind_managers(user_id,granted_by)
    values(p_user_id,auth.uid()) on conflict(user_id) do nothing;
  else
    delete from public.smart_mind_managers where user_id=p_user_id;
  end if;
end;
$$;

drop policy if exists "SMART MIND staff read videos" on public.video_submissions;
create policy "SMART MIND staff read videos" on public.video_submissions
for select to authenticated using (public.is_smart_mind_admin_or_owner());

drop policy if exists "SMART MIND staff delete videos" on public.video_submissions;
create policy "SMART MIND staff delete videos" on public.video_submissions
for delete to authenticated using (public.is_smart_mind_admin_or_owner());

drop policy if exists "SMART MIND staff delete stored videos" on storage.objects;
create policy "SMART MIND staff delete stored videos" on storage.objects
for delete to authenticated using (
  bucket_id='smart-mind-videos' and public.is_smart_mind_admin_or_owner()
);

drop policy if exists "SMART MIND staff read reports" on public.smart_mind_reports;
create policy "SMART MIND staff read reports" on public.smart_mind_reports
for select to authenticated using (public.is_smart_mind_admin_or_owner());

revoke all on function public.is_smart_mind_owner() from public,anon;
revoke all on function public.is_smart_mind_admin_or_owner() from public,anon;
revoke all on function public.guard_smart_mind_privileged_profile_role() from public,anon;
revoke all on function public.get_smart_mind_dashboard_summary() from public,anon;
revoke all on function public.get_smart_mind_dashboard_subscribers() from public,anon;
revoke all on function public.get_smart_mind_dashboard_videos() from public,anon;
revoke all on function public.get_smart_mind_dashboard_reports() from public,anon;
revoke all on function public.touch_smart_mind_activity() from public,anon;
revoke all on function public.submit_smart_mind_video_report(bigint,text) from public,anon;
revoke all on function public.set_smart_mind_subscription_status(uuid,text) from public,anon;
revoke all on function public.set_smart_mind_report_status(bigint,text) from public,anon;
revoke all on function public.delete_smart_mind_video(bigint) from public,anon;
revoke all on function public.get_smart_mind_managers() from public,anon;
revoke all on function public.set_smart_mind_manager(uuid,boolean) from public,anon;

grant execute on function public.is_smart_mind_owner() to authenticated;
grant execute on function public.is_smart_mind_admin_or_owner() to authenticated;
grant execute on function public.get_smart_mind_dashboard_summary() to authenticated;
grant execute on function public.get_smart_mind_dashboard_subscribers() to authenticated;
grant execute on function public.get_smart_mind_dashboard_videos() to authenticated;
grant execute on function public.get_smart_mind_dashboard_reports() to authenticated;
grant execute on function public.touch_smart_mind_activity() to authenticated;
grant execute on function public.submit_smart_mind_video_report(bigint,text) to authenticated;
grant execute on function public.set_smart_mind_subscription_status(uuid,text) to authenticated;
grant execute on function public.set_smart_mind_report_status(bigint,text) to authenticated;
grant execute on function public.delete_smart_mind_video(bigint) to authenticated;
grant execute on function public.get_smart_mind_managers() to authenticated;
grant execute on function public.set_smart_mind_manager(uuid,boolean) to authenticated;

comment on table public.smart_mind_owners is
  'Protected owner registry. Add the exact Auth UUID only through Supabase SQL Editor after verifying the owner device identity.';
