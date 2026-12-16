-- ============================================================
-- D&A — move the owner account onto the current "Laaaaaaa" session,
-- and free Kash's empty "KadyDaddy" name.
-- Run once in the Supabase SQL Editor. Safe to re-run.
-- ============================================================

do $$
declare
  old_id     uuid := 'f2b78f54-25d9-48f3-835d-b740de1f9e2d';  -- Linkoman919, owner, seat 1
  new_id     uuid := '79dcd485-cffc-40fd-8537-75953b65d4ab';  -- Laaaaaaa, member, seat 3 (current browser)
  kady_id    uuid := 'f70e971d-29d1-4249-a4f7-146be1e3078c';  -- KadyDaddy, empty, seat 4
  old_avatar text;
  old_joined timestamptz;
begin
  if old_id = new_id then
    raise exception 'Those are the same profile.';
  end if;

  if not exists (select 1 from public.profiles where id = old_id and lower(name) = 'linkoman919') then
    raise exception 'Old Linkoman919 profile not found — stop and check.';
  end if;

  if not exists (select 1 from public.profiles where id = new_id and lower(name) = 'laaaaaaa') then
    raise exception 'Profile % is not Laaaaaaa — stop and check.', new_id;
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

  -- restore identity, role, and seat on the current profile
  update public.profiles
     set name       = 'Linkoman919',
         role       = 'owner',
         seat       = 1,
         avatar_url = coalesce(avatar_url, old_avatar),
         joined_at  = least(joined_at, old_joined)
   where id = new_id;

  -- free Kash's empty profile so he can rejoin with the same name
  if exists (select 1 from public.profiles where id = kady_id) then
    delete from public.profiles where id = kady_id;
  end if;
end $$;
