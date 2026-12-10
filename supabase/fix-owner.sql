-- ============================================================
-- D&A — restore Linkoman919 to the current account
-- Moves posts/comments/home notes from the old owner profile to the
-- accidental account (HIYA), then makes it the owner and frees the old seat.
-- Run once in the Supabase SQL Editor. Safe to re-run.
-- ============================================================

do $$
declare
  old_id     uuid := 'd409004c-a16f-4425-9053-281b6a0cb662';  -- old Linkoman919
  new_id     uuid := '7286bb59-7a81-4d34-9458-928998172862';  -- HIYA (you)
  old_avatar text;
  old_joined timestamptz;
begin
  -- nothing to do if the old profile is already gone
  if not exists (select 1 from public.profiles where id = old_id) then
    raise notice 'Old profile already removed; nothing to do.';
    return;
  end if;

  select avatar_url, joined_at into old_avatar, old_joined
    from public.profiles where id = old_id;

  -- move all content to the current account
  update public.posts      set author_id    = new_id where author_id = old_id;
  update public.comments   set author_id    = new_id where author_id = old_id;
  update public.home_items set author_id    = new_id where author_id = old_id;
  update public.messages   set sender_id    = new_id where sender_id = old_id;
  update public.messages   set recipient_id = new_id where recipient_id = old_id;

  -- likes are keyed by (post_id, user_id): drop duplicates, then move
  delete from public.likes l
   where l.user_id = new_id
     and exists (
       select 1 from public.likes o
        where o.user_id = old_id and o.post_id = l.post_id
     );
  update public.likes set user_id = new_id where user_id = old_id;

  -- rename + promote the current account
  update public.profiles
     set name       = 'Linkoman919',
         role       = 'owner',
         avatar_url = coalesce(avatar_url, old_avatar),
         joined_at  = least(joined_at, old_joined)
   where id = new_id;

  -- remove the duplicate profile, then take the freed seat 1
  delete from public.profiles where id = old_id;
  update public.profiles set seat = 1 where id = new_id;
end $$;
