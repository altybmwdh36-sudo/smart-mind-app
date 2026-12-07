-- SMART MIND: allow subscribers to save an unverified phone contact number.
-- No SMS/OTP is sent. Anonymous Auth supplies the private app session.
-- Run after 20261206150000_owner_first_security_hardening.sql.

alter table public.profiles
  add column if not exists phone text;

create unique index if not exists profiles_phone_unique_idx
  on public.profiles (phone)
  where phone is not null and phone <> '';

-- Keep row-level security scoped to the authenticated user's own profile.
-- Clients may edit only their own username and phone; role remains protected.
revoke update on public.profiles from anon, authenticated;
grant update (username, phone) on public.profiles to authenticated;

-- The existing profile trigger in the username-only subscription migration
-- creates the free active subscription after a username of at least 2 chars is saved.
-- No client-side subscription INSERT/UPDATE privilege is granted.
