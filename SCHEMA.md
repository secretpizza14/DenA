# SCHEMA.md — D&A data model ("the spreadsheet")

How the app maps onto Supabase/Postgres once the backend is wired up.
Today everything lives in `localStorage["dena-v1"]`; this is the target.

**Runnable SQL:** [`supabase/schema.sql`](supabase/schema.sql) — tables, triggers,
RLS, realtime, and the media bucket. Paste it into the Supabase SQL Editor once.

**Permission model:** the first person to join becomes **owner**. The owner can
edit/delete anyone's profile and posts; members can create their own posts, like,
and DM. DMs stay private to the two people in the thread — even the owner can't
read them.

## Tables

### `profiles` — the roster (max 12)
| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` | primary key, = `auth.users.id` |
| `name` | `text` | display name, 1–18 chars |
| `seat` | `smallint` | `1..12`, `unique` — the 12 seats |
| `role` | `text` | `'owner'` (first joiner) or `'member'` |
| `avatar_url` | `text` | Storage URL, nullable |
| `joined_at` | `timestamptz` | default `now()` |

### `posts` — the feed
| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` | primary key |
| `author_id` | `uuid` | → `profiles.id` |
| `body` | `text` | ≤ 280 chars |
| `image_url` | `text` | Supabase Storage URL, nullable |
| `created_at` | `timestamptz` | default `now()` |

### `likes` — hearts
| Column | Type | Notes |
|---|---|---|
| `post_id` | `uuid` | → `posts.id` |
| `user_id` | `uuid` | → `profiles.id` |
| `created_at` | `timestamptz` | |

Primary key: `(post_id, user_id)` — one like per person per post.

### `messages` — direct messages
| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` | primary key |
| `sender_id` | `uuid` | → `profiles.id` |
| `recipient_id` | `uuid` | → `profiles.id` |
| `kind` | `text` | `'text'` / `'image'` / `'video'` |
| `body` | `text` | text messages (nullable) |
| `media_url` | `text` | Storage URL for photo/video (nullable) |
| `created_at` | `timestamptz` | default `now()` |

### Later (backlog)
`comments`, `invites`, `reports`, `notifications`.

## Feature → table map

| Feature (in the app) | Table(s) |
|---|---|
| Join / display name | `profiles` |
| 12-seat cap | `profiles.seat` + trigger |
| Post text | `posts.body` |
| Post photo | `posts.image_url` + Storage bucket |
| Feed order (newest first) | `posts.created_at` |
| Like / unlike + count | `likes` |
| Me → posts / likes received | `posts`, `likes` |
| Dark / light mode | browser only (`state.theme`) |
| Profile photo | `profiles` + Storage |
| Direct messages (text/photo/video) | `messages` + Storage |
| Unread / realtime delivery | Realtime on `messages` |

## The 12-seat cap (must be server-side)

A JS check is only a speed bump — anyone can bypass it. The database has to
refuse the 13th row:

```sql
create table public.profiles (
  id        uuid primary key references auth.users(id) on delete cascade,
  name      text not null check (char_length(name) between 1 and 18),
  seat      smallint not null unique check (seat between 1 and 12),
  joined_at timestamptz not null default now()
);

create or replace function public.enforce_seat_cap()
returns trigger language plpgsql as $$
begin
  -- serialize concurrent joins, then count
  perform pg_advisory_xact_lock(4242);
  if (select count(*) from public.profiles) >= 12 then
    raise exception 'Roster is full (12/12)';
  end if;
  return new;
end $$;

create trigger seat_cap
  before insert on public.profiles
  for each row execute function public.enforce_seat_cap();
```

## Row Level Security

The `anon` key ships in the page, so **every table needs RLS**. Rules:

```sql
-- profiles: everyone signed in can see the roster; you can only edit yourself
alter table public.profiles enable row level security;
create policy "read roster"  on public.profiles for select to authenticated using (true);
create policy "insert self"  on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "update self"  on public.profiles for update to authenticated using (id = auth.uid());
create policy "delete self"  on public.profiles for delete to authenticated using (id = auth.uid());

-- posts: public read, own write
alter table public.posts enable row level security;
create policy "read posts"   on public.posts for select using (true);
create policy "insert own"   on public.posts for insert to authenticated with check (author_id = auth.uid());
create policy "update own"   on public.posts for update to authenticated using (author_id = auth.uid());
create policy "delete own"   on public.posts for delete to authenticated using (author_id = auth.uid());

-- likes: public read, like as yourself
alter table public.likes enable row level security;
create policy "read likes"   on public.likes for select using (true);
create policy "like self"    on public.likes for insert to authenticated with check (user_id = auth.uid());
create policy "unlike self"  on public.likes for delete to authenticated using (user_id = auth.uid());

-- messages: only the two people in a thread can read; send only as yourself
alter table public.messages enable row level security;
create policy "read own dms" on public.messages for select to authenticated
  using (sender_id = auth.uid() or recipient_id = auth.uid());
create policy "send as self" on public.messages for insert to authenticated
  with check (sender_id = auth.uid());
create policy "delete own sent" on public.messages for delete to authenticated
  using (sender_id = auth.uid());
```

## Notes
- `service_role` key never goes in the page. Only `anon`.
- Photos: Storage bucket `posts`, public read, authenticated write limited to your folder.
- DM media: same bucket (or `dms`), read restricted to thread participants.
- Turn on **Realtime** for `messages` so DMs arrive live once Supabase is wired up.
- The GitHub integration in Supabase (repo → migrations) is optional; run SQL in the dashboard first.
