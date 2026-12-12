-- SMART MIND: fail-closed publication moderation.
-- New member submissions are never public immediately. A trusted owner/admin
-- must review them and explicitly change status to 'approved'.
-- This migration does not claim to perform image/audio/video classification.

create or replace function public.force_smart_mind_video_review()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  new.status := 'pending';
  return new;
end;
$$;

drop trigger if exists smart_mind_force_video_review
  on public.video_submissions;
create trigger smart_mind_force_video_review
before insert on public.video_submissions
for each row execute function public.force_smart_mind_video_review();

-- Remove legacy direct-publish insert rules and require pending status.
drop policy if exists "members publish videos directly"
  on public.video_submissions;
drop policy if exists "members create submissions"
  on public.video_submissions;
drop policy if exists "members submit videos for review"
  on public.video_submissions;
create policy "members submit videos for review"
on public.video_submissions
for insert to authenticated
with check (
  auth.uid() = user_id
  and status = 'pending'
  and (public.is_smart_mind_member_active() or public.is_smart_mind_admin_or_owner())
  and (
    channel_id is null
    or exists (
      select 1 from public.channels c
      where c.id = channel_id and c.owner_id = auth.uid()
    )
  )
);

-- Only approved content is public. Existing staff SELECT access exposes the queue.
-- Add an owner/manager-aware review policy while preserving the legacy admin policy.
drop policy if exists "public read published subscriber videos"
  on public.video_submissions;
drop policy if exists "public read approved video submissions"
  on public.video_submissions;
drop policy if exists "SMART MIND staff review videos" on public.video_submissions;
create policy "SMART MIND staff review videos"
on public.video_submissions
for update to authenticated
using (public.is_smart_mind_admin_or_owner())
with check (public.is_smart_mind_admin_or_owner());

create policy "public read approved video submissions"
on public.video_submissions
for select to anon, authenticated
using (status = 'approved');

revoke all on function public.force_smart_mind_video_review()
  from public, anon, authenticated;

-- Reject already-approved submissions whose visible metadata clearly identifies
-- prohibited sexual/adult material. Ambiguous or unclassified media still needs
-- a human review; metadata matching cannot inspect video frames or audio.
update public.video_submissions
set status = 'rejected'
where status = 'approved'
  and (
    coalesce(title, '') ilike any (array[
      '%porn%', '%xxx%', '%erotic%', '%nude%', '%sexual%', '%adult%',
      '%جنس%', '%اباح%', '%سكس%', '%زنا%', '%دعارة%', '%تعري%', '%عري%'
    ])
    or coalesce(description, '') ilike any (array[
      '%porn%', '%xxx%', '%erotic%', '%nude%', '%sexual%', '%adult%',
      '%جنس%', '%اباح%', '%سكس%', '%زنا%', '%دعارة%', '%تعري%', '%عري%'
    ])
  );
