-- SMART MIND: subscriber-owned channels.
-- Each active free subscriber may own one channel. Existing videos remain public
-- and can be associated with the owner's channel when new videos are published.

create table if not exists public.channels (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 3 and 50),
  description text not null default '' check (char_length(description) <= 500),
  image_url text,
  created_at timestamptz not null default now()
);

alter table public.channels enable row level security;

drop policy if exists "public read channels" on public.channels;
create policy "public read channels"
on public.channels for select to anon, authenticated
using (true);

drop policy if exists "active members create own channel" on public.channels;
create policy "active members create own channel"
on public.channels for insert to authenticated
with check (
  owner_id = auth.uid()
  and public.is_smart_mind_member_active()
);

drop policy if exists "owners update own channel" on public.channels;
create policy "owners update own channel"
on public.channels for update to authenticated
using (owner_id = auth.uid() and public.is_smart_mind_member_active())
with check (owner_id = auth.uid() and public.is_smart_mind_member_active());

drop policy if exists "owners delete own channel" on public.channels;
create policy "owners delete own channel"
on public.channels for delete to authenticated
using (owner_id = auth.uid());

grant select on public.channels to anon, authenticated;
grant insert, update, delete on public.channels to authenticated;

alter table public.video_submissions
  add column if not exists channel_id uuid references public.channels(id) on delete set null;

create index if not exists video_submissions_channel_created_idx
  on public.video_submissions(channel_id, created_at desc)
  where channel_id is not null;

drop policy if exists "members publish videos directly" on public.video_submissions;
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

grant select on public.video_submissions to anon, authenticated;
