import 'dart:convert';

import 'package:hive/hive.dart';

import '../models/mood.dart';
import 'weather_service.dart';

/// One day in the mood log: the calendar date (local midnight) and
/// the mood logged that day, or null when nothing was logged.
class MoodLogDay {
  const MoodLogDay({required this.date, required this.mood});

  final DateTime date;
  final Mood? mood;
}

/// One rich mood-log entry (v1.1): a single moment, not just a day.
///
/// Stored JSON-encoded in the `mood_entries` Hive box (no
/// TypeAdapter needed). The old `mood_log` day→mood box is kept as
/// the day index and stays in sync (see [MoodLogService]), so the
/// Home week card, the Report page and the cloud sync keep working
/// untouched.
class MoodLogEntry {
  MoodLogEntry({
    required this.id,
    required this.mood,
    required this.timestamp,
    this.intensity,
    this.tags = const <String>[],
    this.note = '',
    this.weatherCondition,
    this.temperatureC,
    this.humidity,
    this.windKmh,
    this.city,
    this.isDay,
    this.isSample = false,
    this.isAuto = false,
    // v1.6.0 — private voice note, local file only (never synced).
    // Null on old entries: they simply have no note, no migration.
    this.voiceNotePath,
    this.voiceNoteDurationSec,
  });

  /// Creates a new entry with a fresh unique id.
  factory MoodLogEntry.create({
    required Mood mood,
    DateTime? timestamp,
    int? intensity,
    List<String> tags = const <String>[],
    String note = '',
    WeatherCondition? weatherCondition,
    double? temperatureC,
    int? humidity,
    double? windKmh,
    String? city,
    bool? isDay,
    bool isSample = false,
    bool isAuto = false,
    String? voiceNotePath,
    int? voiceNoteDurationSec,
  }) {
    return MoodLogEntry(
      id: 'entry-${DateTime.now().microsecondsSinceEpoch}',
      mood: mood,
      timestamp: timestamp ?? DateTime.now(),
      intensity: intensity,
      tags: List<String>.from(tags),
      note: note,
      weatherCondition: weatherCondition,
      temperatureC: temperatureC,
      humidity: humidity,
      windKmh: windKmh,
      city: city,
      isDay: isDay,
      isSample: isSample,
      isAuto: isAuto,
      voiceNotePath: voiceNotePath,
      voiceNoteDurationSec: voiceNoteDurationSec,
    );
  }

  /// Builds an entry from a live weather snapshot. The snapshot is
  /// only used when it is live — callers pass null otherwise, and
  /// no weather is ever faked.
  factory MoodLogEntry.fromSnapshot({
    required String id,
    required Mood mood,
    required DateTime timestamp,
    WeatherSnapshot? snapshot,
    bool isAuto = false,
  }) {
    final bool live = snapshot != null && snapshot.isLive;
    final WeatherSnapshot? snap = live ? snapshot : null;
    return MoodLogEntry(
      id: id,
      mood: mood,
      timestamp: timestamp,
      weatherCondition: snap?.condition,
      temperatureC: snap?.temperatureC,
      humidity: snap?.humidity,
      windKmh: snap?.windKmh,
      city: snap?.city,
      isDay: snap?.isDay,
      isAuto: isAuto,
    );
  }

  /// The 9 fixed context / activity tags the entry sheet offers.
  static const List<String> fixedTags = <String>[
    'Work',
    'Family',
    'Sleep',
    'Outdoors',
    'Travel',
    'Health',
    'Overthinking',
    'Peaceful',
    'Social',
  ];

  /// "Mild" (1–3), "Moderate" (4–7), "Intense" (8–10).
  static String intensityLabel(int value) {
    if (value <= 3) return 'Mild';
    if (value <= 7) return 'Moderate';
    return 'Intense';
  }

  String get intensityLabelText =>
      intensity == null ? '' : intensityLabel(intensity!);

  final String id;
  final Mood mood;
  final DateTime timestamp;
  final int? intensity;
  final List<String> tags;
  final String note;
  final WeatherCondition? weatherCondition;
  final double? temperatureC;
  final int? humidity;
  final double? windKmh;
  final String? city;
  final bool? isDay;
  final bool isSample;
  final bool isAuto;

  /// v1.6.0 — local voice-note file path, or null when the entry
  /// has no note. Local-only by design: the cloud sync only ever
  /// sends a day → mood id, so this path can never leave the
  /// device. Old entries simply have null here.
  final String? voiceNotePath;

  /// Length of the voice note in whole seconds (v1.6.0).
  final int? voiceNoteDurationSec;

  bool get hasWeather => weatherCondition != null;

  /// True when the entry has a voice note attached.
  bool get hasVoiceNote =>
      voiceNotePath != null && voiceNotePath!.isNotEmpty;

  MoodLogEntry copyWith({
    String? id,
    Mood? mood,
    DateTime? timestamp,
    int? intensity,
    bool clearIntensity = false,
    List<String>? tags,
    String? note,
    WeatherCondition? weatherCondition,
    bool clearWeather = false,
    double? temperatureC,
    int? humidity,
    double? windKmh,
    String? city,
    bool? isDay,
    bool? isSample,
    bool? isAuto,
    String? voiceNotePath,
    bool clearVoiceNote = false,
    int? voiceNoteDurationSec,
  }) {
    return MoodLogEntry(
      id: id ?? this.id,
      mood: mood ?? this.mood,
      timestamp: timestamp ?? this.timestamp,
      intensity: clearIntensity ? null : (intensity ?? this.intensity),
      tags: tags ?? List<String>.from(this.tags),
      note: note ?? this.note,
      weatherCondition:
          clearWeather ? null : (weatherCondition ?? this.weatherCondition),
      temperatureC:
          clearWeather ? null : (temperatureC ?? this.temperatureC),
      humidity: clearWeather ? null : (humidity ?? this.humidity),
      windKmh: clearWeather ? null : (windKmh ?? this.windKmh),
      city: clearWeather ? null : (city ?? this.city),
      isDay: clearWeather ? null : (isDay ?? this.isDay),
      isSample: isSample ?? this.isSample,
      isAuto: isAuto ?? this.isAuto,
      voiceNotePath: clearVoiceNote
          ? null
          : (voiceNotePath ?? this.voiceNotePath),
      voiceNoteDurationSec: clearVoiceNote
          ? null
          : (voiceNoteDurationSec ?? this.voiceNoteDurationSec),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'mood': mood.id,
        'ts': timestamp.toIso8601String(),
        'intensity': intensity,
        'tags': tags,
        'note': note,
        'cond': weatherCondition?.name,
        'tempC': temperatureC,
        'hum': humidity,
        'wind': windKmh,
        'city': city,
        'isDay': isDay,
        'sample': isSample,
        'auto': isAuto,
        // v1.6.0 — voice note path + length. The FILE stays local;
        // only the path is stored, and the cloud sync never reads
        // this JSON at all (it sends day → mood id only).
        'voice': voiceNotePath,
        'voiceSec': voiceNoteDurationSec,
      };

  static MoodLogEntry? fromJson(Map<String, dynamic> json) {
    try {
      final Mood mood = Mood.values.byName(json['mood'] as String);
      final DateTime ts =
          DateTime.parse(json['ts'] as String? ?? '');
      WeatherCondition? cond;
      final String? condName = json['cond'] as String?;
      if (condName != null) {
        try {
          cond = WeatherCondition.values.byName(condName);
        } catch (_) {
          cond = null;
        }
      }
      return MoodLogEntry(
        id: (json['id'] as String?) ?? 'entry-${ts.millisecondsSinceEpoch}',
        mood: mood,
        timestamp: ts,
        intensity: (json['intensity'] as num?)?.toInt(),
        tags: (json['tags'] as List<dynamic>?)
                ?.map((dynamic t) => t.toString())
                .toList() ??
            <String>[],
        note: (json['note'] as String?) ?? '',
        weatherCondition: cond,
        temperatureC: (json['tempC'] as num?)?.toDouble(),
        humidity: (json['hum'] as num?)?.toInt(),
        windKmh: (json['wind'] as num?)?.toDouble(),
        city: json['city'] as String?,
        isDay: json['isDay'] as bool?,
        isSample: (json['sample'] as bool?) ?? false,
        isAuto: (json['auto'] as bool?) ?? false,
        voiceNotePath: json['voice'] as String?,
        voiceNoteDurationSec:
            (json['voiceSec'] as num?)?.toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Daily mood log, persisted locally with Hive (v1.1 — rich entries).
///
/// Two boxes:
/// * `mood_log` (`Box<String>`, as before): the day→mood index, one
///   entry per calendar day (`yyyy-MM-dd` → [Mood.id]). Every rich
///   write/delete recomputes the day's mood (latest entry by
///   timestamp), so [lastDays], [allEntries], [WeeklyReport] and
///   [CloudMoodLogService] keep working untouched.
/// * `mood_entries` (`Box<String>`, new): the rich entries, one JSON
///   map per [MoodLogEntry], keyed by entry id.
///
/// Migration (once, in [open]): each pre-v1.1 day entry becomes one
/// rich entry (that day at 12:00 local, auto, no intensity / tags /
/// note / weather). Fresh installs (both boxes empty) get ~16
/// realistic sample entries over the last 30 days, local-only —
/// samples are never sent to Supabase (cloud saves happen only
/// from AppShell on real taps/adds).
///
/// Hive must be initialized (e.g. `Hive.initFlutter()`) before
/// [open] is called; see `main.dart`.
class MoodLogService {
  MoodLogService(this._box, [Box<String>? entriesBox])
      : _entriesBox = entriesBox ??
            (Hive.isBoxOpen(entriesBoxName)
                ? Hive.box<String>(entriesBoxName)
                : null);

  final Box<String> _box;
  final Box<String>? _entriesBox;

  // v1.15.0 Log performance: rich entries are decoded/sorted once
  // and cached in the service (not only in LogScreen, because Home
  // auto-logging can write while Log is hidden). Derived day maps,
  // streak days, sample presence and lowercase search text are
  // built in the same pass. Every rich-entry write invalidates the
  // cache before any day-index sync reads it back.
  List<MoodLogEntry>? _richEntriesCache;
  Map<String, List<MoodLogEntry>>? _entriesByDayCache;
  Map<String, List<Mood>>? _moodsByDayCache;
  Set<String>? _entryDaysCache;
  Map<String, ({String note, List<String> tags})>? _searchTextCache;
  bool _hasSamplesCache = false;

  void _invalidateRichCache() {
    _richEntriesCache = null;
    _entriesByDayCache = null;
    _moodsByDayCache = null;
    _entryDaysCache = null;
    _searchTextCache = null;
    _hasSamplesCache = false;
  }

  void _ensureRichCache() {
    if (_richEntriesCache != null) return;
    final Box<String>? entries = _entriesBox;
    final List<MoodLogEntry> out = <MoodLogEntry>[];
    if (entries != null) {
      for (final dynamic key in entries.keys) {
        final String k = key.toString();
        if (k.startsWith('__')) continue;
        final String? raw = entries.get(k);
        if (raw == null) continue;
        try {
          final MoodLogEntry? entry = MoodLogEntry.fromJson(
              jsonDecode(raw) as Map<String, dynamic>);
          if (entry != null) out.add(entry);
        } catch (_) {
          continue;
        }
      }
    }
    out.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    final Map<String, List<MoodLogEntry>> byDay =
        <String, List<MoodLogEntry>>{};
    final Map<String, List<Mood>> moodsByDay = <String, List<Mood>>{};
    final Map<String, ({String note, List<String> tags})> searchText =
        <String, ({String note, List<String> tags})>{};
    bool hasSamples = false;
    for (final MoodLogEntry entry in out) {
      final String day = dateKey(entry.timestamp);
      byDay.putIfAbsent(day, () => <MoodLogEntry>[]).add(entry);
      final List<Mood> moods = moodsByDay.putIfAbsent(day, () => <Mood>[]);
      if (!moods.contains(entry.mood)) moods.add(entry.mood);
      searchText[entry.id] = (
        note: entry.note.toLowerCase(),
        tags: entry.tags.map((String t) => t.toLowerCase()).toList(),
      );
      hasSamples = hasSamples || entry.isSample;
    }

    _richEntriesCache = List<MoodLogEntry>.unmodifiable(out);
    _entriesByDayCache = Map<String, List<MoodLogEntry>>.unmodifiable(
      byDay.map(
        (String day, List<MoodLogEntry> entriesForDay) =>
            MapEntry<String, List<MoodLogEntry>>(
          day,
          List<MoodLogEntry>.unmodifiable(entriesForDay),
        ),
      ),
    );
    _moodsByDayCache = Map<String, List<Mood>>.unmodifiable(
      moodsByDay.map(
        (String day, List<Mood> moods) => MapEntry<String, List<Mood>>(
          day,
          List<Mood>.unmodifiable(moods),
        ),
      ),
    );
    _entryDaysCache = Set<String>.unmodifiable(byDay.keys);
    _searchTextCache = searchText;
    _hasSamplesCache = hasSamples;
  }

  static const String boxName = 'mood_log';
  static const String entriesBoxName = 'mood_entries';

  static const String _migrationFlagKey = '__migrated_rich_v1';

  static Future<MoodLogService> open() async {
    final Box<String> box = await Hive.openBox<String>(boxName);
    final Box<String> entriesBox =
        await Hive.openBox<String>(entriesBoxName);
    final MoodLogService service = MoodLogService(box, entriesBox);
    final bool freshInstall = box.isEmpty && entriesBox.isEmpty;
    await service._migrateOnce();
    if (freshInstall) {
      await service.seedSamples();
    }
    return service;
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

  /// Id of the one auto entry per calendar day, created by a Home
  /// orb tap (see [logAutoMood]).
  static String autoEntryId(DateTime date) => 'auto-${dateKey(date)}';

  // ----- migration + seeding -----

  Future<void> _migrateOnce() async {
    final Box<String>? entries = _entriesBox;
    if (entries == null) return;
    if (entries.get(_migrationFlagKey) == '1') return;
    final List<String> keys =
        _box.keys.map((dynamic k) => k.toString()).toList()..sort();
    for (final String key in keys) {
      final DateTime? date = DateTime.tryParse(key);
      if (date == null) continue;
      final Mood? mood = moodForDay(date);
      if (mood == null) continue;
      final MoodLogEntry entry = MoodLogEntry(
        id: 'migrated-$key',
        mood: mood,
        timestamp: DateTime(date.year, date.month, date.day, 12),
        isAuto: true,
      );
      await entries.put(entry.id, jsonEncode(entry.toJson()));
    }
    _invalidateRichCache();
    await entries.put(_migrationFlagKey, '1');
  }

  /// Creates ~16 sensible sample entries spread over the last 30
  /// days. Local-only; every sample has `isSample: true`. Called
  /// from [open] only on a truly fresh install.
  Future<void> seedSamples() async {
    final Box<String>? entries = _entriesBox;
    if (entries == null) return;
    if (entries.keys.any((dynamic k) =>
        !k.toString().startsWith('__') &&
        entries.get(k.toString()) != null)) {
      // Already has real entries — never seed on top.
      if (allRichEntries().isNotEmpty) return;
    }
    final DateTime now = DateTime.now();
    final List<MoodLogEntry> samples = _sampleEntries(now);
    for (final MoodLogEntry entry in samples) {
      await entries.put(entry.id, jsonEncode(entry.toJson()));
    }
    _invalidateRichCache();
    final Set<String> days = <String>{};
    for (final MoodLogEntry e in samples) {
      days.add(dateKey(e.timestamp));
    }
    for (final String day in days) {
      await _syncDay(DateTime.parse(day));
    }
  }

  List<MoodLogEntry> _sampleEntries(DateTime now) {
    MoodLogEntry s(
      int daysAgo,
      int hour,
      int minute,
      Mood mood,
      int? intensity,
      List<String> tags,
      String note,
      WeatherCondition cond,
      double tempC,
      int hum,
      double wind,
      String city,
      bool isDay,
    ) {
      final DateTime ts = DateTime(
          now.year, now.month, now.day, hour, minute)
          .subtract(Duration(days: daysAgo));
      return MoodLogEntry(
        id: 'sample-${dateKey(ts)}-$hour$minute',
        mood: mood,
        timestamp: ts,
        intensity: intensity,
        tags: tags,
        note: note,
        weatherCondition: cond,
        temperatureC: tempC,
        humidity: hum,
        windKmh: wind,
        city: city,
        isDay: isDay,
        isSample: true,
      );
    }

    return <MoodLogEntry>[
      s(0, 8, 15, Mood.khush, 8, <String>['Outdoors', 'Peaceful'],
          'Morning walk in the fresh air — felt light all day.',
          WeatherCondition.clear, 24, 48, 9, 'Kharian', true),
      s(1, 21, 40, Mood.thakaHua, 6, <String>['Work', 'Sleep'],
          'Long day at work, early night tonight.',
          WeatherCondition.clear, 19, 55, 7, 'Kharian', false),
      s(2, 13, 5, Mood.khush, 9, <String>['Family', 'Social'],
          'Lunch with family, everyone was in a good mood.',
          WeatherCondition.partlyCloudy, 27, 42, 11, 'Kharian', true),
      s(3, 18, 25, Mood.pareshan, 5, <String>['Overthinking'],
          'Kept thinking about the exams coming up.',
          WeatherCondition.cloudy, 22, 60, 8, 'Kharian', true),
      s(5, 9, 50, Mood.purSukoon, 7, <String>['Peaceful'],
          'Quiet chai on the rooftop, no rush anywhere.',
          WeatherCondition.clear, 21, 50, 6, 'Kharian', true),
      s(6, 22, 10, Mood.udaas, 4, <String>['Sleep'],
          'Rainy evening, missed home a little.',
          WeatherCondition.rain, 17, 82, 14, 'Kharian', false),
      s(8, 11, 30, Mood.khush, 8, <String>['Outdoors', 'Social'],
          'Cricket with friends at the ground.',
          WeatherCondition.clear, 29, 38, 10, 'Kharian', true),
      s(10, 15, 45, Mood.ghussa, 6, <String>['Work'],
          'Traffic and a missed deadline — frustrating day.',
          WeatherCondition.overcast, 26, 58, 12, 'Lahore', true),
      s(12, 20, 5, Mood.thakaHua, 5, <String>['Travel'],
          'Back from Lahore, tired from the road.',
          WeatherCondition.partlyCloudy, 23, 52, 9, 'Lahore', false),
      s(14, 7, 20, Mood.purSukoon, 8, <String>['Peaceful', 'Outdoors'],
          'Fajr walk, cool breeze and empty streets.',
          WeatherCondition.clear, 15, 62, 5, 'Kharian', true),
      s(16, 19, 35, Mood.khush, 7, <String>['Family'],
          'Dinner at home, ammi made biryani.',
          WeatherCondition.clear, 25, 46, 8, 'Kharian', true),
      s(18, 12, 0, Mood.pareshan, 4, <String>['Health'],
          'Slight fever, resting the whole day.',
          WeatherCondition.cloudy, 20, 66, 7, 'Kharian', true),
      s(21, 10, 40, Mood.udaas, 3, <String>['Overthinking', 'Sleep'],
          'Could not sleep well, slow morning.',
          WeatherCondition.drizzle, 14, 78, 10, 'Islamabad', true),
      s(24, 16, 15, Mood.khush, 9, <String>['Travel', 'Social'],
          'Day trip to Islamabad with cousins.',
          WeatherCondition.clear, 18, 44, 12, 'Islamabad', true),
      s(27, 21, 0, Mood.purSukoon, 6, <String>['Peaceful', 'Family'],
          'Quiet evening, everyone home together.',
          WeatherCondition.clear, 16, 58, 6, 'Gujrat', false),
      s(30, 9, 0, Mood.thakaHua, 5, <String>['Work'],
          'First day back after the weekend.',
          WeatherCondition.fog, 11, 85, 4, 'Kharian', true),
    ];
  }

  // ----- rich-entry CRUD -----

  /// All rich entries, newest first. Corrupt rows are skipped,
  /// never a crash. The returned list is the cached, unmodifiable
  /// decode (v1.15.0) — callers must not mutate it.
  List<MoodLogEntry> allRichEntries() {
    _ensureRichCache();
    return _richEntriesCache!;
  }

  /// Moods logged on each calendar day (`yyyy-MM-dd` → moods),
  /// from the same cached pass as [allRichEntries]. The Log
  /// calendar reads this instead of rescanning every entry on
  /// every build.
  Map<String, List<Mood>> get moodsByDay {
    _ensureRichCache();
    return _moodsByDayCache!;
  }

  /// Case-insensitive note/tag match using lowercase text cached
  /// with the entries, so search keystrokes never re-lowercase
  /// every note and tag. [normalizedQuery] must already be
  /// trimmed and lowercased.
  bool matchesSearch(MoodLogEntry entry, String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    _ensureRichCache();
    final ({String note, List<String> tags})? cached =
        _searchTextCache?[entry.id];
    final String note = cached?.note ?? entry.note.toLowerCase();
    if (note.contains(normalizedQuery)) return true;
    final List<String> tags =
        cached?.tags ??
        entry.tags.map((String t) => t.toLowerCase()).toList();
    return tags.any((String t) => t.contains(normalizedQuery));
  }

  /// Rich entries for one calendar day, newest first.
  List<MoodLogEntry> entriesForDay(DateTime date) {
    _ensureRichCache();
    return _entriesByDayCache?[dateKey(date)] ?? const <MoodLogEntry>[];
  }

  /// The day's auto entry (created by a Home orb tap), if any.
  MoodLogEntry? autoEntryForDay(DateTime date) {
    final Box<String>? entries = _entriesBox;
    if (entries == null) return null;
    final String? raw = entries.get(autoEntryId(date));
    if (raw == null) return null;
    try {
      return MoodLogEntry.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// Inserts or replaces [entry], then re-syncs its day in the
  /// day→mood index.
  Future<void> addEntry(MoodLogEntry entry) async =>
      upsertEntry(entry);

  Future<void> upsertEntry(MoodLogEntry entry) async {
    final Box<String>? entries = _entriesBox;
    if (entries == null) return;
    await entries.put(entry.id, jsonEncode(entry.toJson()));
    _invalidateRichCache();
    await _syncDay(entry.timestamp);
  }

  Future<void> updateEntry(MoodLogEntry entry) async =>
      upsertEntry(entry);

  /// Deletes the entry with [id] and returns it (for Undo), or
  /// null when no such entry exists.
  Future<MoodLogEntry?> deleteEntry(String id) async {
    final Box<String>? entries = _entriesBox;
    if (entries == null) return null;
    final String? raw = entries.get(id);
    if (raw == null) return null;
    MoodLogEntry? entry;
    try {
      entry = MoodLogEntry.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      entry = null;
    }
    await entries.delete(id);
    _invalidateRichCache();
    if (entry != null) await _syncDay(entry.timestamp);
    return entry;
  }

  /// Case-insensitive search over notes + tags.
  List<MoodLogEntry> searchEntries(String query) {
    final String q = query.trim().toLowerCase();
    if (q.isEmpty) return allRichEntries();
    return allRichEntries().where((e) => matchesSearch(e, q)).toList();
  }

  /// Consecutive days ending today (or yesterday when today has
  /// no entry yet) with at least one entry each.
  int currentStreak() {
    _ensureRichCache();
    final Set<String> days = _entryDaysCache!;
    if (days.isEmpty) return 0;
    DateTime cursor = dayOf(DateTime.now());
    if (!days.contains(dateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!days.contains(dateKey(cursor))) return 0;
    }
    int streak = 0;
    while (days.contains(dateKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int get totalEntries => allRichEntries().length;

  bool get hasSamples {
    _ensureRichCache();
    return _hasSamplesCache;
  }

  /// Deletes every sample entry and re-syncs the affected days.
  /// Returns how many were removed.
  Future<int> removeSamples() async {
    final Box<String>? entries = _entriesBox;
    if (entries == null) return 0;
    final List<MoodLogEntry> samples =
        allRichEntries().where((e) => e.isSample).toList();
    final Set<String> days =
        samples.map((e) => dateKey(e.timestamp)).toSet();
    for (final MoodLogEntry e in samples) {
      await entries.delete(e.id);
    }
    _invalidateRichCache();
    for (final String day in days) {
      await _syncDay(DateTime.parse(day));
    }
    return samples.length;
  }

  // ----- Home auto-sync -----

  /// Logs/updates the ONE auto entry for today (id
  /// `auto-yyyy-MM-dd`) from a Home orb tap: new mood + exact
  /// timestamp + fresh live weather. Manual enrichments
  /// (intensity / tags / note) added later via edit are
  /// preserved — only mood, timestamp and weather are
  /// overwritten. When [snapshot] is null or not live, the
  /// weather fields are stored as null — never faked.
  Future<MoodLogEntry> logAutoMood(
    Mood mood, {
    WeatherSnapshot? snapshot,
    DateTime? at,
  }) async {
    final DateTime now = at ?? DateTime.now();
    final MoodLogEntry? existing = autoEntryForDay(now);
    final MoodLogEntry entry;
    if (existing != null) {
      final bool live = snapshot != null && snapshot.isLive;
      final WeatherSnapshot? snap = live ? snapshot : null;
      entry = existing.copyWith(
        mood: mood,
        timestamp: now,
        weatherCondition: snap?.condition,
        clearWeather: !live,
        temperatureC: snap?.temperatureC,
        humidity: snap?.humidity,
        windKmh: snap?.windKmh,
        city: snap?.city,
        isDay: snap?.isDay,
        isAuto: true,
      );
    } else {
      entry = MoodLogEntry.fromSnapshot(
        id: autoEntryId(now),
        mood: mood,
        timestamp: now,
        snapshot: snapshot,
        isAuto: true,
      );
    }
    await upsertEntry(entry);
    return entry;
  }

  // ----- day index (compatibility shims) -----

  /// Recomputes one day's mood in the `mood_log` index from the
  /// latest rich entry that day (or clears the day when none is
  /// left). Falls back to the raw day box when the entries box
  /// is unavailable.
  Future<void> _syncDay(DateTime date) async {
    final Box<String>? entries = _entriesBox;
    if (entries == null) return;
    final List<MoodLogEntry> dayEntries = entriesForDay(date);
    final String key = dateKey(date);
    if (dayEntries.isEmpty) {
      await _box.delete(key);
    } else {
      await _box.put(key, dayEntries.first.mood.id);
    }
  }

  /// Logs [mood] for [on] (today by default). Replaces any entry
  /// already stored for that calendar day. Now backed by the
  /// day's auto entry, so the rich log and the day index stay in
  /// sync — and any intensity / tags / note already on that
  /// day's auto entry are preserved.
  Future<void> logMood(Mood mood, {DateTime? on}) async {
    final DateTime when = on ?? DateTime.now();
    if (_entriesBox == null) {
      await _box.put(dateKey(when), mood.id);
      return;
    }
    final MoodLogEntry? existing = autoEntryForDay(when);
    if (existing != null) {
      await upsertEntry(existing.copyWith(
        mood: mood,
        timestamp: when,
        isAuto: true,
      ));
    } else {
      final DateTime ts = on != null &&
              (when.hour == 0 && when.minute == 0 && when.second == 0)
          ? DateTime(when.year, when.month, when.day, 12)
          : when;
      await upsertEntry(MoodLogEntry(
        id: autoEntryId(when),
        mood: mood,
        timestamp: ts,
        isAuto: true,
      ));
    }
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
  Future<void> clear() async {
    await _box.clear();
    await _entriesBox?.clear();
    _invalidateRichCache();
  }

  Future<void> close() async {
    _invalidateRichCache();
    await _box.close();
    await _entriesBox?.close();
  }
}
