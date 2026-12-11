-- SMART MIND: video comments, channel subscriptions and in-app alerts.
create table if not exists public.video_comments (
  id uuid primary key default gen_random_uuid(),
  video_key text not null,
  video_title text not null default '',
  user_id uuid not null references auth.users(id) on delete cascade,
  username text not null default 'عضو',
  body text not null check (char_length(trim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists video_comments_video_created_idx on public.video_comments(video_key, created_at desc);
alter table public.video_comments enable row level security;
drop policy if exists "public read video comments" on public.video_comments;
create policy "public read video comments" on public.video_comments for select to anon, authenticated using (true);
drop policy if exists "members add own video comments" on public.video_comments;
create policy "members add own video comments" on public.video_comments for insert to authenticated
with check (user_id = auth.uid() and public.is_smart_mind_member_active());
drop policy if exists "authors and admins delete comments" on public.video_comments;
create policy "authors and admins delete comments" on public.video_comments for delete to authenticated
using (user_id = auth.uid() or public.is_smart_mind_admin());
grant select on public.video_comments to anon, authenticated;
grant insert, delete on public.video_comments to authenticated;

create table if not exists public.channel_subscriptions (
  channel_id uuid not null references public.channels(id) on delete cascade,
  subscriber_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(channel_id, subscriber_id)
);
create index if not exists channel_subscriptions_subscriber_idx on public.channel_subscriptions(subscriber_id);
alter table public.channel_subscriptions enable row level security;
drop policy if exists "public read channel subscription counts" on public.channel_subscriptions;
drop policy if exists "members read own channel subscriptions" on public.channel_subscriptions;
create policy "members read own channel subscriptions" on public.channel_subscriptions for select to authenticated
using (
  subscriber_id = auth.uid()
  or exists (select 1 from public.channels c where c.id = channel_id and c.owner_id = auth.uid())
);
drop policy if exists "members subscribe themselves" on public.channel_subscriptions;
create policy "members subscribe themselves" on public.channel_subscriptions for insert to authenticated
with check (subscriber_id = auth.uid() and public.is_smart_mind_member_active());
drop policy if exists "members unsubscribe themselves" on public.channel_subscriptions;
create policy "members unsubscribe themselves" on public.channel_subscriptions for delete to authenticated
using (subscriber_id = auth.uid());
grant select on public.channel_subscriptions to anon, authenticated;
grant insert, delete on public.channel_subscriptions to authenticated;

create or replace function public.get_smart_mind_channel_subscriber_count(p_channel_id uuid)
returns bigint language sql stable security definer set search_path = ''
as $$
  select count(*) from public.channel_subscriptions s where s.channel_id = p_channel_id;
$$;
revoke all on function public.get_smart_mind_channel_subscriber_count(uuid) from public;
grant execute on function public.get_smart_mind_channel_subscriber_count(uuid) to anon, authenticated;

create table if not exists public.channel_notification_preferences (
  channel_id uuid not null references public.channels(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  primary key(channel_id, user_id)
);
alter table public.channel_notification_preferences enable row level security;
drop policy if exists "users manage own channel alert preferences" on public.channel_notification_preferences;
create policy "users manage own channel alert preferences" on public.channel_notification_preferences
for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.channel_notification_preferences to authenticated;

create table if not exists public.user_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  channel_id uuid references public.channels(id) on delete cascade,
  video_id bigint references public.video_submissions(id) on delete cascade,
  title text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists user_notifications_user_created_idx on public.user_notifications(user_id, created_at desc);
alter table public.user_notifications enable row level security;
drop policy if exists "users read own notifications" on public.user_notifications;
create policy "users read own notifications" on public.user_notifications for select to authenticated using (user_id = auth.uid());
drop policy if exists "users mark own notifications read" on public.user_notifications;
create policy "users mark own notifications read" on public.user_notifications for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, update on public.user_notifications to authenticated;

create or replace function public.notify_channel_subscribers_on_video()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.status = 'approved' and new.channel_id is not null then
    insert into public.user_notifications(user_id, channel_id, video_id, title)
    select s.subscriber_id, new.channel_id, new.id, 'فيديو جديد: ' || new.title
    from public.channel_subscriptions s
    join public.channels c on c.id = s.channel_id
    left join public.channel_notification_preferences p
      on p.channel_id = s.channel_id and p.user_id = s.subscriber_id
    where s.channel_id = new.channel_id
      and s.subscriber_id <> new.user_id
      and c.notifications_enabled
      and coalesce(p.enabled, true);
  end if;
  return new;
end;
$$;
drop trigger if exists smart_mind_notify_channel_subscribers on public.video_submissions;
create trigger smart_mind_notify_channel_subscribers
after insert on public.video_submissions
for each row execute function public.notify_channel_subscribers_on_video();
