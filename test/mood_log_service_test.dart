import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';

void main() {
  late Directory tempDir;
  late MoodLogService service;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('mood_log_test');
    Hive.init(tempDir.path);
    service = await MoodLogService.open();
  });

  tearDownAll(() async {
    await service.close();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await service.clear();
  });

  test('stores and reads back a mood for today', () async {
    await service.logMood(Mood.khush);
    expect(service.moodForDay(DateTime.now()), Mood.khush);
  });

  test('same-day entry is replaced, not duplicated', () async {
    final today = DateTime.now();
    await service.logMood(Mood.khush, on: today);
    await service.logMood(Mood.udaas, on: today);
    expect(service.moodForDay(today), Mood.udaas);

    final days = service.lastDays(7);
    final todayEntries =
        days.where((d) => MoodLogService.dayOf(d.date) ==
            MoodLogService.dayOf(today));
    expect(todayEntries, hasLength(1));
    expect(todayEntries.single.mood, Mood.udaas);
  });

  test('different days stay separate', () async {
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    await service.logMood(Mood.khush, on: today);
    await service.logMood(Mood.ghussa, on: yesterday);
    expect(service.moodForDay(today), Mood.khush);
    expect(service.moodForDay(yesterday), Mood.ghussa);
  });

  test('dateKey ignores the time of day', () async {
    await service.logMood(
        Mood.thakaHua, on: DateTime(2026, 12, 5, 23, 59));
    expect(service.moodForDay(DateTime(2026, 12, 5, 0, 1)),
        Mood.thakaHua);
    expect(service.moodForDay(DateTime(2026, 12, 6, 0, 0)), isNull);
  });

  test('lastDays returns 7 entries ending today, nulls for missing',
      () async {
    final today = DateTime.now();
    await service.logMood(Mood.purSukoon,
        on: today.subtract(const Duration(days: 2)));

    final days = service.lastDays(7);
    expect(days, hasLength(7));
    expect(
        MoodLogService.dayOf(days.last.date),
        MoodLogService.dayOf(today));
    expect(days.where((d) => d.mood != null), hasLength(1));
    expect(days[4].mood, Mood.purSukoon);
    expect(days[6].mood, isNull);
  });

  test('an unknown stored id reads as null, never a crash', () async {
    final box = Hive.box<String>(MoodLogService.boxName);
    await box.put(MoodLogService.dateKey(DateTime.now()), 'not_a_mood');
    expect(service.moodForDay(DateTime.now()), isNull);
  });
}
