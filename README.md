# D&A

**Live site:** https://secretpizza14.github.io/DenA/

A small social feed for the club. Join the **12-seat roster**, post text and
photos, like each other's posts, and send **direct messages** (text, photos, small
videos). Home / Feed / Messages / Roster / Me live in a bar at the top, with a
dark/light toggle.

## What's inside

- **Home** — the landing page; the owner adds notes, pins them to the top, and deletes them
- **Feed** — 3-column masonry of post cards (2 on tablet, 1 on phone)
- **Post** — text + optional photo; appears instantly, newest first
- **Likes** — one heart per member per post
- **Comments** — reply under any post; authors and the owner can delete
- **Messages** — 1:1 DMs with text, photos, and small videos
- **Dean** — the club bot, pinned at the top of Messages; the owner teaches him facts, and everyone can chat with him
- **Roster** — exactly 12 seats, enforced by the database; when the 12th fills, the door closes
- **Me** — profile photo, your posts, likes received, rename, sign out
- **Dark / light mode** — one tap, remembered
- **Accent color** — open **Me → Customize** for the color wheel and presets (saved per browser)
- **Name-only join** — type a name and you're in; no email, no password
- **Owner code** — the owner can set one secret code in **Me**, then use it at the join screen to sign back into the same account on any device (owner-only; no email)
- **Owner** — the first person to join can delete any post, remove members, and make someone a **home editor**; the last owner can't leave
- **Home editors** — people the owner picks can add, pin, and delete notes on the main page
- **Shared + live** — data lives in Supabase and updates in real time

## Planned

Unread badges, invite links, notifications, and reporting. The table map and RLS
live in `SCHEMA.md`; the backlog is in `FEATURES.md`.

## Backend

Supabase project **DenA** (`zsjeiwwfdskjxwqwzril`). Run `supabase/schema.sql`
once in the SQL Editor, and enable **Authentication → Sign In / Providers →
Anonymous sign-ins** so people can join with just a name.

For the **owner code**, also turn off **Authentication → Sign In / Providers →
Email → Confirm email** (and "Secure email change", if shown). The owner account
then gets a hidden email + password (the code), so it can be recovered on any
browser. Everyone else still joins with only a name.

## Run it

Open `index.html` in a browser (it needs network access for Supabase). No build
step, no bundler.
