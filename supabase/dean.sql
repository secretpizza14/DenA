-- ============================================================
-- D&A — Dean, the club bot (knowledge base)
-- Supabase Dashboard → SQL Editor → New query → paste → Run.
-- Safe to re-run.
-- ============================================================

create table if not exists public.bot_facts (
  id         uuid primary key default gen_random_uuid(),
  author_id  uuid not null references public.profiles(id) on delete cascade,
  topic      text not null check (char_length(topic) between 1 and 80),
  answer     text not null check (char_length(answer) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists bot_facts_created_idx on public.bot_facts (created_at);

alter table public.bot_facts enable row level security;

-- everyone can read what Dean knows; only the owner can teach him
drop policy if exists "read bot facts" on public.bot_facts;
drop policy if exists "owner insert bot fact" on public.bot_facts;
drop policy if exists "owner update bot fact" on public.bot_facts;
drop policy if exists "owner delete bot fact" on public.bot_facts;
create policy "read bot facts" on public.bot_facts
  for select to authenticated using (true);
create policy "owner insert bot fact" on public.bot_facts
  for insert to authenticated
  with check (author_id = auth.uid() and public.is_owner());
create policy "owner update bot fact" on public.bot_facts
  for update to authenticated
  using (public.is_owner()) with check (public.is_owner());
create policy "owner delete bot fact" on public.bot_facts
  for delete to authenticated using (public.is_owner());

grant select, insert, update, delete on public.bot_facts to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.bot_facts;
exception when duplicate_object then null;
end $$;
