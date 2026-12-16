# AGENTS.md — D&A

Instructions for AI coding agents (and future-us) working on this project.

## What this is

A small social feed for a middle-school club. People join a **12-seat roster**
(the door closes at 12), post text and photos, like each other's posts, comment
on them, and send each other **direct messages** (text, photos, small videos). A
top bar switches between **Home / Feed / Messages / Roster / Me** and toggles
**dark / light** mode. **Home** is the landing page; the owner curates it (and
can appoint **home editors** to help).

- **Live:** https://secretpizza14.github.io/DenA/
- **Repo:** https://github.com/secretpizza14/DenA
- **Canonical source:** `index.html` in this repo.
- A convenience copy lives at `~/Desktop/D&A/index.html` so Levi can double-click
  it. The repo is the source of truth — after editing, copy repo → Desktop so the
  two never drift.

## Hard constraints

- **One self-contained `index.html`.** All CSS, app JS, and the font are inline.
  No build step, no npm, no bundler. The **only** external script is the Supabase
  JS SDK from jsDelivr (`@supabase/supabase-js@2`).
- **No Google, no Firebase.** Levi explicitly does not want Google involvement.
  The approved backend is **Supabase**, using only the public `anon` key in the
  page and Row Level Security on the database. Ask before adding any other
  service, account, analytics, or tracker.
- **Never commit secrets.** The site is public. No API keys with write power,
  passwords, or tokens in the page or repo. The Supabase **publishable** key is
  public by design and is the only key that may ship. Never ship `service_role`.
- **Needs the network.** Data lives in Supabase now, so opening the file offline
  shows a "Could not connect" gate. Keep that failure graceful; don't crash.
- **Keep the theme.** Dark charcoal cards with a lime accent, plus a light mode
  (both driven by CSS variables). Pixel wordmark, rounded cards. Don't redesign
  without being asked.
- **Respect `prefers-reduced-motion`** if animation is ever added.
- **Escape all user text** with `esc()` before inserting into HTML.
- **The 12-seat cap is enforced by the database** (`profiles_before_insert`
  trigger). Don't remove it; the client check is only for friendlier UX.

## Stack

- Vanilla HTML/CSS/JS, one file, plus the Supabase JS SDK from jsDelivr.
- ByteBounce (Medium) embedded as a base64 `@font-face`, used only for the
  wordmark and the join logo; body copy is system sans.
- No framework. Rendering is manual: mutate `state`, call `renderAll()`.
- **Backend:** Supabase (Postgres + Auth + Storage + Realtime). Config constants
  at the top of the script:
  - `SB_URL = 'https://zsjeiwwfdskjxwqwzril.supabase.co'`
  - `SB_KEY = 'sb_publishable_…'` (public publishable key — safe to ship)
- **Auth:** **name-only** join on top of Supabase **anonymous sign-ins**
  (`sb.auth.signInAnonymously()` in `joinWithName`). No email, no password. The
  anonymous session persists in the browser; pick a name and you're in. This must
  be enabled once in Supabase **Authentication → Sign In / Providers → Anonymous
  sign-ins**.
- **Owner code (owner-only exception):** `OWNER_EMAIL` is a hidden synthetic
  address. `setOwnerCode(code)` (Me → Owner code) calls
  `sb.auth.updateUser({ email: OWNER_EMAIL, password: code })` once, converting
  the owner's anonymous user into a permanent email/password user. From then on
  `signInOwner(code)` at the gate calls `signInWithPassword`, returning the same
  auth user and profile on any browser. The code is never stored in the file.
  **Confirm email** (and "Secure email change") must be off in Supabase, or the
  email lands in `new_email` and sign-in fails; the UI detects this.
- Feed layout is CSS multi-column masonry (`columns: 3` → 2 → 1).

## Data model

Live data is read from Supabase into an in-memory `state` on each load:

```js
state = {
  me: profileId | null,     // profiles.id for the signed-in user
  authUser,                 // supabase session user (null when signed out)
  needsName,                // signed in but has no profile row yet
  ready,                    // roster + feed + comments + home data loaded
  theme: 'dark' | 'light',
  accent: '#rrggbb' | null,   // custom accent color (null = theme default)
  members: [{ id, name, avatar, role, seat, at }],   // ≤12; role = owner/editor/member
  posts: [{ id, text, img, authorId, authorName, at, likes: [userId] }],
  comments: { [postId]: [{ id, postId, body, authorId, authorName, at }] },
  home: [{ id, title, body, pinned, authorId, authorName, at }],   // sorted pinned-first
  dms: { [peerId]: [{ id, from, kind: 'text'|'image'|'video', text, media, at }] },
  facts: [{ id, topic, answer }],   // Dean's shared knowledge base
  dean: [{ from, kind: 'text', text, at }]   // Dean chat, stored in localStorage only
}
```

- Tables (`profiles`, `posts`, `likes`, `messages`, `comments`, `home_items`,
  `bot_facts`, storage bucket `media`) are defined in `supabase/schema.sql`;
  `SCHEMA.md` documents them.
- **Theme** and **accent color** are the only things kept in `localStorage`
  (`dena-theme`, `dena-accent`), so each browser can look different. The theme is
  read by a tiny inline `<head>` script so it applies before first paint.
- Photos/videos upload to Supabase Storage (`media` bucket) and the row stores the
  public URL — no more localStorage quota problem.
- Videos are still capped ~1.2 MB client-side before upload (keep DMs light).
- The first person to ever join becomes **owner** (DB trigger); owner can
  edit/delete any post/profile and curate the **Home** page. The owner can also
  mark members as **home editors** (`profiles.role = 'editor'`), who can add,
  pin, and delete Home notes but nothing else. Role/seat changes are owner-only
  (enforced by the `profiles_guard_role` trigger), and the **last owner cannot
  delete their profile** (`profiles_guard_owner_delete`) — transfer ownership
  with SQL first.
- Names are **unique case-insensitively** (`profiles_name_lower_idx`); joining or
  renaming to an existing name shows "That name is taken".

## Feature map

All in the main `<script>` of `index.html`:

- **Boot/auth** — `boot()`, `handleSession(session)` (dedupes the
  `INITIAL_SESSION` + `getSession()` double fire), `joinWithName(name)` (signs
  in anonymously on first join), `signInOwner(code)` / `setOwnerCode(code)`
  (owner recovery), `gateOwnerMode` (gate switches between name and code forms),
  `leaveRoster()`, `signOut()`
- **Data** — `loadAll()` pulls profiles/posts/likes/messages/comments/home_items;
  `subscribeRealtime()` subscribes to `postgres_changes` on all six tables and
  reloads. Bursts are coalesced with a 300ms debounce. If `comments` or
  `home_items` is missing it warns once and keeps the rest working.
- **Actions** — `addPost(text, img)`, `toggleLike(id)`, `deletePost(id)`,
  `addComment(postId, text)`, `deleteComment(id)`,
  `addHomeItem(title, body, pinned)`, `toggleHomePin(id)`, `deleteHomeItem(id)`,
  `setEditor(id, on)` (owner only), `removeMember(id)`, `renameMe(name)`,
  `setAvatar(dataUrl)`, `sendDM(kind, payload)`, `uploadDataUrl(dataUrl, path)`
- **Render** — `renderHome()`, `renderFeed()`, `renderRoster()`, `renderMe()`,
  `renderWho()`, `renderDMs()`, `renderGate()` → `renderAll()`;
  `showView('home'|'feed'|'dms'|'roster'|'me')`;
  each card builds its own comments list in `cardHTML()` and submits via
  `[data-action="comment-form"]`; main-page cards use `homeCardHTML()` and
  `data-action="pin-home"` / `"delete-home"`
- `shrinkImage(file, done, max)` — canvas downscale before upload (`max` defaults
  to 900; avatars use 300)
- `relTime(ts)` — "now / 5m / 2h / 3d / Dec 3" for cards and comments
- `isNameTaken(error)` — maps the unique-name index error to a friendly toast
- `leaveRoster()` refuses for the last owner (DB trigger is the real guard)
- `avatarHTML(name, avatar)` — avatar with photo or colored initial
- `toggleTheme()` / `applyTheme()` — persist to `localStorage['dena-theme']`
- Accent color — `applyAccent()`, `setAccent(hex)`, `resetAccent()`; lives in the
  **Me** view inside `#customizePanel` ("Customize") with a native
  `<input type="color">` wheel plus presets and Reset. It sets `--accent`,
  `--accent-ink` (auto black/white for contrast) and `--accent-dark`; stored in
  `localStorage['dena-accent']`
- Messages — the open conversation is the in-memory `dmPeer`; attaches use
  `#dmPhotoInput` / `#dmVideoInput`
- **Dean** — a pinned synthetic contact (`DEAN_ID = '__dean__'`) at the top of
  Messages; not a roster seat. `deanReply(text)` handles greetings/thanks/identity,
  then `deanBest()` scores `bot_facts` by keyword overlap (topic weight 3, answer
  1; ≥0.5 wins), with `DEAN_FALLBACKS` for personality. `teachDean(topic, answer)`
  and `forgetFact(id)` are **owner-only** (RLS enforces it too). Chat memory is
  `localStorage['dena-dean']` via `loadDean()` / `saveDean()`; it is cleared on
  Leave. The name "Dean" is reserved so no member can impersonate the bot.
- Owner controls render a `✕` on any post (`data-action="delete-post"`), a
  remove `✕` in the roster (`data-action="remove-member"`), and an **Editor**
  toggle per member (`data-action="toggle-editor"`)
- Main-page controls check `canEditHome()` (owner or editor), while owner-only
  actions check `isOwner()`
- Role helpers — `me()`, `memberById(id)`, `isOwner()`, `canEditHome()`
- Photo chooser — `#photoBtn` opens `#photoMenu`: phones get Photo library /
  Take a photo / Choose file; laptops get the Files dialog only (a browser cannot
  reach the macOS Photos app, and the note tells the user to drag a photo onto the
  Desktop first). `onPick()` clears `value` so the same file can be re-picked.
- `toast(msg)` — bottom status pill
- `CAP = 12`

## Local testing

No Node on this machine. Use headless Chrome + JXA.

**JS syntax check:**

```sh
python3 - <<'PY'
import re
src = open('index.html').read()
open('/tmp/app.js','w').write(re.findall(r'<script>(.*?)</script>', src, re.S)[-1])
PY
osascript -l JavaScript -e 'ObjC.import("Foundation"); var s=$.NSString.stringWithContentsOfFileEncodingError("/tmp/app.js",$.NSUTF8StringEncoding,null).js; try{new Function(s);"PARSE OK"}catch(e){"PARSE ERROR: "+e.message}'
```

**Render / interaction test:** copy `index.html` to `/tmp/test.html`, append a
`<script>` that drives the page (call `join`, `addPost`, click likes, fill the
roster) and writes results into a `<pre id="z">`, then:

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless=new --disable-gpu --virtual-time-budget=4000 \
  --dump-dom "file:///tmp/test.html"
```

**Screenshot:**

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless=new --disable-gpu --hide-scrollbars \
  --virtual-time-budget=2500 --window-size=1100,900 \
  --screenshot=/tmp/shot.png "file:///Users/levi/Projects/D&A/index.html"
```

Headless Chrome enforces a ~500px minimum window width. To check phone widths,
load the page in a 360px/320px iframe from a wrapper page and screenshot that.

## Deploy

GitHub Pages serves `main` / root. After editing:

```sh
cd ~/Projects/D&A
git add -A
git commit -m "…"
git push
cp index.html "/Users/levi/Desktop/D&A/index.html"   # keep the Desktop copy in sync
```

The repo is the source of truth. If you ever edit the Desktop copy instead,
copy it back **before** committing (`cp "/Users/levi/Desktop/D&A/index.html" index.html`).

Pages rebuilds in ~40s. Verify the deployed copy, don't assume:

```sh
curl -s https://secretpizza14.github.io/DenA/ | grep -c "your marker"
```

## Conventions

- 2-space indent, semicolons, single quotes in JS, template literals for markup.
- Keep functions small; prefer delegated events (`data-view`, `data-action`) over
  inline handlers.
- CSS lives in one `<style>` block, grouped by section with `/* ---------- */`.
- Colors come from CSS variables (`--bg`, `--card`, `--accent`, `--ink`, …);
  don't hardcode duplicates.
- Reuse `.card`, `.btn`, `.panel`, `.slot`, `.avatar`, `.empty`.
- Comments in code explain *why*, not *what*.
- Do not "clean up" the embedded base64 font.

## Known gaps

- **Hardening needs a migration.** Existing projects must run
  [`supabase/hardening.sql`](supabase/hardening.sql) once (or re-run the
  idempotent `schema.sql`) for unique names + the last-owner delete guard.
- **Home editors need a migration.** Existing projects must run
  [`supabase/editors.sql`](supabase/editors.sql) once — or simply re-run the now
  idempotent [`supabase/schema.sql`](supabase/schema.sql) — which widens the role
  check, adds `can_edit_home()`, and installs the owner-only role/seat guard.
  Without it, granting "Editor" in the Roster errors.
- **Main page needs a migration.** Existing projects must run
  [`supabase/home.sql`](supabase/home.sql) once; until then Home shows a one-time
  "Main page needs setup" toast and the owner's Add button will error.
- **Comments need a migration.** Existing projects must run
  [`supabase/comments.sql`](supabase/comments.sql) once; until then the feed shows a
  one-time "Comments need setup" toast and cards simply have no comments.
- **Dean needs a migration.** Existing projects must run
  [`supabase/dean.sql`](supabase/dean.sql) once; until then the bot warns "Dean
  needs setup" and uses only canned replies. Only the owner can teach him, and his
  chat history is per-browser (it doesn't sync across devices).
- **Name-only sign-in must be enabled.** Supabase **Authentication → Sign In /
  Providers → Anonymous sign-ins** must be on, or the gate shows an instruction
  instead of letting people join.
- **Anonymous identity is device-bound.** The session lives in this browser. If
  someone clears site data or uses a different browser, they come back as a new
  anonymous user and rejoin as a new seat. Members free their own seat with
  **Leave** (Me page); the owner frees seats with **Remove**. The **last owner
  can't leave** — transfer ownership first — so avoid letting seats fill with
  ghost devices.
- **Owner recovery is the owner code.** Once the owner sets a code in **Me**,
  they can use **Owner? Sign in with your code** at the gate on any browser and
  get the same profile back — no SQL, no duplicate seat. This is the recommended
  fix if the owner's session is lost. If no code was set yet, the old SQL merge
  (`supabase/merge-linkoman.sql`) is still the fallback.
- **Owner = first join.** Whoever joins first owns the site. Levi must join
  before sharing the link, or a friend becomes owner.
- **Owner recovery is SQL-only.** If the owner profile is deleted or the owner's
  browser is lost, there is no in-app ownership transfer. Use
  [`supabase/fix-owner.sql`](supabase/fix-owner.sql) as the pattern: it has
  hardcoded old/new profile IDs, moves posts/comments/home notes/messages/likes
  to the new account, makes it `owner`, frees the old seat, and deletes the old
  profile. Edit the IDs for the situation before running it.
- **Realtime reloads everything.** Any change triggers a full `loadAll()`, but
  bursts are coalesced with a 300ms debounce. Fine at this size; patch local
  state (or refetch one table) before scaling.
- **Storage has insert+read policies only.** Uploads use unique filenames, so
  re-uploading never needs UPDATE. Add update/delete policies if you ever reuse
  paths.
- **Moderation** is limited to owner delete/remove. No reporting.
- A static GitHub Pages site cannot read a file on Levi's computer; Supabase is
  the server. Do not propose a local file as the database.

## When in doubt

Ask before: adding a dependency, adding a backend/service, changing the visual
theme, or deleting user data. Prefer working, tested, one-file changes over
rewrites.
