-- SMART MIND: cloud video storage bucket and owner-scoped upload permissions.
-- Apply this migration in the SMART MIND Supabase project only.

insert into storage.buckets (id, name, public)
values ('smart-mind-videos', 'smart-mind-videos', true)
on conflict (id) do update set public = true;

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

drop policy if exists "Owners delete own SMART MIND videos" on storage.objects;
create policy "Owners delete own SMART MIND videos"
on storage.objects for delete
to authenticated
using (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
);
