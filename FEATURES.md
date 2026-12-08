# FEATURES.md — D&A backlog

Running list of everything we want to add. Add freely; we'll "spreadsheet" each
item into `SCHEMA.md` before building it.

Legend: ✅ shipped · 🟡 in progress · ⬜ planned · 💤 parked

## Shipped
| Feature | Status | Notes |
|---|---|---|
| Dark card feed (3-col masonry) | ✅ | matches the reference layout |
| Top nav bar (Feed / Roster / Me) | ✅ | was at the bottom in the reference |
| Post text → appears instantly | ✅ | newest first |
| Post a photo | ✅ | client-side downscale to ≤900px |
| Photo chooser | ✅ | Library / Camera / Files on phones; Files on laptops |
| Likes | ✅ | one per member per post |
| Roster capped at 12 | ✅ | client-side for now; server-side in SCHEMA.md |
| Join gate | ✅ | name required, locked when full |
| Me page (stats, rename, leave) | ✅ | |
| Dark / light theme toggle | ✅ | saved per browser, no flash |
| Profile photo | ✅ | downscaled to 300px |
| Direct messages | ✅ | text, photo, small video (local demo) |

## Planned
| Feature | Status | Notes |
|---|---|---|
| Real accounts (Supabase Auth) | ⬜ | email or GitHub login |
| Shared feed across devices | ⬜ | replace localStorage with `posts`/`likes` |
| Real DM delivery (realtime) | ⬜ | `messages` table + Realtime |
| Unread / message badges | ⬜ | |
| Server-enforced 12-seat cap | ⬜ | trigger in SCHEMA.md |
| Comments on posts | ⬜ | needs `comments` table |
| Profiles / avatars | ⬜ | `profiles.avatar_url` |
| Invite links | ⬜ | `invites` table |
| Notifications | ⬜ | |
| Moderation / report | ⬜ | |

## Your ideas (add here)
- ⬜
- ⬜
- ⬜
