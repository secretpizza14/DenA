-- ============================================================
-- D&A — move ownership + all content to a newly joined account
-- 1) On the live site, join with the name "Levi" (or change new_name below).
-- 2) Supabase Dashboard → SQL Editor → New query → paste → Run.
-- One-time. Safe to re-run (it exits if there is nothing to move).
-- ============================================================

do $$
declare
  new_name   text := 'Levi';          -- the name you just joined with
  final_name text := 'Linkoman919';   -- the name to restore
  old_id     uuid;
  new_id     uuid;
  old_avatar text;
  old_joined timestamptz;
begin
  -- the current owner profile (the one whose browser session was lost)
  select id, avatar_url, joined_at
    into old_id, old_avatar, old_joined
    from public.profiles
   where role = 'owner'
   order by joined_at
   limit 1;

  -- the profile you just created by joining
  select id into new_id
    from public.profiles
   where lower(name) = lower(new_name)
   limit 1;

  if old_id is null then
    raise exception 'No owner profile found.';
  end if;
  if new_id is null then
    raise exception 'Join the live site with the name % first.', new_name;
  end if;
  if new_id = old_id then
    raise exception 'This account is already the owner — nothing to move.';
  end if;

  -- move all content to the new account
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

  -- remove the old owner (frees seat 1; SQL editor bypasses the app guards)
  delete from public.profiles where id = old_id;

  -- restore identity, role, and seat on the new profile
  update public.profiles
     set name       = final_name,
         role       = 'owner',
         seat       = 1,
         avatar_url = coalesce(avatar_url, old_avatar),
         joined_at  = least(joined_at, old_joined)
   where id = new_id;
end $$;
