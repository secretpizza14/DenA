-- ============================================================
-- D&A — merge the two Linkoman919 profiles
-- Keeps the current (newer) account, folds the old owner into it,
-- restores owner + seat 1, and finally enforces unique names.
-- Run once in the Supabase SQL Editor. Safe to re-run.
-- ============================================================

do $$
declare
  old_id     uuid := 'fed69df9-e885-49f5-af0a-46fe4dbf09dc';  -- old Linkoman919, owner, seat 1
  new_id     uuid := 'f2b78f54-25d9-48f3-835d-b740de1f9e2d';  -- current Linkoman919, member, seat 3
  old_avatar text;
  old_joined timestamptz;
begin
  if old_id = new_id then
    raise exception 'Those are the same profile.';
  end if;
  if not exists (select 1 from public.profiles where id = old_id) then
    raise notice 'Old profile already gone; nothing to merge.';
    return;
  end if;
  if not exists (select 1 from public.profiles where id = new_id) then
    raise exception 'Current profile not found — join the live site once, then re-run.';
  end if;

  select avatar_url, joined_at into old_avatar, old_joined
    from public.profiles where id = old_id;

  -- move all content to the current account
  update public.posts      set author_id    = new_id where author_id = old_id;
  update public.comments   set author_id    = new_id where author_id = old_id;
  update public.home_items set author_id    = new_id where author_id = old_id;
  if to_regclass('public.bot_facts') is not null then
    update public.bot_facts set author_id = new_id where author_id = old_id;
  end if;
  update public.messages set sender_id    = new_id where sender_id    = old_id;
  update public.messages set recipient_id = new_id where recipient_id = old_id;

  -- likes are keyed by (post_id, user_id): drop duplicates, then move
  delete from public.likes l
   where l.user_id = new_id
     and exists (
       select 1 from public.likes o
        where o.user_id = old_id and o.post_id = l.post_id
     );
  update public.likes set user_id = new_id where user_id = old_id;

  -- remove the old owner (frees seat 1)
  delete from public.profiles where id = old_id;

  -- restore identity, role, seat on the current profile
  update public.profiles
     set name       = 'Linkoman919',
         role       = 'owner',
         seat       = 1,
         avatar_url = coalesce(avatar_url, old_avatar),
         joined_at  = least(joined_at, old_joined)
   where id = new_id;
end $$;

-- prevent duplicate names from ever happening again (case-insensitive)
create unique index if not exists profiles_name_lower_idx
  on public.profiles (lower(name));

-- and stop the last owner from deleting their profile from the app
create or replace function public.profiles_guard_owner_delete()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.role = 'owner'
     and auth.uid() is not null
     and not exists (
       select 1 from public.profiles
       where role = 'owner' and id <> old.id
     )
  then
    raise exception 'Transfer ownership before leaving';
  end if;
  return old;
end $$;

drop trigger if exists profiles_guard_owner_delete on public.profiles;
create trigger profiles_guard_owner_delete
  before delete on public.profiles
  for each row execute function public.profiles_guard_owner_delete();
