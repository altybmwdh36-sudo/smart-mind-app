-- SMART MIND: align video storage permissions with the established username-only membership model.
-- Safe to re-run. Does not remove or weaken the existing direct-publish policy.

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

revoke all on function public.is_smart_mind_member_active() from public, anon;
grant execute on function public.is_smart_mind_member_active() to authenticated;

-- Keep the existing public video bucket and explicitly align its upload limits.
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

-- Recreate only the app's own upload policy. Keep public read and owner delete policies intact.
drop policy if exists "Active members upload own SMART MIND videos" on storage.objects;
create policy "Active members upload own SMART MIND videos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.is_smart_mind_member_active()
);

-- The established "members publish videos directly" policy from the previous migration
-- is intentionally preserved: it checks the member, approved status, and owned channel.
