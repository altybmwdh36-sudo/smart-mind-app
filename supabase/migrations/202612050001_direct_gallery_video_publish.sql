-- SMART MIND: allow direct member video publishing from the phone gallery.
alter table public.video_submissions
  add column if not exists storage_path text;

alter table public.video_submissions
  alter column video_url drop not null;

alter table public.video_submissions
  drop constraint if exists video_submissions_video_url_check;

drop policy if exists "members create submissions" on public.video_submissions;
create policy "members publish videos directly"
  on public.video_submissions
  for insert
  to authenticated
  with check (
    auth.uid() = user_id
    and status = 'approved'
    and char_length(title) between 3 and 140
    and storage_path is not null
  );

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'member-videos',
  'member-videos',
  true,
  262144000,
  array['video/mp4','video/quicktime','video/webm','video/3gpp','video/x-m4v']
)
on conflict (id) do update
set public = true,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "members upload own member videos" on storage.objects;
create policy "members upload own member videos"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'member-videos'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "public read member videos" on storage.objects;
create policy "public read member videos"
  on storage.objects
  for select
  to public
  using (bucket_id = 'member-videos');
