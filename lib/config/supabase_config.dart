/// Supabase project configuration (v4.6 — Auth + Database).
///
/// The values below are the project's **publishable (anon) key** and
/// project URL. The publishable key is public by design — Supabase
/// issues it to be embedded in client apps, and Row Level Security
/// (see `supabase/migrations/001_auth_profiles_mood_logs.sql`) is
/// what actually protects user data. Anyone can see this key, but
/// without a signed-in session they can only read what the RLS
/// policies allow (nothing, for the user tables).
///
/// NEVER put the `service_role` key here (or anywhere in the repo).
/// It bypasses Row Level Security entirely and must only ever live
/// in a trusted server environment. If it is ever leaked, rotate it
/// immediately in the Supabase dashboard (Settings → API).
abstract final class SupabaseConfig {
  /// Project URL, from the Supabase dashboard (Settings → API →
  /// Project URL). Project switched 10 Dec 2026.
  static const String url =
      'https://ckgxjzgkiqzqrbmlwfsg.supabase.co';

  /// Publishable (anon) key, from the Supabase dashboard
  /// (Settings → API → Publishable key). Public by design — see
  /// the note above. RLS does the protecting, not this key.
  static const String anonKey =
      'sb_publishable_g_rKPFZ5L5LmQ7_E4dYabQ_OYMXJRKb';

  /// Custom URL scheme the app listens on for auth callbacks
  /// (password-reset links). Registered in
  /// `android/app/src/main/AndroidManifest.xml` and
  /// `ios/Runner/Info.plist`. supabase_flutter observes incoming
  /// links on this scheme and exchanges the code for a session
  /// automatically — no app-side link handling is needed.
  ///
  /// The same URL must be added in the Supabase dashboard
  /// (Authentication → URL Configuration → Redirect URLs), or the
  /// reset email's link will not be allowed to return to the app.
  static const String passwordResetRedirect = 'moodweather://reset-password';
}
