-- SMART MIND: persistent per-member video likes.
create table if not exists public.video_likes (
  video_key text not null check (char_length(trim(video_key)) between 1 and 500),
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (video_key, user_id)
);

create index if not exists video_likes_video_key_idx
  on public.video_likes(video_key);

alter table public.video_likes enable row level security;

drop policy if exists "members read own video likes" on public.video_likes;
create policy "members read own video likes"
  on public.video_likes for select to authenticated
  using (user_id = auth.uid());

drop policy if exists "active members like videos" on public.video_likes;
create policy "active members like videos"
  on public.video_likes for insert to authenticated
  with check (
    user_id = auth.uid()
    and public.is_smart_mind_member_active()
  );

drop policy if exists "members remove own video likes" on public.video_likes;
create policy "members remove own video likes"
  on public.video_likes for delete to authenticated
  using (user_id = auth.uid());

grant select, insert, delete on public.video_likes to authenticated;

create or replace function public.get_smart_mind_video_like_count(p_video_key text)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)
  from public.video_likes
  where video_key = p_video_key;
$$;

revoke all on function public.get_smart_mind_video_like_count(text) from public;
grant execute on function public.get_smart_mind_video_like_count(text) to anon, authenticated;
