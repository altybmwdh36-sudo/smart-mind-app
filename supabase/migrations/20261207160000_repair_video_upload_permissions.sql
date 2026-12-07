-- SMART MIND: repair direct video upload storage setup.
-- Safe to apply more than once. Apply only to the SMART MIND Supabase project.
-- Upload remains limited to authenticated accounts with an active free subscription.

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
      and char_length(trim(coalesce(p.username, ''))) >= 2
      and s.plan = 'free'
      and s.status = 'active'
  );
$$;

revoke all on function public.is_smart_mind_member_active() from public, anon;
grant execute on function public.is_smart_mind_member_active() to authenticated;

insert into storage.buckets (id, name, public)
values ('smart-mind-videos', 'smart-mind-videos', true)
on conflict (id) do update
set public = true;

drop policy if exists "Public can view SMART MIND videos" on storage.objects;
create policy "Public can view SMART MIND videos"
on storage.objects for select
to anon, authenticated
using (bucket_id = 'smart-mind-videos');

drop policy if exists "Active members upload own SMART MIND videos" on storage.objects;
create policy "Active members upload own SMART MIND videos"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.is_smart_mind_member_active()
);

-- Keep direct publishing aligned with the same active-subscription rule.
alter table public.video_submissions enable row level security;
drop policy if exists "members publish videos directly" on public.video_submissions;
create policy "members publish videos directly"
on public.video_submissions for insert
to authenticated
with check (
  auth.uid() = user_id
  and status = 'approved'
  and public.is_smart_mind_member_active()
  and (
    channel_id is null
    or exists (
      select 1 from public.channels c
      where c.id = channel_id and c.owner_id = auth.uid()
    )
  )
);

grant insert on public.video_submissions to authenticated;
