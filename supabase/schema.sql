-- ============================================================
-- D&A — Supabase schema
-- Run once in the Supabase SQL Editor (Dashboard → SQL Editor → New query).
-- Safe to re-run: tables use IF NOT EXISTS, triggers/policies are dropped first,
-- and realtime additions ignore "already a member".
-- ============================================================

-- ---------- profiles (the 12-seat roster) -------------------
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 18),
  seat       smallint unique check (seat between 1 and 12),
  role       text not null default 'member' check (role in ('owner','editor','member')),
  avatar_url text,
  joined_at  timestamptz not null default now()
);

-- Existing projects: widen the role check so 'editor' is allowed.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('owner', 'editor', 'member'));

-- Names must be unique (case-insensitive) so the feed/DMs aren't ambiguous.
create unique index if not exists profiles_name_lower_idx
  on public.profiles (lower(name));

-- One BEFORE INSERT trigger does all the seating logic:
--   * hard 12-seat cap (advisory lock = safe under concurrent joins)
--   * assign the lowest free seat
--   * the first person to ever join becomes the owner
create or replace function public.profiles_before_insert()
returns trigger language plpgsql as $$
begin
  perform pg_advisory_xact_lock(4242);

  if (select count(*) from public.profiles) >= 12 then
    raise exception 'Roster is full (12/12)';
  end if;

  if new.seat is null then
    select s into new.seat
    from generate_series(1, 12) s
    where s not in (select seat from public.profiles where seat is not null)
    order by s limit 1;
  end if;

  if not exists (select 1 from public.profiles where role = 'owner') then
    new.role := 'owner';
  else
    -- never let a joiner pick their own role
    new.role := 'member';
  end if;

  return new;
end $$;

drop trigger if exists profiles_before_insert on public.profiles;
create trigger profiles_before_insert
  before insert on public.profiles
  for each row execute function public.profiles_before_insert();

-- helper used by RLS policies (SECURITY DEFINER avoids recursive RLS)
create or replace function public.is_owner()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'owner'
  );
$$;

-- editors can curate the main page (owner included)
create or replace function public.can_edit_home()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role in ('owner', 'editor')
  );
$$;

-- role/seat changes are owner-only (closes self-promotion via the API)
create or replace function public.profiles_guard_role()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_owner() then
    if new.role is distinct from old.role then
      raise exception 'Only the owner can change roles';
    end if;
    if new.seat is distinct from old.seat then
      raise exception 'Only the owner can move seats';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists profiles_guard_role on public.profiles;
create trigger profiles_guard_role
  before update on public.profiles
  for each row execute function public.profiles_guard_role();

-- the last owner cannot delete their profile from the app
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

-- ---------- posts ------------------------------------------
create table if not exists public.posts (
  id         uuid primary key default gen_random_uuid(),
  author_id  uuid not null references public.profiles(id) on delete cascade,
  body       text not null default '',
  image_url  text,
  created_at timestamptz not null default now(),
  check (char_length(body) <= 280)
);
create index if not exists posts_created_idx on public.posts (created_at desc);

-- ---------- likes ------------------------------------------
create table if not exists public.likes (
  post_id    uuid not null references public.posts(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

-- ---------- direct messages --------------------------------
create table if not exists public.messages (
  id           uuid primary key default gen_random_uuid(),
  sender_id    uuid not null references public.profiles(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  kind         text not null default 'text' check (kind in ('text','image','video')),
  body         text,
  media_url    text,
  created_at   timestamptz not null default now()
);
create index if not exists messages_pair_idx
  on public.messages (sender_id, recipient_id, created_at);

-- ============================================================
-- Row Level Security
-- ============================================================
alter table public.profiles enable row level security;
alter table public.posts    enable row level security;
alter table public.likes    enable row level security;
alter table public.messages enable row level security;

-- profiles: everyone signed in sees the roster; you edit yourself, owner edits anyone
drop policy if exists "read roster" on public.profiles;
drop policy if exists "insert self" on public.profiles;
drop policy if exists "update self or owner" on public.profiles;
drop policy if exists "delete self or owner" on public.profiles;
create policy "read roster" on public.profiles
  for select to authenticated using (true);
create policy "insert self" on public.profiles
  for insert to authenticated with check (id = auth.uid());
create policy "update self or owner" on public.profiles
  for update to authenticated
  using (id = auth.uid() or public.is_owner())
  with check (id = auth.uid() or public.is_owner());
create policy "delete self or owner" on public.profiles
  for delete to authenticated
  using (id = auth.uid() or public.is_owner());

-- posts: read all; write your own; owner can edit/delete anything
drop policy if exists "read posts" on public.posts;
drop policy if exists "insert own post" on public.posts;
drop policy if exists "update own or owner" on public.posts;
drop policy if exists "delete own or owner" on public.posts;
create policy "read posts" on public.posts
  for select to authenticated using (true);
create policy "insert own post" on public.posts
  for insert to authenticated with check (author_id = auth.uid());
create policy "update own or owner" on public.posts
  for update to authenticated
  using (author_id = auth.uid() or public.is_owner())
  with check (author_id = auth.uid() or public.is_owner());
create policy "delete own or owner" on public.posts
  for delete to authenticated
  using (author_id = auth.uid() or public.is_owner());

-- likes: read all; like/unlike as yourself
drop policy if exists "read likes" on public.likes;
drop policy if exists "like self" on public.likes;
drop policy if exists "unlike self" on public.likes;
create policy "read likes" on public.likes
  for select to authenticated using (true);
create policy "like self" on public.likes
  for insert to authenticated with check (user_id = auth.uid());
create policy "unlike self" on public.likes
  for delete to authenticated using (user_id = auth.uid());

-- messages: private to the two people in the thread
drop policy if exists "read own dms" on public.messages;
drop policy if exists "send as self" on public.messages;
drop policy if exists "delete own sent" on public.messages;
create policy "read own dms" on public.messages
  for select to authenticated
  using (sender_id = auth.uid() or recipient_id = auth.uid());
create policy "send as self" on public.messages
  for insert to authenticated with check (sender_id = auth.uid());
create policy "delete own sent" on public.messages
  for delete to authenticated using (sender_id = auth.uid());

-- ============================================================
-- Grants (RLS still applies)
-- ============================================================
grant usage on schema public to authenticated;
grant select, insert, update, delete
  on public.profiles, public.posts, public.likes, public.messages
  to authenticated;

-- ============================================================
-- Realtime (live updates without refresh)
-- ============================================================
-- If a table is already in the publication this errors harmlessly; ignore it.
do $$ begin alter publication supabase_realtime add table public.profiles; exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.posts;    exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.likes;    exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.messages; exception when duplicate_object then null; end $$;

-- ============================================================
-- Storage bucket for post/DM photos and videos
-- ============================================================
insert into storage.buckets (id, name, public)
values ('media', 'media', true)
on conflict (id) do nothing;

drop policy if exists "public read media" on storage.objects;
drop policy if exists "auth upload media" on storage.objects;
create policy "public read media" on storage.objects
  for select using (bucket_id = 'media');
create policy "auth upload media" on storage.objects
  for insert to authenticated with check (bucket_id = 'media');

-- ============================================================
-- Comments
-- ============================================================
create table if not exists public.comments (
  id         uuid primary key default gen_random_uuid(),
  post_id    uuid not null references public.posts(id) on delete cascade,
  author_id  uuid not null references public.profiles(id) on delete cascade,
  body       text not null check (char_length(body) between 1 and 280),
  created_at timestamptz not null default now()
);
create index if not exists comments_post_idx on public.comments (post_id, created_at);

alter table public.comments enable row level security;

drop policy if exists "read comments" on public.comments;
drop policy if exists "insert own comment" on public.comments;
drop policy if exists "delete own comment or owner" on public.comments;
create policy "read comments" on public.comments
  for select to authenticated using (true);
create policy "insert own comment" on public.comments
  for insert to authenticated with check (author_id = auth.uid());
create policy "delete own comment or owner" on public.comments
  for delete to authenticated
  using (author_id = auth.uid() or public.is_owner());

grant select, insert, update, delete on public.comments to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.comments;
exception when duplicate_object then null;
end $$;

-- ============================================================
-- Main page items (owner-curated)
-- ============================================================
create table if not exists public.home_items (
  id         uuid primary key default gen_random_uuid(),
  author_id  uuid not null references public.profiles(id) on delete cascade,
  title      text check (title is null or char_length(title) <= 60),
  body       text not null check (char_length(body) between 1 and 1000),
  pinned     boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists home_items_order_idx
  on public.home_items (pinned desc, created_at desc);

alter table public.home_items enable row level security;

drop policy if exists "read home items" on public.home_items;
drop policy if exists "owner insert home item" on public.home_items;
drop policy if exists "owner update home item" on public.home_items;
drop policy if exists "owner delete home item" on public.home_items;
create policy "read home items" on public.home_items
  for select to authenticated using (true);
create policy "owner insert home item" on public.home_items
  for insert to authenticated
  with check (author_id = auth.uid() and public.can_edit_home());
create policy "owner update home item" on public.home_items
  for update to authenticated
  using (public.can_edit_home()) with check (public.can_edit_home());
create policy "owner delete home item" on public.home_items
  for delete to authenticated using (public.can_edit_home());

grant select, insert, update, delete on public.home_items to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.home_items;
exception when duplicate_object then null;
end $$;

-- ============================================================
-- Dean (the club bot) — owner-taught knowledge base
-- ============================================================
create table if not exists public.bot_facts (
  id         uuid primary key default gen_random_uuid(),
  author_id  uuid not null references public.profiles(id) on delete cascade,
  topic      text not null check (char_length(topic) between 1 and 80),
  answer     text not null check (char_length(answer) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists bot_facts_created_idx on public.bot_facts (created_at);

alter table public.bot_facts enable row level security;

drop policy if exists "read bot facts" on public.bot_facts;
drop policy if exists "owner insert bot fact" on public.bot_facts;
drop policy if exists "owner update bot fact" on public.bot_facts;
drop policy if exists "owner delete bot fact" on public.bot_facts;
create policy "read bot facts" on public.bot_facts
  for select to authenticated using (true);
create policy "owner insert bot fact" on public.bot_facts
  for insert to authenticated
  with check (author_id = auth.uid() and public.is_owner());
create policy "owner update bot fact" on public.bot_facts
  for update to authenticated
  using (public.is_owner()) with check (public.is_owner());
create policy "owner delete bot fact" on public.bot_facts
  for delete to authenticated using (public.is_owner());

grant select, insert, update, delete on public.bot_facts to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.bot_facts;
exception when duplicate_object then null;
end $$;
