-- SMART MIND: username-only accounts, subscriptions, and direct subscriber publishing (no admin pre-approval).
-- Apply this once in Supabase SQL Editor AFTER the existing 202612040001_smart_mind_accounts.sql.
-- Registration is username-only; subscription state remains in public.subscriptions.

alter table public.profiles alter column phone drop not null;
alter table public.profiles alter column username set default '';
update public.profiles set username = '' where username is null;
alter table public.profiles alter column username set not null;

create or replace function public.handle_new_smart_mind_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, username, phone, role)
  values (new.id, '', null, 'member')
  on conflict (id) do nothing;
  return new;
end;
$$;

create or replace function public.handle_smart_mind_profile_subscription()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.username is not null and char_length(trim(new.username)) >= 2 then
    insert into public.subscriptions (user_id, plan, status)
    values (new.id, 'free', 'active')
    on conflict (user_id) do nothing;
  end if;
  return new;
end;
$$;

drop trigger if exists on_smart_mind_profile_completed on public.profiles;
create trigger on_smart_mind_profile_completed
after insert or update of username on public.profiles
for each row execute procedure public.handle_smart_mind_profile_subscription();

-- Backfill free subscriptions for existing accounts that already have a username.
insert into public.subscriptions (user_id, plan, status)
select p.id, 'free', 'active'
from public.profiles p
where p.role = 'member'
  and char_length(trim(coalesce(p.username, ''))) >= 2
on conflict (user_id) do nothing;

create or replace function public.is_smart_mind_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin'
  );
$$;

create or replace function public.is_smart_mind_member_active()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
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

create or replace function public.get_smart_mind_subscriber_count()
returns bigint
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select count(*)
  from public.subscriptions s
  join public.profiles p on p.id = s.user_id
  where s.plan = 'free'
    and s.status = 'active'
    and p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2;
$$;

create or replace function public.get_smart_mind_admin_subscribers()
returns table(user_id uuid, username text, status text, created_at timestamptz)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.id, p.username, coalesce(s.status, 'cancelled'), p.created_at
  from public.profiles p
  left join public.subscriptions s on s.user_id = p.id and s.plan = 'free'
  where public.is_smart_mind_admin()
    and p.role = 'member'
    and char_length(trim(coalesce(p.username, ''))) >= 2
  order by p.created_at desc;
$$;

create or replace function public.set_smart_mind_subscription_status(
  p_user_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_smart_mind_admin() then
    raise exception 'not authorized' using errcode = '42501';
  end if;
  if p_status not in ('active', 'cancelled') then
    raise exception 'invalid subscription status' using errcode = '22023';
  end if;
  insert into public.subscriptions (user_id, plan, status)
  select p.id, 'free', p_status
  from public.profiles p
  where p.id = p_user_id and p.role = 'member'
  on conflict (user_id) do update set
    plan = excluded.plan,
    status = excluded.status;
end;
$$;

drop policy if exists "members update own basic profile" on public.profiles;
create policy "members update own basic profile"
on public.profiles for update to authenticated
using (auth.uid() = id)
with check (auth.uid() = id);

revoke update on public.profiles from authenticated;
revoke update (phone, role) on public.profiles from authenticated;
grant update (username) on public.profiles to authenticated;

drop policy if exists "admins read subscriptions" on public.subscriptions;
create policy "admins read subscriptions"
on public.subscriptions for select to authenticated
using (public.is_smart_mind_admin());

revoke insert, update, delete on public.subscriptions from anon, authenticated;
grant select on public.subscriptions to authenticated;

-- Subscriber videos become publicly visible immediately; no admin approval queue.
drop policy if exists "members create submissions" on public.video_submissions;
create policy "members publish videos directly" 
on public.video_submissions for insert to authenticated
with check (
  auth.uid() = user_id
  and status = 'approved'
  and public.is_smart_mind_member_active()
);

drop policy if exists "admins review submissions" on public.video_submissions;
drop policy if exists "admins read submissions" on public.video_submissions;
drop policy if exists "members read own submissions" on public.video_submissions;
drop policy if exists "public read approved submissions" on public.video_submissions;
create policy "public read published subscriber videos"
on public.video_submissions for select to anon, authenticated
using (status = 'approved');

grant execute on function public.is_smart_mind_admin() to anon, authenticated;
grant execute on function public.is_smart_mind_member_active() to anon, authenticated;
grant execute on function public.get_smart_mind_subscriber_count() to anon, authenticated;
grant execute on function public.get_smart_mind_admin_subscribers() to authenticated;
revoke all on function public.set_smart_mind_subscription_status(uuid, text) from public, anon;
grant execute on function public.set_smart_mind_subscription_status(uuid, text) to authenticated;

-- After the owner registers with a username, look up the exact UUID:
-- select id, username from public.profiles where username = 'YOUR_USERNAME';
-- Promote only that exact UUID manually as project owner:
-- update public.profiles set role = 'admin' where id = 'OWNER_AUTH_USER_UUID';
-- Never grant admin rights from the app or based on username alone.
