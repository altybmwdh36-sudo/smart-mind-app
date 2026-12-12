-- SMART MIND: persist generated thumbnails for member-uploaded videos.
-- The thumbnail is stored beside the video in the existing public bucket.
alter table public.video_submissions
  add column if not exists thumbnail_url text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'smart-mind-videos',
  'smart-mind-videos',
  true,
  524288000,
  array[
    'video/mp4',
    'video/quicktime',
    'video/webm',
    'video/x-m4v',
    'video/x-matroska',
    'image/jpeg'
  ]::text[]
)
on conflict (id) do update
set public = true,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Existing upload policy already restricts every object to the member's own UUID folder
-- and requires public.can_publish_smart_mind_video(); thumbnail paths use that same folder.
