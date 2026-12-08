-- ============================================================
-- D&A — main page items (run this if you already ran schema.sql)
-- Supabase Dashboard → SQL Editor → New query → paste → Run.
-- Safe to re-run.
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

-- everyone signed in can read; only the owner can add, pin, delete
create policy "read home items" on public.home_items
  for select to authenticated using (true);
create policy "owner insert home item" on public.home_items
  for insert to authenticated
  with check (author_id = auth.uid() and public.is_owner());
create policy "owner update home item" on public.home_items
  for update to authenticated
  using (public.is_owner()) with check (public.is_owner());
create policy "owner delete home item" on public.home_items
  for delete to authenticated using (public.is_owner());

grant select, insert, update, delete on public.home_items to authenticated;

-- live updates (ignore if already in the publication)
do $$ begin
  alter publication supabase_realtime add table public.home_items;
exception when duplicate_object then null;
end $$;
