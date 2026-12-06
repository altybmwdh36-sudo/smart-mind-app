-- SMART MIND: restore a user's read access to their own subscription only.
-- Assistant managers remain unable to read other subscribers' subscription rows.
alter table public.subscriptions enable row level security;

drop policy if exists "members read own subscription" on public.subscriptions;
create policy "members read own subscription"
on public.subscriptions
for select
to authenticated
using (auth.uid() = user_id);
