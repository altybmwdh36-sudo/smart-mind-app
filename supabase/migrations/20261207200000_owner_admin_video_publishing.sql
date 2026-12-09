-- SMART MIND: final, repeatable authorization for direct video publishing.
-- Apply only to the SMART MIND Supabase project, after the account/video tables exist.
-- Owner/admin access is based only on the protected profiles.role field, never username.

-- Keep the supported role set explicit. This does not appoint or promote anyone.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check check (role in ('member', 'admin', 'owner', 'super_admin'));

-- Reassert the owner/admin check here so this migration does not depend on a
-- separately-created helper function being present.
create or replace function public.is_smart_mind_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role in ('admin', 'owner', 'super_admin')
  );
$$;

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
      and p.role = 'member'
      and char_length(trim(coalesce(p.username, ''))) >= 2
      and s.plan = 'free'
      and s.status = 'active'
  );
$$;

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

revoke all on function public.is_smart_mind_admin() from public, anon;
revoke all on function public.is_smart_mind_member_active() from public, anon;
revoke all on function public.can_publish_smart_mind_video() from public, anon;
grant execute on function public.is_smart_mind_admin() to authenticated;
grant execute on function public.is_smart_mind_member_active() to authenticated;
grant execute on function public.can_publish_smart_mind_video() to authenticated;

-- Clients may edit only their own username; they cannot grant themselves roles.
revoke update on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (username) on public.profiles to authenticated;

-- Keep the bucket public for playback, with a consistent 500 MiB object limit.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'smart-mind-videos',
  'smart-mind-videos',
  true,
  524288000,
  array['video/mp4','video/quicktime','video/webm','video/x-m4v','video/x-matroska']::text[]
)
on conflict (id) do update
set public = true,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- Each account can upload only into its own UUID folder.
drop policy if exists "Active members upload own SMART MIND videos" on storage.objects;
drop policy if exists "Authorized accounts upload own SMART MIND videos" on storage.objects;
create policy "Authorized accounts upload own SMART MIND videos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.can_publish_smart_mind_video()
);

-- Publish immediately; no admin approval queue. Keep channel ownership enforced.
alter table public.video_submissions enable row level security;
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
