-- ============================================================
-- D&A — home editors (run this if you already ran schema.sql)
-- Supabase Dashboard → SQL Editor → New query → paste → Run.
-- Safe to re-run.
-- ============================================================

-- 1) allow a third role: owner / editor / member
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('owner', 'editor', 'member'));

-- 2) helpers: owner can do everything; editors can curate the main page
create or replace function public.can_edit_home()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role in ('owner', 'editor')
  );
$$;

-- 3) stop members from promoting themselves (role/seat changes are owner-only)
create or replace function public.profiles_guard_role()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_owner() then
    if new.role is distinct from old.role then
      raise exception 'Only the owner can change roles';
    end if;
    if new.seat is distinct from old.seat then
      raise exception 'Only the owner can move seats';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists profiles_guard_role on public.profiles;
create trigger profiles_guard_role
  before update on public.profiles
  for each row execute function public.profiles_guard_role();

-- 4) main page: owner + editors can add, pin, delete
drop policy if exists "owner insert home item" on public.home_items;
drop policy if exists "owner update home item" on public.home_items;
drop policy if exists "owner delete home item" on public.home_items;

create policy "owner insert home item" on public.home_items
  for insert to authenticated
  with check (author_id = auth.uid() and public.can_edit_home());
create policy "owner update home item" on public.home_items
  for update to authenticated
  using (public.can_edit_home()) with check (public.can_edit_home());
create policy "owner delete home item" on public.home_items
  for delete to authenticated using (public.can_edit_home());
