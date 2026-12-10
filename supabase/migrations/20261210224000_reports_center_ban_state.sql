-- Add a ban-state indicator to the independent reports center.
drop function if exists public.get_smart_mind_dashboard_reports();

create function public.get_smart_mind_dashboard_reports()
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
  video_url text,
  target_is_banned boolean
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
      v.video_url,
      exists (
        select 1 from public.smart_mind_bans b
        where b.user_id = coalesce(r.reported_user_id,v.user_id)
          and b.revoked_at is null
      )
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

revoke all on function public.get_smart_mind_dashboard_reports() from public,anon;
grant execute on function public.get_smart_mind_dashboard_reports() to authenticated;
