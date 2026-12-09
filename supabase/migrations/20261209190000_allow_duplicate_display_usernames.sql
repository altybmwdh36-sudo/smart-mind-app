-- SMART MIND: usernames are display labels, not unique login credentials.
-- Duplicate display names are allowed. This does NOT transfer account ownership,
-- subscriptions, or owner/admin privileges between anonymous auth identities.
-- Safe to re-run; applies only to public.profiles.

do $$
declare
  item record;
begin
  -- Remove UNIQUE constraints that include the username column.
  for item in
    select c.conname
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'profiles'
      and c.contype = 'u'
      and exists (
        select 1
        from unnest(c.conkey) as key(attnum)
        join pg_attribute a
          on a.attrelid = t.oid and a.attnum = key.attnum
        where a.attname = 'username'
      )
  loop
    execute format('alter table public.profiles drop constraint %I', item.conname);
  end loop;

  -- Remove standalone/composite UNIQUE indexes on username not owned by
  -- a remaining constraint. Keep the primary key and all unrelated indexes.
  for item in
    select idx.indexrelid::regclass as index_name
    from pg_index idx
    join pg_class tbl on tbl.oid = idx.indrelid
    join pg_namespace ns on ns.oid = tbl.relnamespace
    where ns.nspname = 'public'
      and tbl.relname = 'profiles'
      and idx.indisunique
      and not idx.indisprimary
      and not exists (
        select 1 from pg_constraint c where c.conindid = idx.indexrelid
      )
      and exists (
        select 1
        from unnest(idx.indkey) as key(attnum)
        join pg_attribute a
          on a.attrelid = tbl.oid and a.attnum = key.attnum
        where a.attname = 'username'
      )
  loop
    execute format('drop index if exists %s', item.index_name);
  end loop;
end;
$$;

comment on column public.profiles.username is
  'Public display name; duplicates are allowed and it is never an authentication credential.';
