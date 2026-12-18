-- =====================================================================
-- Mood Weather — profile pictures (v1.21.0)
--
-- HOW TO RUN (one time, like 001 and 002):
--   Supabase dashboard -> your project -> SQL Editor -> New query
--   -> paste this whole file -> Run.
--   Expected result: "Success. No rows returned".
-- Safe to re-run: every step is idempotent.
--
-- What this does:
--   * Creates a PUBLIC Storage bucket named `avatars`.
--     Profile pictures live at  avatars/<user-id>/avatar.<ext>
--     and profiles.avatar_url holds the public URL (the column
--     already exists from 002_friends_mood_status.sql).
--   * Anyone can READ pictures (public bucket + select policy) —
--     that is what lets friends see each other's photo.
--   * A signed-in user can INSERT / UPDATE / DELETE only inside
--     their own folder: the first path segment must equal their
--     auth.uid(). Nobody can overwrite or delete another user's
--     picture.
-- Until this file is run, the app still works — only choosing a
-- profile picture shows a friendly "run 003 SQL" message.
-- =====================================================================

-- -------------------------------------------------------------------
-- Bucket (public read, 5 MB limit, images only)
-- -------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars',
  'avatars',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- -------------------------------------------------------------------
-- storage.objects policies for the avatars bucket
-- -------------------------------------------------------------------

-- Public read: profile pictures are meant to be seen by friends.
drop policy if exists "avatars public read" on storage.objects;
create policy "avatars public read"
  on storage.objects
  for select
  using (bucket_id = 'avatars');

-- Upload: signed-in users, only into their own <uid>/ folder.
drop policy if exists "avatars owner insert" on storage.objects;
create policy "avatars owner insert"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Replace (upsert updates the existing object): own folder only.
drop policy if exists "avatars owner update" on storage.objects;
create policy "avatars owner update"
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Remove photo: own folder only.
drop policy if exists "avatars owner delete" on storage.objects;
create policy "avatars owner delete"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- -------------------------------------------------------------------
-- Grants (explicit, per Supabase's post-2026-10-30 policy for new
-- objects; storage.objects itself is managed by Supabase, these
-- grants only make the intended access explicit and harmless if
-- already present).
-- -------------------------------------------------------------------
grant select on storage.objects to anon, authenticated;
grant insert, update, delete on storage.objects to authenticated;
