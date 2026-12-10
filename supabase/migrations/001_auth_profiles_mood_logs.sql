-- Mood Weather App — Supabase Auth + Database (v4.6)
-- =====================================================
-- HOW TO RUN THIS (one time, in the Supabase dashboard):
--   1. Open https://supabase.com/dashboard → your project
--      (gsofwewxouehasermuno) → SQL Editor → New query.
--   2. Paste this whole file and press Run. It is safe to run
--      twice — every statement is idempotent (IF NOT EXISTS /
--      DROP TRIGGER IF EXISTS / CREATE POLICY only when missing
--      is handled by the DO blocks below).
--   3. Check the "Results" pane says "Success. No rows returned".
--   4. Verify in Table Editor that `profiles` and `mood_logs`
--      exist, and in Authentication → Policies that RLS is on.
--
-- WHAT IT CREATES:
--   * profiles  — one row per user (display name + city), made
--     automatically on sign-up by the trigger below.
--   * mood_logs — one row per user per day (mood + optional note),
--     mirroring the app's local Hive mood log.
--
-- SECURITY:
--   * Row Level Security is ON for both tables: a user can only
--     ever read/write their OWN rows (auth.uid() = id / user_id).
--   * The GRANT lines are REQUIRED — since 30 Oct 2026 Supabase
--     no longer auto-grants Data API access to new tables in the
--     public schema. Without them the app gets "permission denied"
--     from PostgREST even with correct RLS policies.

-- ------------------------------------------------------------------
-- profiles: one row per auth user.
-- ------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  city text,
  created_at timestamptz not null default now()
);

-- ------------------------------------------------------------------
-- mood_logs: one mood per user per calendar day.
-- ------------------------------------------------------------------
create table if not exists public.mood_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  mood text not null check (
    mood in ('khush', 'udaas', 'ghussa', 'thakaHua', 'pareshan', 'purSukoon')
  ),
  note text,
  log_date date not null,
  created_at timestamptz not null default now(),
  unique (user_id, log_date)
);

-- ------------------------------------------------------------------
-- Row Level Security: on, with own-rows-only policies.
-- ------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.mood_logs enable row level security;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'profiles'
      and policyname = 'Users can view their own profile'
  ) then
    create policy "Users can view their own profile"
      on public.profiles for select
      using (auth.uid() = id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'profiles'
      and policyname = 'Users can insert their own profile'
  ) then
    create policy "Users can insert their own profile"
      on public.profiles for insert
      with check (auth.uid() = id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'profiles'
      and policyname = 'Users can update their own profile'
  ) then
    create policy "Users can update their own profile"
      on public.profiles for update
      using (auth.uid() = id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'mood_logs'
      and policyname = 'Users can view their own mood logs'
  ) then
    create policy "Users can view their own mood logs"
      on public.mood_logs for select
      using (auth.uid() = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'mood_logs'
      and policyname = 'Users can insert their own mood logs'
  ) then
    create policy "Users can insert their own mood logs"
      on public.mood_logs for insert
      with check (auth.uid() = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'mood_logs'
      and policyname = 'Users can update their own mood logs'
  ) then
    create policy "Users can update their own mood logs"
      on public.mood_logs for update
      using (auth.uid() = user_id);
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'mood_logs'
      and policyname = 'Users can delete their own mood logs'
  ) then
    create policy "Users can delete their own mood logs"
      on public.mood_logs for delete
      using (auth.uid() = user_id);
  end if;
end $$;

-- ------------------------------------------------------------------
-- Explicit Data API grants (REQUIRED since the 30 Oct 2026 policy
-- change — new tables get no PostgREST access without these).
-- ------------------------------------------------------------------
grant select on public.profiles to anon;
grant select, insert, update, delete
  on public.profiles to authenticated, service_role;

grant select on public.mood_logs to anon;
grant select, insert, update, delete
  on public.mood_logs to authenticated, service_role;

-- ------------------------------------------------------------------
-- Auto-create a profile row when a user signs up.
-- ------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, new.raw_user_meta_data ->> 'display_name')
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
