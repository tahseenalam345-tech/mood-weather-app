import 'package:flutter_test/flutter_test.dart';

import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';
import 'package:mood_weather_app/services/weekly_report.dart';

List<MoodLogDay> weekOf(Map<int, Mood> byDayOffset) {
  // Offsets: 0 = today, 1 = yesterday, ... 6 = six days ago.
  final today = MoodLogService.dayOf(DateTime.now());
  return List<MoodLogDay>.generate(7, (i) {
    final day = today.subtract(Duration(days: 6 - i));
    final offset = 6 - i;
    return MoodLogDay(date: day, mood: byDayOffset[offset]);
  });
}

void main() {
  test('empty week is an honest empty report', () {
    final report = WeeklyReport(weekOf({}));
    expect(report.isEmpty, isTrue);
    expect(report.loggedDays, 0);
    expect(report.counts, isEmpty);
    expect(report.ranked, isEmpty);
    expect(report.dominantMood, isNull);
    expect(report.summary, contains('No moods logged'));
  });

  test('shares are of logged days only, most frequent first', () {
    // 3 khush + 2 udaas of 5 logged days; 2 days unlogged.
    final report = WeeklyReport(weekOf({
      0: Mood.khush,
      1: Mood.khush,
      2: Mood.udaas,
      3: Mood.khush,
      4: Mood.udaas,
    }));
    expect(report.loggedDays, 5);
    expect(report.counts, {Mood.khush: 3, Mood.udaas: 2});
    expect(report.ranked[0].mood, Mood.khush);
    expect(report.ranked[0].share, closeTo(0.6, 0.001));
    expect(report.ranked[1].mood, Mood.udaas);
    expect(report.ranked[1].share, closeTo(0.4, 0.001));
    expect(report.dominantMood, Mood.khush);
    expect(report.summary, contains('60% Sunny'));
    expect(report.summary, contains('40% Rainy'));
  });

  test('single-mood week summarises every logged day', () {
    final report = WeeklyReport(weekOf({
      0: Mood.ghussa,
      1: Mood.ghussa,
    }));
    expect(report.ranked, hasLength(1));
    expect(report.ranked.single.share, closeTo(1.0, 0.001));
    expect(report.summary,
        'Every logged day was stormy — 100% Stormy.');
  });

  test('unlogged days never count as any mood', () {
    final report = WeeklyReport(weekOf({
      0: Mood.khush,
      1: Mood.udaas,
      2: Mood.ghussa,
      3: Mood.purSukoon,
    }));
    expect(report.loggedDays, 4);
    expect(report.ranked[0].share, closeTo(0.25, 0.001));
    // All four moods tie at 25% — every share must be present.
    expect(
        report.ranked.map((e) => e.mood).toSet(),
        {Mood.khush, Mood.udaas, Mood.ghussa, Mood.purSukoon});
  });
}
