-- Include reports under active review in the command-center open-work metric.
create or replace function public.get_smart_mind_dashboard_summary()
returns table(
  active_subscribers bigint,
  total_subscribers bigint,
  open_reports bigint,
  published_videos bigint
)
language plpgsql stable security definer
set search_path = '' as $$
begin
  if not public.is_smart_mind_admin_or_owner() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  return query
    select
      (select count(distinct p.id) from public.profiles p
        where p.role='member'
          and exists (
            select 1 from public.subscriptions s
            where s.user_id=p.id and s.plan='free' and s.status='active'
          )),
      (select count(distinct p.id) from public.profiles p
        where p.role='member'),
      (select count(*) from public.smart_mind_reports r
        where r.status in ('open','in_review')),
      (select count(*) from public.video_submissions v where v.status='approved');
end;
$$;
