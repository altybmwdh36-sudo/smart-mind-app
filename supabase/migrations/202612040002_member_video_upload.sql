-- SMART MIND: private storage for member-uploaded videos.
-- Videos stay private until an admin approves their submission.
alter table public.video_submissions
  add column if not exists storage_path text;

alter table public.video_submissions
  alter column video_url drop not null;

create unique index if not exists video_submissions_storage_path_unique_idx
  on public.video_submissions(storage_path)
  where storage_path is not null;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'member-videos',
  'member-videos',
  false,
  262144000,
  array['video/mp4', 'video/quicktime', 'video/webm', 'video/3gpp', 'video/x-m4v']
)
on conflict (id) do update
set public = false,
    file_size_limit = 262144000,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "members upload own smart mind videos" on storage.objects;
create policy "members upload own smart mind videos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'member-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "read approved or owned smart mind videos" on storage.objects;
create policy "read approved or owned smart mind videos"
on storage.objects for select to anon, authenticated
using (
  bucket_id = 'member-videos'
  and (
    exists (
      select 1
      from public.video_submissions s
      where s.storage_path = name
        and s.status = 'approved'
    )
    or (
      auth.uid() is not null
      and (storage.foldername(name))[1] = auth.uid()::text
    )
    or exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and p.role = 'admin'
    )
  )
);

drop policy if exists "members delete own unsubmitted smart mind videos" on storage.objects;
create policy "members delete own unsubmitted smart mind videos"
on storage.objects for delete to authenticated
using (
  bucket_id = 'member-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and not exists (
    select 1 from public.video_submissions s where s.storage_path = name
  )
);
