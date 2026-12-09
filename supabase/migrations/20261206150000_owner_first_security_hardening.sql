-- SMART MIND: owner-first authorization hardening.
-- Apply only to the SMART MIND Supabase project after the existing account,
-- username-only subscription, video-management, channels, and storage migrations.
-- The owner UUID must be identified from the owner's authenticated session and
-- assigned manually by the project owner in the Supabase SQL editor.

-- Extend the role model without allowing clients to assign privileged roles.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check check (role in ('member', 'admin', 'owner', 'super_admin'));

-- Authorization helpers use a fixed empty search_path and fully qualified names.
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

create or replace function public.is_smart_mind_owner()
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
      and p.role in ('owner', 'super_admin')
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

-- Only the owner can appoint or revoke an admin. The owner role itself cannot
-- be granted, changed, or removed through this RPC.
create or replace function public.set_smart_mind_admin_role(
  p_user_id uuid,
  p_make_admin boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_smart_mind_owner() then
    raise exception 'owner authorization required' using errcode = '42501';
  end if;

  if p_user_id = auth.uid() then
    raise exception 'owner role cannot be changed here' using errcode = '42501';
  end if;

  update public.profiles
  set role = case when p_make_admin then 'admin' else 'member' end
  where id = p_user_id
    and role in ('member', 'admin');

  if not found then
    raise exception 'member profile not found or protected' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.is_smart_mind_admin() from public, anon;
revoke all on function public.is_smart_mind_owner() from public, anon;
revoke all on function public.is_smart_mind_member_active() from public, anon;
revoke all on function public.set_smart_mind_admin_role(uuid, boolean) from public, anon;
grant execute on function public.is_smart_mind_admin() to authenticated;
grant execute on function public.is_smart_mind_owner() to authenticated;
grant execute on function public.is_smart_mind_member_active() to authenticated;
grant execute on function public.set_smart_mind_admin_role(uuid, boolean) to authenticated;


-- Owner-only manager directory. It does not expose member records to admins.
create or replace function public.get_smart_mind_admin_users()
returns table(user_id uuid, username text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.username, p.created_at
  from public.profiles p
  where p.role = 'admin'
    and public.is_smart_mind_owner()
  order by p.created_at asc;
$$;

create or replace function public.get_smart_mind_manager_candidates()
returns table(user_id uuid, username text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.username, p.created_at
  from public.profiles p
  where p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2
    and public.is_smart_mind_owner()
  order by p.created_at asc;
$$;
revoke all on function public.get_smart_mind_manager_candidates() from public, anon;
grant execute on function public.get_smart_mind_manager_candidates() to authenticated;

revoke all on function public.get_smart_mind_admin_users() from public, anon;
grant execute on function public.get_smart_mind_admin_users() to authenticated;

-- Profiles: members read their own row and may change only their username.
alter table public.profiles enable row level security;
drop policy if exists "members read own profile" on public.profiles;
drop policy if exists "members update own basic profile" on public.profiles;
create policy "members read own profile"
on public.profiles for select to authenticated
using (auth.uid() = id);
create policy "members update own basic profile"
on public.profiles for update to authenticated
using (auth.uid() = id)
with check (auth.uid() = id);

revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
revoke update on public.profiles from anon, authenticated;
grant update (username) on public.profiles to authenticated;

-- Subscriptions: clients cannot directly insert, alter, or delete subscription
-- rows. The guarded owner/admin RPC remains the only management path.
alter table public.subscriptions enable row level security;
drop policy if exists "members read own subscription" on public.subscriptions;
drop policy if exists "admins read subscriptions" on public.subscriptions;
create policy "members read own subscription"
on public.subscriptions for select to authenticated
using (auth.uid() = user_id);
create policy "admins read subscriptions"
on public.subscriptions for select to authenticated
using (public.is_smart_mind_admin());

revoke all on public.subscriptions from anon, authenticated;
grant select on public.subscriptions to authenticated;

-- Keep existing free subscription status management limited to administrators.
-- Recreate the RPC so its search path cannot be shadowed.
create or replace function public.set_smart_mind_subscription_status(
  p_user_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_smart_mind_admin() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  if p_status not in ('active', 'cancelled') then
    raise exception 'invalid subscription status' using errcode = '22023';
  end if;
  update public.subscriptions s
  set status = p_status
  from public.profiles p
  where s.user_id = p.id
    and p.id = p_user_id
    and p.role = 'member'
    and s.plan = 'free';
  if not found then
    raise exception 'member subscription not found' using errcode = 'P0002';
  end if;
end;
$$;
revoke all on function public.set_smart_mind_subscription_status(uuid, text) from public, anon;
grant execute on function public.set_smart_mind_subscription_status(uuid, text) to authenticated;

-- Video records: published videos remain publicly viewable; only active members
-- can publish their own videos. Only admins/owner can moderate or delete.
alter table public.video_submissions enable row level security;
drop policy if exists "members create submissions" on public.video_submissions;
drop policy if exists "members publish videos directly" on public.video_submissions;
drop policy if exists "members read own submissions" on public.video_submissions;
drop policy if exists "public read approved submissions" on public.video_submissions;
drop policy if exists "public read published subscriber videos" on public.video_submissions;
drop policy if exists "admins read submissions" on public.video_submissions;
drop policy if exists "admins review submissions" on public.video_submissions;
drop policy if exists "admins read all video submissions" on public.video_submissions;
drop policy if exists "admins update video submissions" on public.video_submissions;
drop policy if exists "admins delete video submissions" on public.video_submissions;

create policy "public read published subscriber videos"
on public.video_submissions for select to anon, authenticated
using (status = 'approved');
create policy "admins read all video submissions"
on public.video_submissions for select to authenticated
using (public.is_smart_mind_admin());
create policy "admins update video submissions"
on public.video_submissions for update to authenticated
using (public.is_smart_mind_admin())
with check (public.is_smart_mind_admin());
create policy "admins delete video submissions"
on public.video_submissions for delete to authenticated
using (public.is_smart_mind_admin());
create policy "members publish videos directly"
on public.video_submissions for insert to authenticated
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

revoke all on public.video_submissions from anon, authenticated;
grant select on public.video_submissions to anon, authenticated;
grant insert on public.video_submissions to authenticated;
grant update (status, reviewed_at) on public.video_submissions to authenticated;
grant delete on public.video_submissions to authenticated;

-- Channels: keep public channel discovery, but constrain every write to the
-- authenticated owner of that channel. Administrators can inspect all channels.
alter table public.channels enable row level security;
drop policy if exists "public read channels" on public.channels;
drop policy if exists "active members create own channel" on public.channels;
drop policy if exists "owners update own channel" on public.channels;
drop policy if exists "owners delete own channel" on public.channels;
drop policy if exists "admins read all channels" on public.channels;
create policy "public read channels"
on public.channels for select to anon, authenticated
using (true);
create policy "admins read all channels"
on public.channels for select to authenticated
using (public.is_smart_mind_admin());
create policy "active members create own channel"
on public.channels for insert to authenticated
with check (owner_id = auth.uid() and public.is_smart_mind_member_active());
create policy "owners update own channel"
on public.channels for update to authenticated
using (owner_id = auth.uid() and public.is_smart_mind_member_active())
with check (owner_id = auth.uid() and public.is_smart_mind_member_active());
create policy "owners delete own channel"
on public.channels for delete to authenticated
using (owner_id = auth.uid());

revoke all on public.channels from anon, authenticated;
grant select on public.channels to anon, authenticated;
grant insert, update, delete on public.channels to authenticated;

-- Storage: the video bucket is intentionally public for published video playback.
-- Uploads/overwrites/deletes remain scoped to the active member's own folder.
drop policy if exists "Public can view SMART MIND videos" on storage.objects;
drop policy if exists "Active members upload own SMART MIND videos" on storage.objects;
drop policy if exists "Owners update own SMART MIND videos" on storage.objects;
drop policy if exists "Owners delete own SMART MIND videos" on storage.objects;
create policy "Public can view SMART MIND videos"
on storage.objects for select to anon, authenticated
using (bucket_id = 'smart-mind-videos');
create policy "Active members upload own SMART MIND videos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.is_smart_mind_member_active()
);
create policy "Owners update own SMART MIND videos"
on storage.objects for update to authenticated
using (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
)
with check (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.is_smart_mind_member_active()
);
create policy "Owners delete own SMART MIND videos"
on storage.objects for delete to authenticated
using (
  bucket_id = 'smart-mind-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- IMPORTANT: public video playback is intentional. Private source files, keys,
-- backups, and owner documents must never be stored in this public video bucket.
