-- SMART MIND: make free membership depend on username only.
-- No phone, email, password, or OTP is required by the app.
create or replace function public.handle_smart_mind_profile_subscription()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.username is not null and char_length(trim(new.username)) >= 2 then
    insert into public.subscriptions(user_id, plan, status)
    values (new.id, 'free', 'active')
    on conflict (user_id) do nothing;
  end if;
  return new;
end;
$$;

drop trigger if exists on_smart_mind_profile_completed on public.profiles;
create trigger on_smart_mind_profile_completed
after insert or update of username, phone on public.profiles
for each row
execute procedure public.handle_smart_mind_profile_subscription();

-- Ensure the app can update only the username field; role remains protected.
grant update (username) on public.profiles to authenticated;
revoke update (phone) on public.profiles from authenticated;
revoke update (role) on public.profiles from authenticated;

-- Backfill free subscriptions for existing profiles that already have usernames.
insert into public.subscriptions(user_id, plan, status)
select p.id, 'free', 'active'
from public.profiles p
where p.username is not null
  and char_length(trim(p.username)) >= 2
on conflict (user_id) do nothing;
