import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';

/// Supabase client setup (v4.6).
///
/// [initialize] connects to the project in [SupabaseConfig] and
/// restores any persisted session, so a signed-in user stays signed
/// in across app restarts. It NEVER throws: when there is no
/// network, the project is misconfigured, or the platform storage
/// is unavailable, it returns `false` and the app keeps working in
/// local/guest mode (Hive mood log, onboarding, weather — all
/// exactly as before). Callers check [isAvailable] before touching
/// [client].
abstract final class SupabaseService {
  static bool _initialized = false;

  /// True once [initialize] has succeeded. False before that, and
  /// false forever when init failed (guest mode).
  static bool get isAvailable => _initialized;

  /// Connects to Supabase. Safe to call more than once — the second
  /// call is a no-op that returns the cached result. Returns false
  /// (never throws) when init fails for any reason.
  static Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
      );
      _initialized = true;
      return true;
    } catch (_) {
      // No network, bad config, or platform storage unavailable:
      // the app runs in guest mode instead of crashing on startup.
      return false;
    }
  }

  /// The shared client. Only valid when [isAvailable] is true —
  /// accessing `Supabase.instance.client` before a successful
  /// initialize throws.
  static SupabaseClient get client => Supabase.instance.client;
}
