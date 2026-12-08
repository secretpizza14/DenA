# AGENTS.md — D&A

Instructions for AI coding agents (and future-us) working on this project.

## What this is

A small social feed for a middle-school club. People join a **12-seat roster**
(the door closes at 12), post text and photos, like each other's posts, and send
each other **direct messages** (text, photos, small videos). A top bar switches
between **Feed / Messages / Roster / Me** and toggles **dark / light** mode.

- **Live:** https://secretpizza14.github.io/DenA/
- **Repo:** https://github.com/secretpizza14/DenA
- **Canonical source:** `index.html` in this repo.
- A convenience copy lives at `~/Desktop/D&A/index.html` so Levi can double-click
  it. The repo is the source of truth — after editing, copy repo → Desktop so the
  two never drift.

## Hard constraints

- **One self-contained `index.html`.** All CSS, JS, and the font are inline. No
  build step, no npm, no bundler, no external CSS/JS/font files.
- **No Google, no Firebase.** Levi explicitly does not want Google involvement.
  The approved backend is **Supabase**, using only the public `anon` key in the
  page and Row Level Security on the database. Ask before adding any other
  service, account, analytics, or tracker.
- **Never commit secrets.** The site is public. No API keys with write power,
  passwords, or tokens in the page or repo. Only the `anon` key may ship.
- **Keep it working offline.** Opening the file directly must still work.
- **Keep the theme.** Dark charcoal cards with a lime accent, plus a light mode
  (both driven by CSS variables). Pixel wordmark, rounded cards. Don't redesign
  without being asked.
- **Respect `prefers-reduced-motion`** if animation is ever added.
- **Escape all user text** with `esc()` before inserting into HTML.
- **The 12-seat cap is client-side today and therefore bypassable.** Real
  enforcement must live in the database — see `SCHEMA.md`.

## Stack

- Vanilla HTML/CSS/JS, one file.
- ByteBounce (Medium) embedded as a base64 `@font-face`, used only for the
  wordmark and the join logo; body copy is system sans.
- No framework. Rendering is manual: mutate `state`, call `renderAll()`, which
  saves and repaints.
- Persistence today is `localStorage` (per browser, not shared).
- Feed layout is CSS multi-column masonry (`columns: 3` → 2 → 1).

## Data model

`state` is stored under `localStorage["dena-v1"]`:

```js
{
  me: memberId | null,          // the member id of whoever joined on this browser
  theme: 'dark' | 'light',
  members: [{ id, name, at, avatar }],  // roster, max 12 (CAP); avatar = 300px data URL
  posts: [{
    id, text, img,              // img is a downscaled JPEG data URL or null
    authorId, authorName,       // name is snapshotted at post time
    at, likes: [memberId]
  }],
  dms: {                        // keyed by the other member's id
    [peerId]: [{ id, from, kind: 'text' | 'image' | 'video', text, media, at }]
  }
}
```

- `theme` is also read by a tiny inline `<head>` script so the saved theme applies
  before first paint (no flash).
- `state.dms` is local-only: it's a demo inbox on this browser, not real delivery.
- Videos are capped at ~1 MB before being stored as a data URL (localStorage).

- The old `dnd-party-prep-v1` key (the original party planner) is left untouched.
- Photos are downscaled to ≤900px, JPEG ~0.82, before storing, to stay under the
  localStorage quota.
- Missing arrays are repaired on load; keep that pattern so old saves never crash.

The **target** Postgres schema (profiles / posts / likes / messages, the 12-seat
trigger, RLS, and the owner role) lives in `SCHEMA.md`, with runnable SQL in
`supabase/schema.sql`.

## Feature map

All in `index.html`:

- `join(name)` — claim a seat (blocked at `CAP`), set `state.me`
- `leave()` — release your seat; posts stay
- `addMember(name)` — add a roster member (demo helper for the local build)
- `addPost(text, img)` / `toggleLike(id)`
- `renderFeed()`, `renderRoster()`, `renderMe()`, `renderWho()`, `renderGate()`
  → `renderAll()`
- `showView('feed' | 'roster' | 'me')`
- `shrinkImage(file, done, max)` — canvas downscale before save (`max` defaults to
  900; avatars use 300)
- `avatarHTML(name, avatar)` — avatar with photo or colored initial
- `toggleTheme()` / `applyTheme()` — persist `state.theme` and repaint
- Messages — `renderDMs()`, `sendDM(kind, payload)`, `dmBubble(msg)`; the open
  conversation is the in-memory `dmPeer`; attaches use `#dmPhotoInput` /
  `#dmVideoInput`
- Photo chooser — `#photoBtn` opens `#photoMenu`: phones get Photo library /
  Take a photo / Choose file; laptops get the Files dialog only (a browser cannot
  reach the macOS Photos app, and the note tells the user to drag a photo onto the
  Desktop first). `onPick()` handles both hidden inputs and clears `value` so the
  same file can be re-picked.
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
cp "/Users/levi/Desktop/D&A/index.html" index.html   # if edited on Desktop
git add -A
git commit -m "…"
git push
```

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

- **Local-only.** Each browser has its own `state`; there are no accounts, no
  shared feed, and **no real message delivery** yet. Supabase is the approved path
  — blocked on the project **URL** and **anon key**.
- **The 12-seat cap is enforced in JS only.** Bypassable; move it to a DB trigger
  (`SCHEMA.md`) when the backend lands.
- **Photos live in localStorage**, so the quota is small. Move to Supabase
  Storage later.
- **No moderation**, reporting, or deleting other people's posts.
- A static GitHub Pages site cannot read a file on Levi's computer. Real
  accounts/shared data need a server or hosted backend; that is why Supabase
  exists here. Do not propose a local file as the database.

## When in doubt

Ask before: adding a dependency, adding a backend/service, changing the visual
theme, or deleting user data. Prefer working, tested, one-file changes over
rewrites.
