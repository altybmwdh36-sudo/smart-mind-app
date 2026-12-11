-- SMART MIND: persistent channel profile and settings.
alter table public.channels
  add column if not exists country text,
  add column if not exists is_public boolean not null default true,
  add column if not exists comments_enabled boolean not null default true,
  add column if not exists notifications_enabled boolean not null default true;

-- A private channel remains visible to its owner but not to other visitors.
drop policy if exists "public read channels" on public.channels;
create policy "public read channels"
on public.channels for select to anon, authenticated
using (is_public = true or owner_id = auth.uid());

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'smart-mind-channel-images',
  'smart-mind-channel-images',
  true,
  8388608,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "SMART MIND channel images are publicly readable" on storage.objects;
create policy "SMART MIND channel images are publicly readable"
on storage.objects for select
using (bucket_id = 'smart-mind-channel-images');

drop policy if exists "Users upload their own SMART MIND channel images" on storage.objects;
create policy "Users upload their own SMART MIND channel images"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'smart-mind-channel-images'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "Users update their own SMART MIND channel images" on storage.objects;
create policy "Users update their own SMART MIND channel images"
on storage.objects for update to authenticated
using (
  bucket_id = 'smart-mind-channel-images'
  and (storage.foldername(name))[1] = auth.uid()::text
)
with check (
  bucket_id = 'smart-mind-channel-images'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "Users delete their own SMART MIND channel images" on storage.objects;
create policy "Users delete their own SMART MIND channel images"
on storage.objects for delete to authenticated
using (
  bucket_id = 'smart-mind-channel-images'
  and (storage.foldername(name))[1] = auth.uid()::text
);
