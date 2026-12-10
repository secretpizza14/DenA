-- ============================================================
-- D&A — hardening (run this if you already ran schema.sql)
-- Supabase Dashboard → SQL Editor → New query → paste → Run.
-- Safe to re-run.
-- ============================================================

-- 1) names are unique, case-insensitively (two "Alex" entries confuse DMs)
create unique index if not exists profiles_name_lower_idx
  on public.profiles (lower(name));

-- 2) the last owner cannot delete their profile from the app
--    (SQL editor / service role is still allowed for admin fixes)
create or replace function public.profiles_guard_owner_delete()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.role = 'owner'
     and auth.uid() is not null
     and not exists (
       select 1 from public.profiles
       where role = 'owner' and id <> old.id
     )
  then
    raise exception 'Transfer ownership before leaving';
  end if;
  return old;
end $$;

drop trigger if exists profiles_guard_owner_delete on public.profiles;
create trigger profiles_guard_owner_delete
  before delete on public.profiles
  for each row execute function public.profiles_guard_owner_delete();
