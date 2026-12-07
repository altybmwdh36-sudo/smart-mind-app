-- SMART MIND: allow the verified project owner/admin as well as active free members to publish.
-- Preserve the existing member-only subscription helper and owner role model.
-- Apply only to the SMART MIND Supabase project.

create or replace function public.can_publish_smart_mind_video()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_smart_mind_admin()
      or public.is_smart_mind_member_active();
$$;

revoke all on function public.can_publish_smart_mind_video() from public, anon;
grant execute on function public.can_publish_smart_mind_video() to authenticated;

-- Uploads remain restricted to each account's own UUID folder.
drop policy if exists "Active members upload own SMART MIND videos" on storage.objects;
drop policy if exists "Authorized accounts upload own SMART MIND videos" on storage.objects;
create policy "Authorized accounts upload own SMART MIND videos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.can_publish_smart_mind_video()
);

-- Preserve direct publication with approved status; owner/admin also permitted.
drop policy if exists "members publish videos directly" on public.video_submissions;
create policy "members publish videos directly"
on public.video_submissions for insert to authenticated
with check (
  auth.uid() = user_id
  and status = 'approved'
  and public.can_publish_smart_mind_video()
  and (
    channel_id is null
    or exists (
      select 1 from public.channels c
      where c.id = channel_id and c.owner_id = auth.uid()
    )
  )
);

grant insert on public.video_submissions to authenticated;
