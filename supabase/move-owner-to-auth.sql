-- ============================================================
-- D&A — attach the owner profile + content to a confirmed
-- email/password auth account whose password is the owner code.
-- Also makes Kash a home editor.
-- Run once in the Supabase SQL Editor. Safe to re-run.
-- ============================================================

do $$
declare
  old_id     uuid := '162c3d61-45d5-4f33-85e1-adab9d0105f0';  -- current Linkoman919 owner profile
  new_id     uuid := 'fa85ca7f-e0fb-4d17-8d42-38a501eb8f3d';  -- confirmed dena-owner@dena.club login
  extra_id   uuid := '76951087-cfbd-4411-9175-6cd994c95970';  -- unused test login to remove
  old_avatar text;
  old_joined timestamptz;
begin
  if not exists (
    select 1 from auth.users
     where id = new_id and email = 'dena-owner@dena.club'
  ) then
    raise exception 'New owner login not found — stop and check.';
  end if;

  if not exists (
    select 1 from public.profiles
     where id = old_id and lower(name) = 'linkoman919'
  ) then
    raise exception 'Current Linkoman919 profile not found — stop and check.';
  end if;

  select avatar_url, joined_at into old_avatar, old_joined
    from public.profiles where id = old_id;

  if not exists (select 1 from public.profiles where id = new_id) then
    insert into public.profiles (id, name) values (new_id, '__owner_move__');
  end if;

  -- move all content to the confirmed owner login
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

  -- remove the old owner profile (content already moved)
  delete from public.profiles where id = old_id;

  -- restore identity, role, seat, and original join date
  update public.profiles
     set name       = 'Linkoman919',
         role       = 'owner',
         seat       = 1,
         avatar_url = coalesce(avatar_url, old_avatar),
         joined_at  = least(joined_at, old_joined)
   where id = new_id;

  -- make Kash a home editor
  update public.profiles
     set role = 'editor'
   where id = 'f70e971d-29d1-4249-a4f7-146be1e3078c'
     and lower(name) = 'kaddydaddy'
     and role <> 'owner';

  -- remove the unused extra login (never fails this script)
  begin
    delete from auth.users
     where id = extra_id
       and not exists (select 1 from public.profiles where id = extra_id);
  exception when others then
    raise notice 'Skipped cleanup of extra login: %', sqlerrm;
  end;
end $$;
