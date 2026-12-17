-- Mood Weather App — Friends + online mood status (v1.20.0)
-- ============================================================
-- HOW TO RUN THIS (one time, in the Supabase dashboard):
--   1. Open https://supabase.com/dashboard → your project
--      (ckgxjzgkiqzqrbmlwfsg) → SQL Editor → New query.
--   2. Paste this whole file and press Run. It is safe to run
--      twice — statements are idempotent where practical.
--   3. Check the "Results" pane says "Success. No rows returned".
--   4. Verify in Table Editor that `friendships`,
--      `notifications` and `device_tokens` exist, and that
--      `profiles` has the new username / current_mood columns.
--
-- WHAT IT ADDS:
--   * profiles: username, avatar, current mood + note, mood
--     visibility (friends / everyone / nobody), last seen,
--     and a notify-me toggle.
--   * friendships: friend requests, accepted friends, blocks.
--     One row per pair of users, whichever direction it started.
--   * notifications: friend requests, acceptances and friends'
--     mood changes. Rows are created ONLY by the triggers below
--     (security definer), so nobody can forge a notification
--     for someone else.
--   * device_tokens: ready for future push notifications
--     (Firebase). Table only for now — no app code writes to it
--     yet, and no Firebase dependency is added to the app.
--   * search_profiles() / get_my_friendships() / block_user():
--     safe helper functions. Search finds people by username
--     WITHOUT leaking a hidden mood: mood fields come back
--     only when the owner's visibility allows this viewer.
--
-- SECURITY:
--   * Row Level Security is ON for every table.
--   * Explicit GRANTs are included — since 30 Oct 2026 Supabase
--     no longer auto-grants Data API access to new tables.
--     New tables grant to `authenticated` only, never `anon`.

-- ------------------------------------------------------------------
-- profiles: friends / mood-status columns.
-- ------------------------------------------------------------------
alter table public.profiles
  add column if not exists username text,
  add column if not exists avatar_url text,
  add column if not exists current_mood text,
  add column if not exists mood_note text,
  add column if not exists mood_updated_at timestamptz,
  add column if not exists mood_visibility text not null default 'friends',
  add column if not exists last_seen_at timestamptz,
  add column if not exists notify_mood_changes boolean not null default true;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_username_format'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_username_format
      check (username is null or username ~ '^[a-z0-9_]{3,20}$');
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_current_mood_check'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_current_mood_check
      check (current_mood is null or current_mood in
        ('khush', 'udaas', 'ghussa', 'thakaHua', 'pareshan', 'purSukoon'));
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_mood_visibility_check'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_mood_visibility_check
      check (mood_visibility in ('friends', 'everyone', 'nobody'));
  end if;
end $$;

-- Usernames are unique, case-insensitively (the app stores them
-- lowercase; this index also stops manual mixed-case duplicates).
create unique index if not exists profiles_username_unique
  on public.profiles (lower(username))
  where username is not null;

-- ------------------------------------------------------------------
-- friendships: one row per pair, any direction.
-- ------------------------------------------------------------------
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references auth.users (id) on delete cascade,
  addressee_id uuid not null references auth.users (id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'blocked')),
  blocked_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (requester_id <> addressee_id)
);

-- No duplicate pair in either direction: A->B blocks B->A too.
create unique index if not exists friendships_pair_unique
  on public.friendships (
    least(requester_id, addressee_id),
    greatest(requester_id, addressee_id)
  );

create index if not exists friendships_requester_idx
  on public.friendships (requester_id, status);
create index if not exists friendships_addressee_idx
  on public.friendships (addressee_id, status);

-- ------------------------------------------------------------------
-- notifications: created by triggers only (see below).
-- ------------------------------------------------------------------
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  actor_id uuid references auth.users (id) on delete set null,
  type text not null
    check (type in ('friend_request', 'friend_accepted', 'mood_changed')),
  title text not null,
  body text not null default '',
  payload jsonb not null default '{}'::jsonb,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_idx
  on public.notifications (user_id, is_read, created_at desc);

-- ------------------------------------------------------------------
-- device_tokens: future FCM push (table only for now).
-- ------------------------------------------------------------------
create table if not exists public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  token text not null,
  platform text not null default 'android',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, token)
);

-- ------------------------------------------------------------------
-- Helper: are these two users accepted friends?
-- Security definer so RLS policies can use it without recursion.
-- ------------------------------------------------------------------
create or replace function public.are_friends(a uuid, b uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester_id = a and f.addressee_id = b)
        or (f.requester_id = b and f.addressee_id = a))
  );
$$;

-- ------------------------------------------------------------------
-- Row Level Security.
-- ------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.notifications enable row level security;
alter table public.device_tokens enable row level security;

-- profiles: the own-row policies from 001 stay. Add read access
-- for people the owner allows to see their mood — this is also
-- what lets Realtime deliver friends' mood changes live.
-- ('nobody' and non-friend 'friends' rows stay invisible here;
-- username search goes through search_profiles() instead, which
-- masks the mood fields.)
drop policy if exists "Mood visible to allowed viewers" on public.profiles;
create policy "Mood visible to allowed viewers"
  on public.profiles for select
  to authenticated
  using (
    mood_visibility = 'everyone'
    or (mood_visibility = 'friends'
        and public.are_friends(auth.uid(), id))
  );

-- friendships: only the two parties see the row. The requester
-- creates a pending request; only the addressee can accept it;
-- either party can delete (cancel / decline / remove friend),
-- but a blocked row can only be deleted by the blocker
-- (unblock) — the blocked person cannot clear their own block.
-- Blocking itself goes through block_user() below.
drop policy if exists "Parties can view friendship" on public.friendships;
create policy "Parties can view friendship"
  on public.friendships for select
  to authenticated
  using (auth.uid() in (requester_id, addressee_id));

drop policy if exists "Send friend request" on public.friendships;
create policy "Send friend request"
  on public.friendships for insert
  to authenticated
  with check (
    auth.uid() = requester_id
    and status = 'pending'
    and blocked_by is null
  );

drop policy if exists "Addressee can accept request" on public.friendships;
create policy "Addressee can accept request"
  on public.friendships for update
  to authenticated
  using (auth.uid() = addressee_id and status = 'pending')
  with check (
    auth.uid() = addressee_id
    and status = 'accepted'
    and blocked_by is null
  );

drop policy if exists "Remove friendship" on public.friendships;
create policy "Remove friendship"
  on public.friendships for delete
  to authenticated
  using (
    (auth.uid() in (requester_id, addressee_id) and status <> 'blocked')
    or auth.uid() = blocked_by
  );

-- notifications: recipient reads / marks read / deletes own.
-- No insert policy on purpose: only the triggers create rows.
drop policy if exists "View own notifications" on public.notifications;
create policy "View own notifications"
  on public.notifications for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "Update own notifications" on public.notifications;
create policy "Update own notifications"
  on public.notifications for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Delete own notifications" on public.notifications;
create policy "Delete own notifications"
  on public.notifications for delete
  to authenticated
  using (auth.uid() = user_id);

-- device_tokens: own rows only.
drop policy if exists "Own device tokens" on public.device_tokens;
create policy "Own device tokens"
  on public.device_tokens for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- ------------------------------------------------------------------
-- Explicit Data API grants (authenticated only — no anon).
-- ------------------------------------------------------------------
grant select, insert, update, delete
  on public.friendships to authenticated, service_role;
grant select, update, delete
  on public.notifications to authenticated, service_role;
grant select, insert, update, delete
  on public.device_tokens to authenticated, service_role;
-- profiles grants already exist from 001; restate for safety.
grant select, insert, update, delete
  on public.profiles to authenticated, service_role;

-- ------------------------------------------------------------------
-- Search people by username / display name. Security definer so
-- 'nobody' / non-friend users are still findable, but their mood
-- fields are masked unless visibility allows this viewer.
-- Blocked pairs (either direction) never appear.
-- ------------------------------------------------------------------
create or replace function public.search_profiles(search_query text)
returns table (
  id uuid,
  username text,
  display_name text,
  avatar_url text,
  current_mood text,
  mood_note text,
  mood_updated_at timestamptz,
  last_seen_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    p.id,
    p.username,
    p.display_name,
    p.avatar_url,
    case when p.mood_visibility = 'everyone'
           or (p.mood_visibility = 'friends'
               and public.are_friends(auth.uid(), p.id))
         then p.current_mood end,
    case when p.mood_visibility = 'everyone'
           or (p.mood_visibility = 'friends'
               and public.are_friends(auth.uid(), p.id))
         then p.mood_note end,
    case when p.mood_visibility = 'everyone'
           or (p.mood_visibility = 'friends'
               and public.are_friends(auth.uid(), p.id))
         then p.mood_updated_at end,
    case when p.mood_visibility = 'everyone'
           or (p.mood_visibility = 'friends'
               and public.are_friends(auth.uid(), p.id))
         then p.last_seen_at end
  from public.profiles p
  where auth.uid() is not null
    and p.id <> auth.uid()
    and p.username is not null
    and (p.username ilike '%' || lower(trim(search_query)) || '%'
         or coalesce(p.display_name, '') ilike
            '%' || trim(search_query) || '%')
    and not exists (
      select 1 from public.friendships f
      where f.status = 'blocked'
        and ((f.requester_id = auth.uid() and f.addressee_id = p.id)
          or (f.requester_id = p.id and f.addressee_id = auth.uid()))
    )
  order by p.username
  limit 20;
$$;

-- ------------------------------------------------------------------
-- All my friendships with the other person's public basics.
-- Mood fields are included only for accepted friends whose
-- visibility allows me to see them.
-- ------------------------------------------------------------------
create or replace function public.get_my_friendships()
returns table (
  friendship_id uuid,
  status text,
  requester_id uuid,
  addressee_id uuid,
  blocked_by uuid,
  other_id uuid,
  other_username text,
  other_display_name text,
  other_avatar_url text,
  other_current_mood text,
  other_mood_note text,
  other_mood_updated_at timestamptz,
  other_last_seen_at timestamptz,
  friendship_created_at timestamptz,
  friendship_updated_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    f.id,
    f.status,
    f.requester_id,
    f.addressee_id,
    f.blocked_by,
    p.id,
    p.username,
    p.display_name,
    p.avatar_url,
    case when f.status = 'accepted'
          and p.mood_visibility in ('friends', 'everyone')
         then p.current_mood end,
    case when f.status = 'accepted'
          and p.mood_visibility in ('friends', 'everyone')
         then p.mood_note end,
    case when f.status = 'accepted'
          and p.mood_visibility in ('friends', 'everyone')
         then p.mood_updated_at end,
    case when f.status = 'accepted'
          and p.mood_visibility in ('friends', 'everyone')
         then p.last_seen_at end,
    f.created_at,
    f.updated_at
  from public.friendships f
  join public.profiles p
    on p.id = case when f.requester_id = auth.uid()
                   then f.addressee_id else f.requester_id end
  where auth.uid() in (f.requester_id, f.addressee_id)
  order by f.updated_at desc;
$$;

-- ------------------------------------------------------------------
-- Block a user (creates or converts the pair row). Security
-- definer because the plain update policy only allows accepting.
-- ------------------------------------------------------------------
create or replace function public.block_user(other_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or other_user_id is null
     or other_user_id = auth.uid() then
    raise exception 'Invalid block request';
  end if;

  insert into public.friendships
    (requester_id, addressee_id, status, blocked_by)
  values (auth.uid(), other_user_id, 'blocked', auth.uid())
  on conflict (least(requester_id, addressee_id),
               greatest(requester_id, addressee_id))
  do update set status = 'blocked',
                blocked_by = auth.uid(),
                updated_at = now();
end;
$$;

revoke all on function public.search_profiles(text) from public, anon;
revoke all on function public.get_my_friendships() from public, anon;
revoke all on function public.block_user(uuid) from public, anon;
revoke all on function public.are_friends(uuid, uuid) from public, anon;
grant execute on function public.search_profiles(text)
  to authenticated, service_role;
grant execute on function public.get_my_friendships()
  to authenticated, service_role;
grant execute on function public.block_user(uuid)
  to authenticated, service_role;
grant execute on function public.are_friends(uuid, uuid)
  to authenticated, service_role;

-- ------------------------------------------------------------------
-- Notification triggers.
-- ------------------------------------------------------------------
create or replace function public.notify_friendship_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  actor_name text;
begin
  if tg_op = 'INSERT' and new.status = 'pending' then
    select coalesce(nullif(display_name, ''), username, 'Someone')
      into actor_name
      from public.profiles where id = new.requester_id;
    insert into public.notifications
      (user_id, actor_id, type, title, body, payload)
    values (
      new.addressee_id, new.requester_id, 'friend_request',
      'New friend request',
      coalesce(actor_name, 'Someone') || ' wants to be your friend.',
      jsonb_build_object('friendship_id', new.id)
    );
  elsif tg_op = 'UPDATE'
        and old.status = 'pending' and new.status = 'accepted' then
    select coalesce(nullif(display_name, ''), username, 'Someone')
      into actor_name
      from public.profiles where id = new.addressee_id;
    insert into public.notifications
      (user_id, actor_id, type, title, body, payload)
    values (
      new.requester_id, new.addressee_id, 'friend_accepted',
      'Friend request accepted',
      coalesce(actor_name, 'Someone') || ' accepted your friend request.',
      jsonb_build_object('friendship_id', new.id)
    );
  end if;

  if tg_op = 'UPDATE' then
    new.updated_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists on_friendship_change on public.friendships;
create trigger on_friendship_change
  before insert or update on public.friendships
  for each row execute function public.notify_friendship_change();

create or replace function public.notify_mood_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  actor_name text;
  mood_label text;
begin
  -- Only a real mood change notifies (note-only edits and
  -- last_seen heartbeats stay silent), and only when friends
  -- are allowed to see this mood.
  if new.current_mood is null
     or new.current_mood is not distinct from old.current_mood
     or new.mood_visibility = 'nobody' then
    return new;
  end if;

  actor_name := coalesce(nullif(new.display_name, ''), new.username,
                         'Your friend');
  mood_label := case new.current_mood
    when 'khush' then 'Khush (Happy)'
    when 'udaas' then 'Udaas (Sad)'
    when 'ghussa' then 'Ghussa (Angry)'
    when 'thakaHua' then 'Thaka Hua (Tired)'
    when 'pareshan' then 'Pareshan (Worried)'
    when 'purSukoon' then 'Pur-Sukoon (Calm)'
    else new.current_mood
  end;

  insert into public.notifications
    (user_id, actor_id, type, title, body, payload)
  select
    friend.id,
    new.id,
    'mood_changed',
    actor_name || ' is feeling ' || mood_label,
    coalesce(nullif(new.mood_note, ''),
             'Open Mood Weather to see their sky.'),
    jsonb_build_object(
      'mood', new.current_mood,
      'mood_note', new.mood_note,
      'username', new.username
    )
  from public.friendships f
  join public.profiles friend
    on friend.id = case when f.requester_id = new.id
                        then f.addressee_id else f.requester_id end
  where f.status = 'accepted'
    and new.id in (f.requester_id, f.addressee_id)
    and friend.notify_mood_changes = true;

  return new;
end;
$$;

drop trigger if exists on_profile_mood_change on public.profiles;
create trigger on_profile_mood_change
  after update of current_mood on public.profiles
  for each row execute function public.notify_mood_change();

-- ------------------------------------------------------------------
-- Realtime: live notifications, friendship changes and friends'
-- mood updates while the app is open. Guarded so re-running
-- this file does not error.
-- ------------------------------------------------------------------
alter table public.notifications replica identity full;
alter table public.friendships replica identity full;
alter table public.profiles replica identity full;

do $$
declare
  t text;
begin
  foreach t in array array['notifications', 'friendships', 'profiles']
  loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = t
    ) then
      execute format(
        'alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
