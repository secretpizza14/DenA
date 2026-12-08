# D&A

**Live site:** https://secretpizza14.github.io/DenA/

A small, dark-themed social feed for the club. Join the **12-seat roster**, post
text and photos, and like each other's posts. Feed / Roster / Me live in a bar at
the top.

## What's inside

- **Feed** — 3-column masonry of post cards (2 on tablet, 1 on phone)
- **Post** — text + optional photo; appears instantly, newest first
- **Likes** — one heart per member per post
- **Roster** — exactly 12 seats; when the 12th fills, the door closes
- **Me** — your posts, likes received, rename, leave
- Everything saves in `localStorage` for now (per browser)

## Planned

Real accounts and a shared feed via **Supabase**. The table map, the 12-seat
database trigger, and the RLS policies are sketched in `SCHEMA.md`; the backlog
is in `FEATURES.md`.

## Run it

Open `index.html` in a browser. No build step, no dependencies, no network
requests.
