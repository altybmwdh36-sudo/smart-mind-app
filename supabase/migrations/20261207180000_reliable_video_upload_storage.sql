-- SMART MIND: reliable video upload storage repair.
-- Apply this migration in the SMART MIND Supabase project only.
-- Keeps uploads private to each active member's own folder while allowing public playback.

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

-- Ensure the expected public playback bucket exists and accepts video files
-- up to 500 MiB (subject to the project's Storage plan limits).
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
    'video/x-matroska'
  ]::text[]
)
on conflict (id) do update
set public = true,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

alter table storage.objects enable row level security;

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

drop policy if exists "Owners update own SMART MIND videos" on storage.objects;
create policy "Owners update own SMART MIND videos"
on storage.objects for update
to authenticated
using (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
)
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

-- Published records remain public; active members can publish only as themselves.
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
