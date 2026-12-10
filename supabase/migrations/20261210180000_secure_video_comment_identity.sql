-- SMART MIND: prevent client-supplied identities in public video comments.
-- Apply this migration only to the SMART MIND Supabase project.

create or replace function public.set_smart_mind_video_comment_identity()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  profile_name text;
begin
  if auth.uid() is null or new.user_id is distinct from auth.uid() then
    raise exception 'comment author must match the authenticated account'
      using errcode = '42501';
  end if;

  select nullif(btrim(p.username), '')
    into profile_name
  from public.profiles p
  where p.id = auth.uid()
    and p.role = 'member';

  if profile_name is null then
    raise exception 'active member profile required'
      using errcode = '42501';
  end if;

  new.username := profile_name;
  new.body := btrim(new.body);

  if char_length(new.body) < 1 or char_length(new.body) > 1000 then
    raise exception 'comment must contain between 1 and 1000 characters'
      using errcode = '22023';
  end if;

  return new;
end;
$$;

drop trigger if exists smart_mind_set_video_comment_identity
  on public.video_comments;

create trigger smart_mind_set_video_comment_identity
before insert on public.video_comments
for each row
execute function public.set_smart_mind_video_comment_identity();

-- Remove table-wide INSERT, then allow only the fields supplied by the app.
-- The username is assigned by the database trigger, never by the client.
revoke insert on public.video_comments from anon, authenticated;
grant insert (video_key, video_title, user_id, body)
  on public.video_comments to authenticated;

revoke all on function public.set_smart_mind_video_comment_identity()
  from public, anon, authenticated;
