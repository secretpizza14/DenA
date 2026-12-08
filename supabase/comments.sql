-- ============================================================
-- D&A — comments (run this if you already ran schema.sql)
-- Supabase Dashboard → SQL Editor → New query → paste → Run.
-- Safe to re-run.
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

-- everyone signed in can read; write your own; owner can delete any
create policy "read comments" on public.comments
  for select to authenticated using (true);
create policy "insert own comment" on public.comments
  for insert to authenticated with check (author_id = auth.uid());
create policy "delete own comment or owner" on public.comments
  for delete to authenticated
  using (author_id = auth.uid() or public.is_owner());

grant select, insert, update, delete on public.comments to authenticated;

-- live updates (ignore if already in the publication)
do $$ begin
  alter publication supabase_realtime add table public.comments;
exception when duplicate_object then null;
end $$;
