-- SMART MIND: independent reports center and audited member bans.
-- Apply only on a disposable/staging Supabase project after reviewing the schema.
-- This migration is intentionally isolated from production and does not alter build 474.

alter table public.smart_mind_reports
  add column if not exists reported_user_id uuid references public.profiles(id) on delete set null,
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null;

alter table public.smart_mind_reports
  drop constraint if exists smart_mind_reports_status_check;
alter table public.smart_mind_reports
  add constraint smart_mind_reports_status_check
  check (status in ('open','in_review','reviewed','dismissed'));

create table if not exists public.smart_mind_bans (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete restrict,
  reason text not null check (char_length(trim(reason)) between 3 and 500),
  banned_by uuid not null references auth.users(id),
  banned_at timestamptz not null default now(),
  revoked_at timestamptz,
  revoked_by uuid references auth.users(id)
);
create unique index if not exists smart_mind_one_active_ban_per_user
  on public.smart_mind_bans(user_id) where revoked_at is null;

alter table public.smart_mind_bans enable row level security;

create or replace function public.is_smart_mind_user_banned()
returns boolean
language sql stable security definer
set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1 from public.smart_mind_bans b
    where b.user_id = auth.uid() and b.revoked_at is null
  );
$$;

create or replace function public.set_smart_mind_user_ban(
  p_user_id uuid, p_reason text, p_banned boolean
)
returns void
language plpgsql security definer
set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  if p_user_id is null or p_user_id = auth.uid() then
    raise exception 'invalid target';
  end if;
  if not exists (
    select 1 from public.profiles p
    where p.id = p_user_id and p.role = 'member'
  ) then
    raise exception 'member not found';
  end if;
  if exists (
    select 1 from public.smart_mind_owners o where o.user_id = p_user_id
  ) then
    raise exception 'owner cannot be banned' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.smart_mind_managers m where m.user_id = p_user_id
  ) and not public.is_smart_mind_owner() then
    raise exception 'only owner can manage a manager ban' using errcode = '42501';
  end if;

  if p_banned then
    if char_length(trim(coalesce(p_reason,''))) not between 3 and 500 then
      raise exception 'ban reason must be between 3 and 500 characters';
    end if;
    insert into public.smart_mind_bans(user_id,reason,banned_by)
    values(p_user_id,trim(p_reason),auth.uid())
    on conflict (user_id) where revoked_at is null do nothing;
  else
    update public.smart_mind_bans
      set revoked_at = now(), revoked_by = auth.uid()
    where user_id = p_user_id and revoked_at is null;
  end if;
end;
$$;

drop function if exists public.get_smart_mind_dashboard_reports();

create or replace function public.get_smart_mind_dashboard_reports()
returns table(
  report_id bigint,
  reporter_username text,
  video_id bigint,
  video_title text,
  reported_user_id uuid,
  reported_username text,
  reason text,
  report_status text,
  reported_at timestamptz,
  video_url text
)
language plpgsql stable security definer
set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  return query
    select r.id,
      coalesce(reporter.username,'عضو'),
      r.video_id,
      v.title,
      coalesce(r.reported_user_id,v.user_id),
      coalesce(owner_profile.username,'عضو غير معروف'),
      r.reason,
      r.status,
      r.created_at,
      v.video_url
    from public.smart_mind_reports r
    left join public.profiles reporter on reporter.id = r.reporter_id
    left join public.video_submissions v on v.id = r.video_id
    left join public.profiles owner_profile
      on owner_profile.id = coalesce(r.reported_user_id,v.user_id)
    order by case r.status
      when 'open' then 0 when 'in_review' then 1 else 2 end,
      r.created_at desc;
end;
$$;

create or replace function public.submit_smart_mind_video_report(
  p_video_id bigint, p_reason text
)
returns void
language plpgsql security definer
set search_path = '' as $$
declare
  v_owner_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if public.is_smart_mind_user_banned() then
    raise exception 'account is suspended' using errcode = '42501';
  end if;
  if char_length(trim(coalesce(p_reason,''))) not between 3 and 500 then
    raise exception 'invalid report reason';
  end if;
  select v.user_id into v_owner_id
    from public.video_submissions v
    where v.id = p_video_id and v.status = 'approved';
  if v_owner_id is null then
    raise exception 'video not found';
  end if;
  insert into public.smart_mind_reports(
    reporter_id,video_id,reported_user_id,reason
  ) values (
    auth.uid(),p_video_id,v_owner_id,trim(p_reason)
  );
end;
$$;

create or replace function public.set_smart_mind_report_status(
  p_report_id bigint, p_status text
)
returns void
language plpgsql security definer
set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  if p_status not in ('in_review','reviewed','dismissed') then
    raise exception 'invalid status';
  end if;
  update public.smart_mind_reports
    set status = p_status,
        resolved_at = case when p_status in ('reviewed','dismissed') then now() else null end,
        reviewed_by = auth.uid()
    where id = p_report_id;
  if not found then raise exception 'report not found'; end if;
end;
$$;

create or replace function public.guard_smart_mind_banned_video_submission()
returns trigger
language plpgsql security definer
set search_path = '' as $$
begin
  if new.user_id is not null and exists (
    select 1 from public.smart_mind_bans b
    where b.user_id = new.user_id and b.revoked_at is null
  ) then
    raise exception 'SMART MIND account is suspended' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists smart_mind_reject_banned_video_submission
  on public.video_submissions;
create trigger smart_mind_reject_banned_video_submission
before insert on public.video_submissions
for each row execute function public.guard_smart_mind_banned_video_submission();

revoke all on function public.is_smart_mind_user_banned() from public,anon;
revoke all on function public.set_smart_mind_user_ban(uuid,text,boolean) from public,anon;
revoke all on function public.get_smart_mind_dashboard_reports() from public,anon;
revoke all on function public.submit_smart_mind_video_report(bigint,text) from public,anon;
revoke all on function public.set_smart_mind_report_status(bigint,text) from public,anon;
revoke all on function public.guard_smart_mind_banned_video_submission() from public,anon;

grant execute on function public.is_smart_mind_user_banned() to authenticated;
grant execute on function public.set_smart_mind_user_ban(uuid,text,boolean) to authenticated;
grant execute on function public.get_smart_mind_dashboard_reports() to authenticated;
grant execute on function public.submit_smart_mind_video_report(bigint,text) to authenticated;
grant execute on function public.set_smart_mind_report_status(bigint,text) to authenticated;
