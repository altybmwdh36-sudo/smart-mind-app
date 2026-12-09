-- SMART MIND: verified owner recovery after Android uninstall/reinstall.
-- The verified owner email is the proof of identity; the username is only the
-- profile label and is never sufficient to claim privileged access.

create table if not exists public.smart_mind_owners (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.smart_mind_owners enable row level security;

create or replace function public.claim_smart_mind_owner_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text;
  v_confirmed_at timestamptz;
  v_old_owner_id uuid;
  v_old_username text;
  v_matches integer;
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;

  select lower(coalesce(u.email, '')), u.email_confirmed_at
    into v_email, v_confirmed_at
  from auth.users u
  where u.id = auth.uid();

  if v_email <> 'altybmwdh36@gmail.com' or v_confirmed_at is null then
    raise exception 'owner email verification required' using errcode = '42501';
  end if;

  select count(*) into v_matches
  from public.profiles p
  where p.id <> auth.uid()
    and (
      p.role in ('admin', 'owner', 'super_admin')
      or exists (select 1 from public.smart_mind_owners o where o.user_id = p.id)
    )
    and trim(coalesce(p.username, '')) in ('أبو الطيب معوضه', 'ابو الطيب معوضه');

  if v_matches <> 1 then
    raise exception 'could not uniquely identify the previous owner profile; manual verification is required' using errcode = 'P0002';
  end if;

  select p.id, p.username
    into v_old_owner_id, v_old_username
  from public.profiles p
  where p.id <> auth.uid()
    and (
      p.role in ('admin', 'owner', 'super_admin')
      or exists (select 1 from public.smart_mind_owners o where o.user_id = p.id)
    )
    and trim(coalesce(p.username, '')) in ('أبو الطيب معوضه', 'ابو الطيب معوضه')
  limit 1;

  insert into public.profiles (id, username, phone, role)
  values (auth.uid(), '', null, 'member')
  on conflict (id) do nothing;

  -- Free the unique username before moving it to the verified account.
  update public.profiles
  set username = '', role = 'member'
  where id = v_old_owner_id;

  update public.profiles
  set username = v_old_username, role = 'owner'
  where id = auth.uid();

  delete from public.smart_mind_owners
  where user_id = v_old_owner_id;

  insert into public.smart_mind_owners (user_id)
  values (auth.uid())
  on conflict (user_id) do nothing;

  -- Keep the old subscription from becoming a duplicate historical identity.
  delete from public.subscriptions
  where user_id = v_old_owner_id;
  
  -- Preserve the owner's uploaded videos under the recovered identity.
  update public.video_submissions
  set user_id = auth.uid()
  where user_id = v_old_owner_id;
end;
$$;

revoke all on function public.claim_smart_mind_owner_account() from public, anon;
grant execute on function public.claim_smart_mind_owner_account() to authenticated;
