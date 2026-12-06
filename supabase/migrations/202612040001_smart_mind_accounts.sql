-- SMART MIND: accounts, free subscriptions, and moderated video submissions
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text,
  phone text,
  role text not null default 'member' check (role in ('member','admin')),
  created_at timestamptz not null default now()
);
alter table public.profiles add column if not exists username text;
create unique index if not exists profiles_phone_unique_idx
  on public.profiles (phone) where phone is not null and phone <> '';

create table if not exists public.subscriptions (
  id bigint generated always as identity primary key,
  user_id uuid not null unique references auth.users(id) on delete cascade,
  plan text not null default 'free' check (plan = 'free'),
  status text not null default 'active' check (status in ('active','cancelled')),
  started_at timestamptz not null default now()
);
create table if not exists public.video_submissions (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 3 and 140),
  video_url text not null check (video_url ~ '^https?://'),
  description text not null default '' check (char_length(description) <= 2000),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create index if not exists video_submissions_status_created_idx on public.video_submissions(status, created_at desc);

create or replace function public.handle_new_smart_mind_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles(id, phone) values (new.id, new.phone)
  on conflict (id) do nothing;
  return new;
end;
$$;
create or replace function public.handle_smart_mind_profile_subscription()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.username is not null and char_length(trim(new.username)) >= 2
     and new.phone is not null and new.phone <> '' then
    insert into public.subscriptions(user_id, plan, status)
    values (new.id, 'free', 'active')
    on conflict (user_id) do nothing;
  end if;
  return new;
end;
$$;drop trigger if exists on_smart_mind_profile_completed on public.profiles;
create trigger on_smart_mind_profile_completed
after insert or update of username, phone on public.profiles
for each row execute procedure public.handle_smart_mind_profile_subscription();

drop trigger if exists on_smart_mind_user_created on auth.users;
create trigger on_smart_mind_user_created after insert on auth.users
for each row execute procedure public.handle_new_smart_mind_user();

alter table public.profiles enable row level security;
alter table public.subscriptions enable row level security;
alter table public.video_submissions enable row level security;

drop policy if exists "members read own profile" on public.profiles;
create policy "members read own profile" on public.profiles for select to authenticated using (auth.uid() = id);
drop policy if exists "members update own basic profile" on public.profiles;
create policy "members update own basic profile" on public.profiles for update to authenticated
using (auth.uid() = id) with check (auth.uid() = id);

drop policy if exists "members read own subscription" on public.subscriptions;
create policy "members read own subscription" on public.subscriptions for select to authenticated using (auth.uid() = user_id);
drop policy if exists "members read own submissions" on public.video_submissions;
create policy "members read own submissions" on public.video_submissions for select to authenticated using (auth.uid() = user_id);
drop policy if exists "members create submissions" on public.video_submissions;
create policy "members create submissions" on public.video_submissions for insert to authenticated with check (auth.uid() = user_id and status = 'pending');
drop policy if exists "public read approved submissions" on public.video_submissions;
create policy "public read approved submissions" on public.video_submissions
for select to anon, authenticated using (status = 'approved');

drop policy if exists "admins read submissions" on public.video_submissions;
create policy "admins read submissions" on public.video_submissions for select to authenticated
using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'));
drop policy if exists "admins review submissions" on public.video_submissions;
create policy "admins review submissions" on public.video_submissions for update to authenticated
using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'))
with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'));

create or replace function public.get_smart_mind_subscriber_count()
returns bigint language sql stable security definer set search_path = ''
as $$ select count(*) from public.subscriptions where status = 'active'; $$;
revoke all on function public.get_smart_mind_subscriber_count() from public;
grant execute on function public.get_smart_mind_subscriber_count() to anon, authenticated;

grant select on public.profiles, public.subscriptions, public.video_submissions to authenticated;
grant select on public.video_submissions to anon;
grant update (username, phone) on public.profiles to authenticated;
grant insert on public.video_submissions to authenticated;
grant update on public.video_submissions to authenticated;

-- Anonymous sign-in must be enabled in Supabase Auth. It creates a private app session without SMS.
-- Promote the owner's exact profile UUID to admin from SQL Editor after the owner creates an account:
-- update public.profiles set role = 'admin' where id = 'OWNER_AUTH_USER_UUID';
-- Never grant members permission to update their role or expose a service_role key.
