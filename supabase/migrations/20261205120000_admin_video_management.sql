-- SMART MIND: secure admin video management.
-- Existing member publishing remains immediate (status='approved').
-- Only records explicitly submitted as pending enter the admin review queue.

drop policy if exists "admins read all video submissions" on public.video_submissions;
create policy "admins read all video submissions"
on public.video_submissions
for select to authenticated
using (public.is_smart_mind_admin());

drop policy if exists "admins update video submissions" on public.video_submissions;
create policy "admins update video submissions"
on public.video_submissions
for update to authenticated
using (public.is_smart_mind_admin())
with check (public.is_smart_mind_admin());

drop policy if exists "admins delete video submissions" on public.video_submissions;
create policy "admins delete video submissions"
on public.video_submissions
for delete to authenticated
using (public.is_smart_mind_admin());

-- Keep members limited to inserting their own immediately-published videos.
-- No client-side member update/delete policy is created.
grant select on public.video_submissions to anon, authenticated;
grant update (status, reviewed_at) on public.video_submissions to authenticated;
grant delete on public.video_submissions to authenticated;

-- Reassert the immediate-publication insert rule even if an older policy exists.
drop policy if exists "members publish videos directly" on public.video_submissions;
create policy "members publish videos directly"
on public.video_submissions
for insert to authenticated
with check (
  auth.uid() = user_id
  and status = 'approved'
  and public.is_smart_mind_member_active()
);

drop policy if exists "public read published subscriber videos" on public.video_submissions;
create policy "public read published subscriber videos"
on public.video_submissions
for select to anon, authenticated
using (status = 'approved');

-- The admin role is assigned only by the project owner through SQL using the
-- exact auth user UUID. Never infer or grant this role from a username.
