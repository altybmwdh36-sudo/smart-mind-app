-- SMART MIND: public comment reading and trusted author identity.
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
  where p.id = auth.uid();

  new.username := coalesce(profile_name, 'عضو');
  new.body := btrim(new.body);
  new.created_at := now();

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
for each row execute function public.set_smart_mind_video_comment_identity();

-- Public visitors can read comments; only authenticated members can add them.
drop policy if exists "authenticated users read video comments" on public.video_comments;
drop policy if exists "public read video comments" on public.video_comments;
create policy "public read video comments"
on public.video_comments for select to anon, authenticated
using (true);

grant select on public.video_comments to anon, authenticated;
revoke insert on public.video_comments from anon, authenticated;
grant insert (video_key, video_title, user_id, body)
  on public.video_comments to authenticated;
revoke all on function public.set_smart_mind_video_comment_identity()
  from public, anon, authenticated;