import 'package:hive/hive.dart';

import '../models/mood.dart';

/// One day in the mood log: the calendar date (local midnight) and
/// the mood logged that day, or null when nothing was logged.
class MoodLogDay {
  const MoodLogDay({required this.date, required this.mood});

  final DateTime date;
  final Mood? mood;
}

/// Daily mood log, persisted locally with Hive.
///
/// One entry per calendar day: the mood the user picked. Picking a
/// different mood later the same day replaces the entry. Keys are
/// `yyyy-MM-dd` date strings, values are the stable [Mood.id]. No
/// TypeAdapter is needed — everything stored is a plain String.
///
/// Hive must be initialized (e.g. `Hive.initFlutter()`) before
/// [open] is called; see `main.dart`.
class MoodLogService {
  MoodLogService(this._box);

  final Box<String> _box;

  static const String boxName = 'mood_log';

  static Future<MoodLogService> open() async {
    return MoodLogService(await Hive.openBox<String>(boxName));
  }

  /// `yyyy-MM-dd` key for a date. The time of day is ignored, so
  /// any [DateTime] on the same calendar day maps to the same key.
  static String dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// The local-midnight [DateTime] for a date's calendar day.
  static DateTime dayOf(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Logs [mood] for [on] (today by default). Replaces any entry
  /// already stored for that calendar day.
  Future<void> logMood(Mood mood, {DateTime? on}) async {
    await _box.put(dateKey(on ?? DateTime.now()), mood.id);
  }

  /// The mood logged for a calendar day, or null when nothing was
  /// logged. A stored id that no longer matches a [Mood] (e.g. from
  /// an older app version) reads as null, never a crash.
  Mood? moodForDay(DateTime date) {
    final id = _box.get(dateKey(date));
    if (id == null) return null;
    try {
      return Mood.values.byName(id);
    } catch (_) {
      return null;
    }
  }

  /// The last [count] calendar days ending on [ending] (today by
  /// default), oldest first. Days with no entry carry a null mood —
  /// they are shown empty, never faked.
  List<MoodLogDay> lastDays(int count, {DateTime? ending}) {
    final end = dayOf(ending ?? DateTime.now());
    return List<MoodLogDay>.generate(count, (i) {
      final day = end.subtract(Duration(days: count - 1 - i));
      return MoodLogDay(date: day, mood: moodForDay(day));
    });
  }

  /// Every logged entry, newest first (v2 Log page). Keys are
  /// `yyyy-MM-dd` strings, so they sort as dates.
  List<MoodLogDay> allEntries() {
    final List<String> keys =
        _box.keys.map((dynamic k) => k.toString()).toList()..sort();
    final List<MoodLogDay> entries = <MoodLogDay>[];
    for (final key in keys.reversed) {
      final DateTime? date = DateTime.tryParse(key);
      if (date == null) continue;
      final Mood? mood = moodForDay(date);
      if (mood != null) {
        entries.add(MoodLogDay(date: date, mood: mood));
      }
    }
    return entries;
  }

  /// Removes every entry. Used by tests; there is no user-facing
  /// clear action.
  Future<void> clear() => _box.clear();

  Future<void> close() => _box.close();
}
