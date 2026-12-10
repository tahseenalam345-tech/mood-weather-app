import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/services/cloud_mood_log_service.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';

/// In-memory fake cloud store: records upserts and serves canned
/// rows, so no test touches the live Supabase project.
class FakeMoodLogCloudStore implements MoodLogCloudStore {
  FakeMoodLogCloudStore({Map<String, String>? seed})
      : _rows = Map<String, String>.from(seed ?? <String, String>{});

  final Map<String, String> _rows;

  final List<({String userId, String moodId, String dateKey})> upserts =
      <({String userId, String moodId, String dateKey})>[];

  @override
  Future<void> upsertLog({
    required String userId,
    required String moodId,
    required String dateKey,
  }) async {
    upserts.add((userId: userId, moodId: moodId, dateKey: dateKey));
    _rows[dateKey] = moodId;
  }

  @override
  Future<Map<String, String>> fetchLogs(String userId) async {
    return Map<String, String>.from(_rows);
  }
}

void main() {
  late Directory tempDir;
  late MoodLogService local;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('cloud_log_test');
    Hive.init(tempDir.path);
    local = await MoodLogService.open();
  });

  tearDownAll(() async {
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await local.clear();
  });

  test('saveMood upserts today with the right user and date key',
      () async {
    final FakeMoodLogCloudStore store = FakeMoodLogCloudStore();
    final CloudMoodLogService service = CloudMoodLogService(store);
    final DateTime today = DateTime(2026, 12, 10);

    await service.saveMood(userId: 'user-1', mood: Mood.ghussa, on: today);

    expect(store.upserts, hasLength(1));
    expect(store.upserts.single.userId, 'user-1');
    expect(store.upserts.single.moodId, 'ghussa');
    expect(store.upserts.single.dateKey, '2026-12-10');
  });

  test('syncDown fills only days with no local entry', () async {
    // Local already has 9 Dec as Khush; cloud has 8, 9 and 10 Dec.
    await local.logMood(Mood.khush, on: DateTime(2026, 12, 9));
    final FakeMoodLogCloudStore store = FakeMoodLogCloudStore(seed: {
      '2026-12-08': 'udaas',
      '2026-12-09': 'ghussa',
      '2026-12-10': 'thakaHua',
    });
    final CloudMoodLogService service = CloudMoodLogService(store);

    final int added = await service.syncDown(local, 'user-1');

    expect(added, 2);
    // 8 Dec came from the cloud.
    expect(local.moodForDay(DateTime(2026, 12, 8)), Mood.udaas);
    // 9 Dec kept the LOCAL entry — the cloud never overwrites it.
    expect(local.moodForDay(DateTime(2026, 12, 9)), Mood.khush);
    // 10 Dec came from the cloud.
    expect(local.moodForDay(DateTime(2026, 12, 10)), Mood.thakaHua);
  });

  test('syncDown skips rows with unknown mood ids or bad dates',
      () async {
    final FakeMoodLogCloudStore store = FakeMoodLogCloudStore(seed: {
      '2026-12-07': 'not_a_mood',
      'not-a-date': 'khush',
      '2026-12-06': 'purSukoon',
    });
    final CloudMoodLogService service = CloudMoodLogService(store);

    final int added = await service.syncDown(local, 'user-1');

    expect(added, 1);
    expect(local.moodForDay(DateTime(2026, 12, 6)), Mood.purSukoon);
    expect(local.moodForDay(DateTime(2026, 12, 7)), isNull);
  });

  test('syncDown with an empty cloud adds nothing', () async {
    final FakeMoodLogCloudStore store = FakeMoodLogCloudStore();
    final CloudMoodLogService service = CloudMoodLogService(store);
    expect(await service.syncDown(local, 'user-1'), 0);
  });
}
