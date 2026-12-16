# SCHEMA.md — D&A data model ("the spreadsheet")

How the app maps onto Supabase/Postgres. The app is wired up; `supabase/schema.sql`
is the source of truth and this doc explains it.

**Runnable SQL:** [`supabase/schema.sql`](supabase/schema.sql) — tables, triggers,
RLS, realtime, and the media bucket. Paste it into the Supabase SQL Editor once.

**Permission model:** the first person to join becomes **owner**. The owner can
edit/delete anyone's profile and posts, curate the main page, and grant **home
editor** status. Editors can add, pin, and delete main-page notes; members can
create their own posts, like, comment, and DM. DMs stay private to the two people
in the thread — even the owner can't read them.

**Auth model:** everyone joins with Supabase **anonymous sign-in**, so there is
no email or password for members. As an owner-only recovery path, the owner can
set an **owner code** in **Me**. That calls `supabase.auth.updateUser({ email:
'dena-owner@dena.club', password: code })` once, converting the owner's anonymous user
into a permanent email/password user. From then on the gate's **Owner? Sign in
with your code** form calls `signInWithPassword`; the same auth user (and profile)
comes back on any browser. No tables or RLS changes are involved — Supabase Auth
stores the hashed password. The project must have **Confirm email** turned off so
the synthetic address never needs a confirmation link.

## Tables

### `profiles` — the roster (max 12)
| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` | primary key, = `auth.users.id` |
| `name` | `text` | display name, 1–18 chars, unique (case-insensitive) |
| `seat` | `smallint` | `1..12`, `unique` — the 12 seats |
| `role` | `text` | `'owner'` (first joiner), `'editor'` (main page editor), or `'member'` |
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

### `comments` — replies on posts
| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` | primary key |
| `post_id` | `uuid` | → `posts.id` (cascade delete) |
| `author_id` | `uuid` | → `profiles.id` |
| `body` | `text` | 1–280 chars |
| `created_at` | `timestamptz` | default `now()` |

### `home_items` — owner/editor-curated main page
| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` | primary key |
| `author_id` | `uuid` | → `profiles.id` (owner or editor) |
| `title` | `text` | optional, ≤60 chars |
| `body` | `text` | 1–1000 chars |
| `pinned` | `boolean` | default `false`; pinned items sort to the top |
| `created_at` | `timestamptz` | default `now()` |

### `bot_facts` — Dean's knowledge (club bot)
| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` | primary key |
| `author_id` | `uuid` | → `profiles.id` (the owner who taught it) |
| `topic` | `text` | 1–80 chars (question or topic keywords) |
| `answer` | `text` | 1–1000 chars |
| `created_at` | `timestamptz` | default `now()` |

Dean's **chat history is per-browser** (`localStorage['dena-dean']`) and never
stored in Postgres — only the facts everyone shares live in the table.

### Later (backlog)
`invites`, `reports`, `notifications`.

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
| Comments on posts | `comments` |
| Main page notes / pins | `home_items` |
| Home editors | `profiles.role = 'editor'` |
| Dean (club bot) | `bot_facts` (knowledge) + `localStorage` (chat) |
| Unique names | `profiles_name_lower_idx` |
| Unread / realtime delivery | Realtime on all tables |

## The 12-seat cap (server-side, shipped)

The real guard is the `profiles_before_insert` trigger in
[`supabase/schema.sql`](supabase/schema.sql). It takes an advisory lock, rejects
the 13th row with `Roster is full (12/12)`, assigns the lowest free seat, and makes
the first-ever profile the **owner**. The client's `state.members.length >= CAP`
check is only for nicer UX.

The `profiles_guard_role` trigger also blocks members from changing their own
role or seat through the API, and `profiles_guard_owner_delete` stops the last
owner from deleting their profile (transfers and admin SQL are still allowed).

## Row Level Security

The publishable key ships in the page, so **every table has RLS**. The full,
owner-aware policies are in `supabase/schema.sql`; the shape is:

```sql
-- profiles: roster readable by signed-in users; edit yourself, owner edits anyone
create policy "read roster"        on public.profiles for select to authenticated using (true);
create policy "insert self"        on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "update self or owner" on public.profiles for update to authenticated
  using (id = auth.uid() or public.is_owner())
  with check (id = auth.uid() or public.is_owner());
create policy "delete self or owner" on public.profiles for delete to authenticated
  using (id = auth.uid() or public.is_owner());

-- posts: read all; write your own; owner edits/deletes anything
create policy "insert own post"     on public.posts for insert to authenticated with check (author_id = auth.uid());
create policy "update own or owner" on public.posts for update to authenticated
  using (author_id = auth.uid() or public.is_owner())
  with check (author_id = auth.uid() or public.is_owner());
create policy "delete own or owner" on public.posts for delete to authenticated
  using (author_id = auth.uid() or public.is_owner());

-- messages: private to the two people in the thread (owner included can't read others')
create policy "read own dms" on public.messages for select to authenticated
  using (sender_id = auth.uid() or recipient_id = auth.uid());

-- comments: read all; write your own; owner deletes any
create policy "read comments" on public.comments for select to authenticated using (true);
create policy "insert own comment" on public.comments for insert to authenticated
  with check (author_id = auth.uid());
create policy "delete own comment or owner" on public.comments for delete to authenticated
  using (author_id = auth.uid() or public.is_owner());

-- main page: everyone reads; owner and home editors add, pin, delete
create policy "read home items" on public.home_items for select to authenticated using (true);
create policy "owner insert home item" on public.home_items for insert to authenticated
  with check (author_id = auth.uid() and public.can_edit_home());
create policy "owner update home item" on public.home_items for update to authenticated
  using (public.can_edit_home()) with check (public.can_edit_home());
create policy "owner delete home item" on public.home_items for delete to authenticated
  using (public.can_edit_home());

-- Dean: everyone reads his facts; only the owner teaches or forgets
create policy "read bot facts" on public.bot_facts for select to authenticated using (true);
create policy "owner insert bot fact" on public.bot_facts for insert to authenticated
  with check (author_id = auth.uid() and public.is_owner());
create policy "owner update bot fact" on public.bot_facts for update to authenticated
  using (public.is_owner()) with check (public.is_owner());
create policy "owner delete bot fact" on public.bot_facts for delete to authenticated
  using (public.is_owner());
```

`public.is_owner()` is `SECURITY DEFINER` so the policy can check the owner role
without recursive RLS.

## Notes
- The key in the page is Supabase's **publishable** key. Never ship `service_role`.
- Media: one public bucket, `media` (`posts/…`, `avatars/…`, `dms/…`). Uploads use
  unique filenames so inserts never need an UPDATE policy.
- **Realtime** is on for `profiles`, `posts`, `likes`, `messages`, `comments`,
  `home_items`, `bot_facts`; the client reloads on any change (debounced 300ms).
- If comments don't appear, run [`supabase/comments.sql`](supabase/comments.sql)
  (the main `schema.sql` also includes it for fresh installs).
- If the main page says it needs setup, run [`supabase/home.sql`](supabase/home.sql).
- Home editors need [`supabase/editors.sql`](supabase/editors.sql) (role
  constraint, `can_edit_home()`, and an owner-only role guard). You can also
  re-run `schema.sql` — it is idempotent and includes every migration.
- Dean's knowledge base needs [`supabase/dean.sql`](supabase/dean.sql).
- Unique names and the last-owner delete guard need
  [`supabase/hardening.sql`](supabase/hardening.sql).
- The GitHub integration in Supabase (repo → migrations) is optional; run SQL in the dashboard first.
