-- Restore the active-member predicate required by channel and comment RLS policies.
create or replace function public.is_smart_mind_member_active()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    join public.subscriptions s on s.user_id = p.id
    where p.id = auth.uid()
      and p.role = 'member'
      and char_length(trim(coalesce(p.username, ''))) >= 2
      and s.plan = 'free'
      and s.status = 'active'
  );
$$;

revoke all on function public.is_smart_mind_member_active() from public, anon;
grant execute on function public.is_smart_mind_member_active() to authenticated;
