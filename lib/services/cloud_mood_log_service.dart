import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/mood.dart';
import 'mood_log_service.dart';

/// Cloud storage contract for mood logs. [SupabaseMoodLogCloudStore]
/// is the real one; tests use a fake. [CloudMoodLogService] only
/// ever talks to this interface, so no test touches the live
/// Supabase project.
abstract class MoodLogCloudStore {
  /// Inserts or replaces the mood for one calendar day. The
  /// (user_id, log_date) pair is unique in the database, so a
  /// second log on the same day replaces the first — exactly like
  /// the local Hive log.
  Future<void> upsertLog({
    required String userId,
    required String moodId,
    required String dateKey,
  });

  /// All cloud entries for a user: `yyyy-MM-dd` date key → mood id.
  Future<Map<String, String>> fetchLogs(String userId);
}

/// Real store over the `mood_logs` table (see
/// `supabase/migrations/001_auth_profiles_mood_logs.sql`). Row Level
/// Security guarantees a user can only ever read or write their own
/// rows, and the explicit GRANTs in the migration make the table
/// reachable through PostgREST at all.
class SupabaseMoodLogCloudStore implements MoodLogCloudStore {
  SupabaseMoodLogCloudStore(this._client);

  final SupabaseClient _client;

  @override
  Future<void> upsertLog({
    required String userId,
    required String moodId,
    required String dateKey,
  }) async {
    await _client.from('mood_logs').upsert(
      <String, dynamic>{
        'user_id': userId,
        'mood': moodId,
        'log_date': dateKey,
      },
      onConflict: 'user_id,log_date',
    );
  }

  @override
  Future<Map<String, String>> fetchLogs(String userId) async {
    final List<dynamic> rows = await _client
        .from('mood_logs')
        .select('mood, log_date')
        .eq('user_id', userId);
    final Map<String, String> out = <String, String>{};
    for (final dynamic row in rows) {
      final Map<String, dynamic> m = row as Map<String, dynamic>;
      final String? mood = m['mood'] as String?;
      final String? date = m['log_date'] as String?;
      if (mood != null && date != null) out[date] = mood;
    }
    return out;
  }
}

/// Mood-log cloud sync (v4.6) — deliberately simple and robust.
///
/// * Signed in: every mood pick saves locally (Hive, as today) AND
///   to Supabase, fire-and-forget — a cloud failure never blocks
///   the mood change or the local log.
/// * Signed out: only the local Hive log is used, exactly as today.
/// * On sign-in, [syncDown] pulls the cloud entries into Hive for
///   days that have no local entry, so a user's history follows
///   them to a new phone without ever overwriting what is already
///   on this device.
///
/// There is no background sync engine and no conflict resolution
/// beyond "one entry per day, latest pick wins" — the same rule the
/// local log already uses.
class CloudMoodLogService {
  CloudMoodLogService(this._store);

  final MoodLogCloudStore _store;

  Future<void> saveMood({
    required String userId,
    required Mood mood,
    DateTime? on,
  }) async {
    await _store.upsertLog(
      userId: userId,
      moodId: mood.id,
      dateKey: MoodLogService.dateKey(on ?? DateTime.now()),
    );
  }

  /// Pulls the user's cloud entries into [local] for days with no
  /// local entry. Returns how many days were filled in. Throws on
  /// a network/database failure — callers catch it and carry on
  /// with the local log.
  Future<int> syncDown(MoodLogService local, String userId) async {
    final Map<String, String> cloud = await _store.fetchLogs(userId);
    int added = 0;
    for (final MapEntry<String, String> entry in cloud.entries) {
      final DateTime? date = DateTime.tryParse(entry.key);
      if (date == null) continue;
      if (local.moodForDay(date) != null) continue;
      final Mood? mood = _moodFromId(entry.value);
      if (mood == null) continue;
      await local.logMood(mood, on: date);
      added++;
    }
    return added;
  }

  /// A stored id that no longer matches a [Mood] reads as null,
  /// never a crash — same rule as the local log.
  static Mood? _moodFromId(String id) {
    try {
      return Mood.values.byName(id);
    } catch (_) {
      return null;
    }
  }
}
