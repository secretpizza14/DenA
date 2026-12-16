# FEATURES.md — D&A backlog

Running list of everything we want to add. Add freely; we'll "spreadsheet" each
item into `SCHEMA.md` before building it.

Legend: ✅ shipped · 🟡 in progress · ⬜ planned · 💤 parked

## Shipped
| Feature | Status | Notes |
|---|---|---|
| Dark card feed (3-col masonry) | ✅ | matches the reference layout |
| Top nav bar (Feed / Messages / Roster / Me) | ✅ | was at the bottom in the reference |
| Main page (owner notes, pin, delete) | ✅ | new default landing page |
| Post text → appears instantly | ✅ | newest first, shared via Supabase |
| Post a photo | ✅ | downscale to ≤900px, stored in Supabase Storage |
| Photo chooser | ✅ | Library / Camera / Files on phones; Files on laptops |
| Likes | ✅ | one per member per post, shared |
| Roster capped at 12 | ✅ | **enforced by DB trigger** |
| Join gate | ✅ | name required, locked when full |
| Me page (stats, rename, sign out) | ✅ | |
| Dark / light theme toggle | ✅ | saved per browser, no flash |
| Accent color wheel | ✅ | Me → Customize; presets + any color, saved per browser |
| Profile photo | ✅ | 300px, stored in Supabase Storage |
| Direct messages | ✅ | text, photo, small video, real delivery |
| Name-only sign-in (anonymous) | ✅ | no email/password; enable in Supabase |
| Owner code login | ✅ | owner sets a secret code in Me; use it at the gate on any device (owner-only) |
| Owner role | ✅ | first to join is owner; can delete any post / remove members |
| Home editors | ✅ | owner grants in Roster; they can add / pin / delete main-page notes |
| Shared data across devices | ✅ | Supabase Postgres |
| Live updates | ✅ | Supabase Realtime on all tables |
| Comments on posts | ✅ | 280 chars; author or owner can delete; live |
| Relative timestamps | ✅ | feed cards + comments show "now / 5m / 2h / 3d" |
| Character counter | ✅ | composer shows n/280, turns red near the limit |
| Unique names | ✅ | case-insensitive; prevents two "Alex" entries |
| Owner-leave guard | ✅ | the last owner can't leave or delete their profile |
| Coalesced realtime | ✅ | bursts of changes trigger one reload (300ms) |
| Dean (club bot) | ✅ | pinned at the top of Messages; owner teaches facts; chat memory is per-browser |

## Planned
| Feature | Status | Notes |
|---|---|---|
| Unread / message badges | ⬜ | |
| Invite links | ⬜ | `invites` table |
| Notifications | ⬜ | |
| Moderation / report | ⬜ | owner can already remove |
| Edit own post | ⬜ | DB policy already allows it |

## Your ideas (add here)
- ⬜
- ⬜
- ⬜
