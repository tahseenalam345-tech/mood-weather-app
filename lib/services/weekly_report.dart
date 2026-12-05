import '../models/mood.dart';
import 'mood_log_service.dart';

/// Weekly mood report: aggregates a week's logged moods into
/// "60% sunny, 40% rainy" style shares.
///
/// Pure logic over [MoodLogDay]s — no storage, no widgets — so the
/// math is directly testable. Percentages are shares of the *logged*
/// days only; unlogged days are never counted as any mood. A week
/// with no entries is an honest empty report, not zeros.
class WeeklyReport {
  WeeklyReport(this.days);

  /// The days this report covers, oldest first (usually the last 7).
  final List<MoodLogDay> days;

  /// How many of the covered days actually have a logged mood.
  int get loggedDays => days.where((d) => d.mood != null).length;

  bool get isEmpty => loggedDays == 0;

  /// Logged-day count per mood.
  Map<Mood, int> get counts {
    final map = <Mood, int>{};
    for (final day in days) {
      final mood = day.mood;
      if (mood != null) map[mood] = (map[mood] ?? 0) + 1;
    }
    return map;
  }

  /// One entry per logged mood: the mood, its day count and its
  /// share of the logged days (0..1), most frequent first.
  List<({Mood mood, int count, double share})> get ranked {
    final entries = counts.entries
        .map((e) => (
              mood: e.key,
              count: e.value,
              share: e.value / loggedDays,
            ))
        .toList();
    entries.sort((a, b) => b.count.compareTo(a.count));
    return entries;
  }

  Mood? get dominantMood => ranked.isEmpty ? null : ranked.first.mood;

  /// Friendly one-line summary of the week, built only from logged
  /// days. Empty weeks say so plainly.
  String get summary {
    if (isEmpty) return 'No moods logged this week yet.';
    final top = ranked.first;
    final topPct = (top.share * 100).round();
    if (ranked.length == 1) {
      return 'Every logged day was ${top.mood.weather.toLowerCase()}'
          ' — $topPct% ${top.mood.weather}.';
    }
    final second = ranked[1];
    final secondPct = (second.share * 100).round();
    return 'Mostly ${top.mood.weather.toLowerCase()} this week'
        ' — $topPct% ${top.mood.weather},'
        ' $secondPct% ${second.mood.weather}.';
  }
}
