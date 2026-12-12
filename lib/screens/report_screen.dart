import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/mood_quotes.dart';
import '../models/mood.dart';
import '../services/mood_log_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/info_sheet.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/report_summary_card.dart';
import '../widgets/share_card.dart';
import '../widgets/share_preview_sheet.dart';
import '../widgets/scroll_activity.dart';

/// Report page (v1.1 analytics) — deep mood analytics, charts and
/// mood–weather insights, all computed from the user's REAL logged
/// entries ([MoodLogService.allRichEntries]).
///
/// * Timeframe switcher (7 days / 30 days / all time) — everything
///   below recomputes for the selected range.
/// * Mood distribution donut (custom animated [CustomPainter] —
///   no chart package, so no new dependency or version risk),
///   tap a slice or legend row to spotlight that mood.
/// * Intensity trend line: one point per day = that day's AVERAGE
///   intensity; entries without an intensity are skipped, never
///   treated as 0. Trend = first-half vs second-half average.
/// * Weather vs. mood: buckets Sunny / Rainy / Cloudy-Foggy /
///   Night (see [_bucketFor]); insight cards only fire when the
///   numbers support them — otherwise an honest "log a few more
///   days" state. No percentage is ever shown that was not
///   computed from the entries in range.
/// * Top triggers & activity tags: positive moods (Khush +
///   Pur-Sukoon) vs stressful moods (Ghussa + Pareshan + Udaas);
///   Thaka Hua is neutral and counted in neither column.
/// * Time-of-day pattern: Morning 5–11 / Afternoon 11–17 /
///   Evening 17–21 / Night 21–5.
/// * Shareable summary card (PNG via the screenshot package) +
///   CSV export of the entries in range.
///
/// Sample entries count in the charts like any other entry —
/// they are the seed data that makes the charts alive; the Log
/// page already explains (and removes) them, so there is no
/// second remove-samples button here.
class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.logService,
    required this.logDays,
    required this.logUnavailable,
    required this.accent,
    this.theme,
    this.cityName = 'Kharian',
  });

  final MoodLogService? logService;

  /// Kept for constructor compatibility with AppShell — the
  /// analytics read the rich entries from [logService] instead.
  final List<MoodLogDay>? logDays;
  final bool logUnavailable;

  /// Active mood's accent colour (v3.1) — card borders, bar tint.
  final Color accent;

  /// Active mood's theme (v4) — drives the adaptive text + glass.
  /// Without it the text stays the v3 dark ink.
  final MoodTheme? theme;

  /// City for the share card's date & city pill (v1.4.0) —
  /// the live weather city from the shell, else Kharian.
  final String cityName;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

enum _ReportRange { seven, thirty, all }

extension _ReportRangeLabel on _ReportRange {
  String get label {
    switch (this) {
      case _ReportRange.seven:
        return '7 Days';
      case _ReportRange.thirty:
        return '30 Days';
      case _ReportRange.all:
        return 'All Time';
    }
  }

  /// "Last 7 days" style label for the share card + file names.
  String get cardLabel {
    switch (this) {
      case _ReportRange.seven:
        return 'Last 7 days';
      case _ReportRange.thirty:
        return 'Last 30 days';
      case _ReportRange.all:
        return 'All time';
    }
  }

  String get fileTag {
    switch (this) {
      case _ReportRange.seven:
        return '7d';
      case _ReportRange.thirty:
        return '30d';
      case _ReportRange.all:
        return 'all';
    }
  }

  /// Days back from today (inclusive), or null for all time.
  int? get days {
    switch (this) {
      case _ReportRange.seven:
        return 7;
      case _ReportRange.thirty:
        return 30;
      case _ReportRange.all:
        return null;
    }
  }
}

/// Weather bucket for the correlation section.
///
/// Sunny = clear/partlyCloudy with isDay true; Rainy =
/// drizzle/rain/heavyRain/thunderstorm; Cloudy-Foggy =
/// cloudy/overcast/fog/snow; Night = isDay false (any condition).
/// Night wins over the condition (a clear night is Night, not
/// Sunny); an entry with no weather snapshot at all belongs to no
/// bucket and is counted separately.
enum _WeatherBucket { sunny, rainy, cloudyFoggy, night }

extension _WeatherBucketLabel on _WeatherBucket {
  String get label {
    switch (this) {
      case _WeatherBucket.sunny:
        return 'Sunny';
      case _WeatherBucket.rainy:
        return 'Rainy';
      case _WeatherBucket.cloudyFoggy:
        return 'Cloudy · Foggy';
      case _WeatherBucket.night:
        return 'Night';
    }
  }

  IconData get icon {
    switch (this) {
      case _WeatherBucket.sunny:
        return Icons.wb_sunny;
      case _WeatherBucket.rainy:
        return Icons.umbrella;
      case _WeatherBucket.cloudyFoggy:
        return Icons.cloud;
      case _WeatherBucket.night:
        return Icons.nightlight_round;
    }
  }

  /// Bar colour: the mood accent that best matches the bucket.
  /// v1.12.1 — on a LIGHT scene the deepened filledAccent cut is
  /// used (raw pale accents washed out on light glass); dark
  /// scenes keep the bright accent.
  Color colorOn({required bool lightScene}) {
    final MoodTheme theme = switch (this) {
      _WeatherBucket.sunny => MoodTheme.byMood[Mood.khush]!,
      _WeatherBucket.rainy => MoodTheme.byMood[Mood.udaas]!,
      _WeatherBucket.cloudyFoggy => MoodTheme.byMood[Mood.pareshan]!,
      _WeatherBucket.night => MoodTheme.byMood[Mood.thakaHua]!,
    };
    return lightScene ? theme.filledAccent : theme.accent;
  }
}

_WeatherBucket? _bucketFor(MoodLogEntry entry) {
  final WeatherCondition? cond = entry.weatherCondition;
  if (cond == null) return null;
  if (entry.isDay == false) return _WeatherBucket.night;
  switch (cond) {
    case WeatherCondition.clear:
    case WeatherCondition.partlyCloudy:
      return _WeatherBucket.sunny;
    case WeatherCondition.drizzle:
    case WeatherCondition.rain:
    case WeatherCondition.heavyRain:
    case WeatherCondition.thunderstorm:
      return _WeatherBucket.rainy;
    case WeatherCondition.cloudy:
    case WeatherCondition.overcast:
    case WeatherCondition.fog:
    case WeatherCondition.snow:
      return _WeatherBucket.cloudyFoggy;
  }
}

/// Time-of-day slot from an entry's hour (local time).
enum _TimeSlot { morning, afternoon, evening, night }

extension _TimeSlotLabel on _TimeSlot {
  String get label {
    switch (this) {
      case _TimeSlot.morning:
        return 'Morning';
      case _TimeSlot.afternoon:
        return 'Afternoon';
      case _TimeSlot.evening:
        return 'Evening';
      case _TimeSlot.night:
        return 'Night';
    }
  }

  String get hours {
    switch (this) {
      case _TimeSlot.morning:
        return '5 – 11 AM';
      case _TimeSlot.afternoon:
        return '11 AM – 5 PM';
      case _TimeSlot.evening:
        return '5 – 9 PM';
      case _TimeSlot.night:
        return '9 PM – 5 AM';
    }
  }
}

_TimeSlot _slotFor(DateTime timestamp) {
  final int h = timestamp.hour;
  if (h >= 5 && h < 11) return _TimeSlot.morning;
  if (h >= 11 && h < 17) return _TimeSlot.afternoon;
  if (h >= 17 && h < 21) return _TimeSlot.evening;
  return _TimeSlot.night;
}

bool _isPositive(Mood mood) => mood == Mood.khush || mood == Mood.purSukoon;

bool _isStressful(Mood mood) =>
    mood == Mood.ghussa || mood == Mood.pareshan || mood == Mood.udaas;

/// One day's average intensity, for the trend line.
class _DayPoint {
  const _DayPoint({required this.day, required this.average});

  final DateTime day;
  final double average;
}

/// All analytics for the selected range, computed once per build
/// from the entries in range — nothing here is hardcoded.
class _ReportData {
  _ReportData({
    required this.entries,
    required this.counts,
    required this.total,
    required this.dominant,
    required this.averageIntensity,
    required this.intensityPoints,
    required this.trend,
    required this.buckets,
    required this.noWeatherCount,
    required this.insights,
    required this.tagPositive,
    required this.tagStressful,
    required this.tagNeutralCount,
    required this.slots,
    required this.bestSlotLine,
    required this.topMoods,
  });

  final List<MoodLogEntry> entries;
  final Map<Mood, int> counts;
  final int total;

  /// Most-logged mood in range, or null when there are no entries.
  final Mood? dominant;

  /// Mean intensity over entries that have one, or null.
  final double? averageIntensity;

  /// Per-day average intensities, oldest first (days with no
  /// intensity data have no point — they are skipped, never 0).
  final List<_DayPoint> intensityPoints;

  /// 'Rising' / 'Falling' / 'Stable', or null when fewer than
  /// 4 daily points exist to compare halves.
  final String? trend;

  final Map<_WeatherBucket, List<MoodLogEntry>> buckets;

  /// Entries in range with no weather snapshot at all.
  final int noWeatherCount;

  /// Insight lines that passed their data gates (0–3). Empty
  /// means the honest unlock state is shown instead.
  final List<String> insights;

  /// Tag → count, split by the mood side the entry was logged
  /// with. Thaka Hua (neutral) tags are in neither map.
  final Map<String, int> tagPositive;
  final Map<String, int> tagStressful;

  /// Tagged entries whose mood is Thaka Hua (neutral) — counted
  /// in neither column, stated in the section note.
  final int tagNeutralCount;

  final Map<_TimeSlot, List<MoodLogEntry>> slots;

  /// "You feel best … / toughest …" line, or null when the slots
  /// are too thin (fewer than 3 entries in the compared slots).
  final String? bestSlotLine;

  /// Top moods by count, most first (max 3), for the share card.
  final List<ReportTopMood> topMoods;
}

String _pct(double share) {
  final double value = share * 100;
  return value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
}

double _mean(List<double> values) =>
    values.reduce((a, b) => a + b) / values.length;

double? _avgIntensityOf(List<MoodLogEntry> entries) {
  final List<double> values = entries
      .where((e) => e.intensity != null)
      .map((e) => e.intensity!.toDouble())
      .toList();
  if (values.isEmpty) return null;
  return _mean(values);
}

/// The most common mood in [entries] (ties: the most recent
/// entry's mood wins), or null when empty.
Mood? _dominantOf(List<MoodLogEntry> entries) {
  if (entries.isEmpty) return null;
  final Map<Mood, int> counts = <Mood, int>{};
  for (final MoodLogEntry e in entries) {
    counts[e.mood] = (counts[e.mood] ?? 0) + 1;
  }
  int bestCount = -1;
  Mood? best;
  for (final MoodLogEntry e in entries) {
    // Entries arrive newest-first, so the first entry to reach a
    // strictly higher count is the most recent of the tied moods.
    final int c = counts[e.mood]!;
    if (c > bestCount) {
      bestCount = c;
      best = e.mood;
    }
  }
  return best;
}

/// Computes every number on the page from [entries] (already
/// filtered to the selected range, newest first).
_ReportData _compute(List<MoodLogEntry> entries) {
  final int total = entries.length;
  final Map<Mood, int> counts = <Mood, int>{
    for (final Mood m in Mood.values) m: 0,
  };
  for (final MoodLogEntry e in entries) {
    counts[e.mood] = counts[e.mood]! + 1;
  }
  final Mood? dominant = _dominantOf(entries);
  final double? averageIntensity = _avgIntensityOf(entries);

  // --- Intensity trend: per-day average, oldest first. ---
  final Map<String, List<double>> byDay = <String, List<double>>{};
  final Map<String, DateTime> dayOf = <String, DateTime>{};
  for (final MoodLogEntry e in entries) {
    if (e.intensity == null) continue;
    final String key = MoodLogService.dateKey(e.timestamp);
    byDay.putIfAbsent(key, () => <double>[]).add(e.intensity!.toDouble());
    dayOf[key] = MoodLogService.dayOf(e.timestamp);
  }
  final List<_DayPoint> points =
      byDay.keys
          .map(
            (key) => _DayPoint(day: dayOf[key]!, average: _mean(byDay[key]!)),
          )
          .toList()
        ..sort((a, b) => a.day.compareTo(b.day));
  String? trend;
  if (points.length >= 4) {
    final int half = points.length ~/ 2;
    final double first = _mean(
      points.sublist(0, half).map((p) => p.average).toList(),
    );
    final double second = _mean(
      points.sublist(half).map((p) => p.average).toList(),
    );
    final double diff = second - first;
    trend = diff >= 0.5
        ? 'Rising'
        : diff <= -0.5
        ? 'Falling'
        : 'Stable';
  }

  // --- Weather buckets. ---
  final Map<_WeatherBucket, List<MoodLogEntry>> buckets =
      <_WeatherBucket, List<MoodLogEntry>>{
        for (final _WeatherBucket b in _WeatherBucket.values)
          b: <MoodLogEntry>[],
      };
  int noWeatherCount = 0;
  for (final MoodLogEntry e in entries) {
    final _WeatherBucket? bucket = _bucketFor(e);
    if (bucket == null) {
      noWeatherCount++;
    } else {
      buckets[bucket]!.add(e);
    }
  }

  // --- Smart insights (each gated on real numbers). ---
  final List<String> insights = <String>[];
  // 1. Pleasant evenings: Pur-Sukoon lift at 15–22°C, 5–9 PM.
  final List<MoodLogEntry> pleasantEvenings = entries.where((e) {
    final double? temp = e.temperatureC;
    if (temp == null) return false;
    final int hour = e.timestamp.hour;
    return temp >= 15 && temp <= 22 && hour >= 17 && hour < 21;
  }).toList();
  final double overallCalmShare = total > 0
      ? counts[Mood.purSukoon]! / total
      : 0;
  if (pleasantEvenings.length >= 5 && total >= 10 && overallCalmShare > 0) {
    final int calmHere = pleasantEvenings
        .where((e) => e.mood == Mood.purSukoon)
        .length;
    final double groupShare = calmHere / pleasantEvenings.length;
    if (groupShare > overallCalmShare) {
      final double lift =
          (groupShare - overallCalmShare) / overallCalmShare * 100;
      if (lift >= 10) {
        insights.add(
          'You feel Pur-Sukoon ${lift.round()}% more often on '
          'pleasant evenings (15–22°C) — $calmHere of '
          '${pleasantEvenings.length} evening entries, vs '
          '${_pct(overallCalmShare)}% overall.',
        );
      }
    }
  }
  // 2. Rainy days: dominant mood, when the bucket is big enough.
  final List<MoodLogEntry> rainy = buckets[_WeatherBucket.rainy]!;
  if (rainy.length >= 5) {
    final Mood? rainyDominant = _dominantOf(rainy);
    if (rainyDominant != null) {
      final int n = rainy.where((e) => e.mood == rainyDominant).length;
      final double share = n / rainy.length;
      if (share >= 0.4) {
        insights.add(
          'On rainy days you most often feel '
          '${rainyDominant.labelRoman} — $n of ${rainy.length} '
          'rainy entries (${_pct(share)}%).',
        );
      }
    }
  }
  // 3. Sunny days: positive-mood share.
  final List<MoodLogEntry> sunny = buckets[_WeatherBucket.sunny]!;
  if (sunny.length >= 5) {
    final int positive = sunny.where((e) => _isPositive(e.mood)).length;
    final double share = positive / sunny.length;
    if (share >= 0.6) {
      insights.add(
        'On sunny days you feel Khush or Pur-Sukoon '
        '${_pct(share)}% of the time '
        '($positive of ${sunny.length}).',
      );
    }
  }
  // 4. Brightest time slot (from the time-of-day breakdown).
  final Map<_TimeSlot, List<MoodLogEntry>> slots =
      <_TimeSlot, List<MoodLogEntry>>{
        for (final _TimeSlot s in _TimeSlot.values) s: <MoodLogEntry>[],
      };
  for (final MoodLogEntry e in entries) {
    slots[_slotFor(e.timestamp)]!.add(e);
  }
  _TimeSlot? bestSlot;
  double bestPositiveShare = 0;
  for (final _TimeSlot s in _TimeSlot.values) {
    final List<MoodLogEntry> slot = slots[s]!;
    if (slot.length < 5) continue;
    final double share =
        slot.where((e) => _isPositive(e.mood)).length / slot.length;
    if (share >= 0.6 && share > bestPositiveShare) {
      bestPositiveShare = share;
      bestSlot = s;
    }
  }
  if (bestSlot != null && insights.length < 3) {
    insights.add(
      'Your ${bestSlot.label.toLowerCase()} is your brightest '
      'time — ${_pct(bestPositiveShare)}% of '
      '${bestSlot.label.toLowerCase()} entries are Khush or '
      'Pur-Sukoon.',
    );
  }

  // --- Tags: positive vs stressful sides. ---
  final Map<String, int> tagPositive = <String, int>{};
  final Map<String, int> tagStressful = <String, int>{};
  int tagNeutralCount = 0;
  for (final MoodLogEntry e in entries) {
    if (e.tags.isEmpty) continue;
    if (_isPositive(e.mood)) {
      for (final String t in e.tags) {
        tagPositive[t] = (tagPositive[t] ?? 0) + 1;
      }
    } else if (_isStressful(e.mood)) {
      for (final String t in e.tags) {
        tagStressful[t] = (tagStressful[t] ?? 0) + 1;
      }
    } else {
      tagNeutralCount++;
    }
  }

  // --- Time-of-day best vs toughest line. ---
  String? bestSlotLine;
  _TimeSlot? best;
  _TimeSlot? toughest;
  double bestShare = -1;
  double toughestShare = -1;
  double bestAvg = 0;
  double toughestAvg = 0;
  for (final _TimeSlot s in _TimeSlot.values) {
    final List<MoodLogEntry> slot = slots[s]!;
    if (slot.length < 3) continue;
    final double posShare =
        slot.where((e) => _isPositive(e.mood)).length / slot.length;
    final double stressShare =
        slot.where((e) => _isStressful(e.mood)).length / slot.length;
    final double avg = _avgIntensityOf(slot) ?? 0;
    if (posShare > bestShare || (posShare == bestShare && avg > bestAvg)) {
      bestShare = posShare;
      bestAvg = avg;
      best = s;
    }
    if (stressShare > toughestShare ||
        (stressShare == toughestShare && avg < toughestAvg)) {
      toughestShare = stressShare;
      toughestAvg = avg;
      toughest = s;
    }
  }
  if (best != null && toughest != null) {
    final String bestPart =
        'You feel best in the ${best.label.toLowerCase()} — '
        '${_pct(bestShare)}% positive moods.';
    if (toughest != best && toughestShare > 0) {
      bestSlotLine =
          '$bestPart Your ${toughest.label.toLowerCase()} '
          'is the toughest slot — ${_pct(toughestShare)}% stressful moods.';
    } else {
      bestSlotLine = bestPart;
    }
  }

  // --- Top moods for the share card. ---
  final List<Mood> ranked = Mood.values.toList()
    ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  final List<ReportTopMood> topMoods = ranked
      .where((m) => counts[m]! > 0)
      .take(3)
      .map(
        (m) => ReportTopMood(
          mood: m,
          count: counts[m]!,
          share: total > 0 ? counts[m]! / total : 0,
        ),
      )
      .toList();

  return _ReportData(
    entries: entries,
    counts: counts,
    total: total,
    dominant: dominant,
    averageIntensity: averageIntensity,
    intensityPoints: points,
    trend: trend,
    buckets: buckets,
    noWeatherCount: noWeatherCount,
    insights: insights,
    tagPositive: tagPositive,
    tagStressful: tagStressful,
    tagNeutralCount: tagNeutralCount,
    slots: slots,
    bestSlotLine: bestSlotLine,
    topMoods: topMoods,
  );
}

/// One donut arc, for painting + tap hit-testing.
class _DonutArc {
  const _DonutArc({
    required this.mood,
    required this.start,
    required this.sweep,
  });

  final Mood mood;
  final double start;
  final double sweep;
}

class _ReportScreenState extends State<ReportScreen>
    with SingleTickerProviderStateMixin {
  // v1.12.1 contrast helpers: filled surfaces use filledAccent
  // (white label ≥4.8:1); chart marks on a light scene use each
  // mood's filledAccent, dark scenes keep the bright accent.
  bool get _isDarkScene => widget.theme?.isDarkScene ?? false;
  bool get _lightScene => !_isDarkScene;
  Color get _filledAccent => widget.theme?.filledAccent ?? widget.accent;
  Color get _accentMark => _isDarkScene ? widget.accent : _filledAccent;
  Color _moodMark(Mood mood) {
    final MoodTheme t = MoodTheme.byMood[mood]!;
    return _lightScene ? t.filledAccent : t.accent;
  }

  Color get _headerColor => widget.theme?.headerTextColor ?? MoodTheme.ink;
  List<Shadow>? get _headerShadow => _isDarkScene
      ? null
      : <Shadow>[
          Shadow(color: Colors.black.withValues(alpha: 0.40), blurRadius: 10),
        ];

  _ReportRange _range = _ReportRange.seven;
  Mood? _selectedMood;
  late final AnimationController _anim;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _anim.forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _setRange(_ReportRange range) {
    if (range == _range) return;
    setState(() {
      _range = range;
      _selectedMood = null;
    });
    _anim.forward(from: 0);
  }

  /// Entries in the selected range, newest first.
  List<MoodLogEntry> _entriesInRange() {
    final MoodLogService? service = widget.logService;
    if (service == null) return <MoodLogEntry>[];
    final List<MoodLogEntry> all = service.allRichEntries();
    final int? days = _range.days;
    if (days == null) return all;
    final DateTime start = MoodLogService.dayOf(DateTime.now())
        .subtract(Duration(days: days - 1));
    return all.where((e) => !e.timestamp.isBefore(start)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final Color ink = widget.theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = widget.theme?.textSecondary ?? MoodTheme.inkSoft;
    final Color inkFaint = widget.theme?.textFaint ?? MoodTheme.inkFaint;

    if (widget.logService == null) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: kLightScrollPhysics,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(ink, inkSoft, null),
              const SizedBox(height: 18),
              PlaceholderCard(
                icon: Icons.bar_chart_outlined,
                title: 'MOOD REPORT',
                message: widget.logUnavailable
                    ? 'The report needs the mood log, which could not be '
                          'opened on this device.'
                    : 'Opening your mood log…',
                theme: widget.theme,
              ),
            ],
          ),
        ),
      );
    }

    final List<MoodLogEntry> entries = _entriesInRange();
    final _ReportData data = _compute(entries);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        physics: kLightScrollPhysics,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(ink, inkSoft, data),
            const SizedBox(height: 16),
            _rangeSwitcher(ink, inkSoft),
            const SizedBox(height: 18),
            if (data.total == 0) ...[
              PlaceholderCard(
                icon: Icons.bar_chart_outlined,
                title: 'NO ENTRIES IN THIS RANGE',
                message:
                    'No entries in this range yet — log a mood on Home '
                    'or with + on the Log page.',
                theme: widget.theme,
              ),
              const SizedBox(height: 24),
            ] else ...[
              _statRow(data, ink, inkSoft),
              const SizedBox(height: 16),
              _donutCard(data, ink, inkSoft, inkFaint),
              const SizedBox(height: 16),
              _trendCard(data, ink, inkSoft, inkFaint),
              const SizedBox(height: 16),
              _weatherCard(data, ink, inkSoft, inkFaint),
              const SizedBox(height: 16),
              _tagsCard(data, ink, inkSoft, inkFaint),
              const SizedBox(height: 16),
              _timeOfDayCard(data, ink, inkSoft, inkFaint),
              const SizedBox(height: 16),
              _shareCard(data, ink, inkSoft),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }

  // (i) header button — the how-it-works sheet. The section
  // subtitles and the bucket / gate explanations moved here, so
  // the page itself stays clean and visual. Every rule below is
  // the real rule from _compute — no invented numbers.
  void _showReportInfo() {
    showInfoSheet(
      context: context,
      title: 'How Reports Work',
      subtitle: 'Your moods, turned into patterns.',
      theme: widget.theme,
      accent: widget.accent,
      sections: const <InfoSheetSection>[
        InfoSheetSection(
          icon: Icons.pie_chart_outline,
          heading: 'Ranges & the donut',
          body:
              '7 Days, 30 Days and All Time recompute every chart '
              'below. The donut shows each mood’s share of the '
              'entries in range — tap a slice or a legend row to '
              'spotlight one mood. The dominant mood is the '
              'most-logged one; on a tie, the most recent wins. '
              'Your streak counts consecutive days with at least '
              'one entry, counted back from today.',
        ),
        InfoSheetSection(
          icon: Icons.show_chart,
          heading: 'Intensity trend',
          body:
              'One point per day is that day’s average intensity '
              '(1–10). Days without an intensity are skipped, never '
              'counted as 0. A trend needs at least 4 days with '
              'data: the second half of the range is compared with '
              'the first, and a difference of 0.5 or more reads as '
              'Rising or Falling, otherwise Stable.',
        ),
        InfoSheetSection(
          icon: Icons.cloud_outlined,
          heading: 'Weather & mood',
          body:
              'Entries are grouped by the weather when they were '
              'logged: Sunny is clear or partly cloudy by day, '
              'Rainy is drizzle, rain, heavy rain or a storm, '
              'Cloudy–Foggy is cloudy, overcast, fog or snow, and '
              'Night is any weather after dark — Night always wins '
              'over the condition. Entries with no weather snapshot '
              'are left out of this section.',
        ),
        InfoSheetSection(
          icon: Icons.auto_awesome,
          heading: 'When insights appear',
          body:
              'Insights only fire when the numbers support them '
              '(at most 3). Pleasant evenings need at least 5 '
              'entries at 15–22°C between 5–9 PM, 10 entries '
              'overall, and Pur-Sukoon at least 10% more common '
              'there than overall. Rainy days need at least 5 rainy '
              'entries with one mood at 40% or more. Sunny days '
              'need at least 5 sunny entries with Khush or '
              'Pur-Sukoon at 60% or more. A brightest time slot '
              'needs at least 5 entries in that slot with 60% or '
              'more positive moods.',
        ),
        InfoSheetSection(
          icon: Icons.schedule_outlined,
          heading: 'Triggers & time of day',
          body:
              'Positive moods are Khush and Pur-Sukoon; stressful '
              'moods are Ghussa, Pareshan and Udaas; Thaka Hua is '
              'neutral and counted in neither column. Time slots '
              'are Morning 5–11 AM, Afternoon 11 AM–5 PM, Evening '
              '5–9 PM and Night 9 PM–5 AM. The best vs toughest '
              'time needs at least 3 entries in each slot compared.',
        ),
        InfoSheetSection(
          icon: Icons.share_outlined,
          heading: 'Share & export',
          body:
              'Share a summary card image for the selected range, '
              'or export all entries in range as a CSV spreadsheet.',
        ),
      ],
    );
  }

  Widget _header(Color ink, Color inkSoft, _ReportData? data) {
    // Title centred with the (i) info button top-right (the 40px
    // spacer on the left keeps it visually centred). The subtitle
    // stays — it is live data (entry count + range), not prose.
    return Row(
      children: [
        const SizedBox(width: 40),
        Expanded(
          child: Column(
            children: [
              Text(
                'Mood Report',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppFonts.jakarta(
                  color: _headerColor,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  shadows: _headerShadow,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                data == null
                    ? 'Your moods, turned into patterns.'
                    : '${data.total} ${data.total == 1 ? 'entry' : 'entries'} · '
                          '${_range.cardLabel}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: AppFonts.jakarta(
                  color: _headerColor.withValues(alpha: 0.9),
                  fontSize: 13,
                  shadows: _headerShadow,
                ),
              ),
            ],
          ),
        ),
        InfoButton(onPressed: _showReportInfo, ink: ink, theme: widget.theme),
      ],
    );
  }

  Widget _rangeSwitcher(Color ink, Color inkSoft) {
    final Color fill =
        widget.theme?.cardFill ?? Colors.white.withValues(alpha: 0.28);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: _ReportRange.values.map((range) {
          final bool selected = range == _range;
          return Expanded(
            child: GestureDetector(
              onTap: () => _setRange(range),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: selected ? _filledAccent : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  range.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppFonts.jakarta(
                    color: selected ? Colors.white : inkSoft,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _sectionTitle(String title, Color ink, [String? sub]) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.jakarta(
            color: ink,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        if (sub != null) ...[
          const SizedBox(height: 4),
          Text(
            sub,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(
              color: widget.theme?.textSecondary ?? MoodTheme.inkSoft,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }

  Widget _statRow(_ReportData data, Color ink, Color inkSoft) {
    final int streak = widget.logService!.currentStreak();
    return Row(
      children: [
        _statChip('${data.total}', 'entries', ink, inkSoft),
        const SizedBox(width: 10),
        _statChip('$streak', 'day streak', ink, inkSoft),
        const SizedBox(width: 10),
        _statChip(
          data.averageIntensity == null
              ? '—'
              : data.averageIntensity!.toStringAsFixed(1),
          'avg intensity',
          ink,
          inkSoft,
        ),
      ],
    );
  }

  Widget _statChip(String value, String label, Color ink, Color inkSoft) {
    return Expanded(
      child: GlassCard(
        frosted: false,
        accent: widget.accent,
        theme: widget.theme,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                softWrap: false,
                style: AppFonts.jakarta(
                  color: ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(color: inkSoft, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  // ----- Mood distribution donut -----

  List<_DonutArc> _donutArcs(_ReportData data) {
    final List<_DonutArc> arcs = <_DonutArc>[];
    double start = -math.pi / 2;
    for (final Mood mood in Mood.values) {
      final int count = data.counts[mood]!;
      if (count == 0 || data.total == 0) continue;
      final double sweep = count / data.total * math.pi * 2;
      // A hairline gap between slices (never a full gap — a 1-entry
      // slice in a small total still needs to read as a slice).
      final double gap = sweep > 0.12 ? 0.03 : 0.0;
      arcs.add(
        _DonutArc(mood: mood, start: start + gap / 2, sweep: sweep - gap),
      );
      start += sweep;
    }
    return arcs;
  }

  Widget _donutCard(
    _ReportData data,
    Color ink,
    Color inkSoft,
    Color inkFaint,
  ) {
    final List<_DonutArc> arcs = _donutArcs(data);
    final Mood? spotlight = _selectedMood ?? data.dominant;
    final int spotlightCount = spotlight == null ? 0 : data.counts[spotlight]!;
    final double spotlightShare = data.total > 0
        ? spotlightCount / data.total
        : 0;

    return GlassCard(
      accent: widget.accent,
      theme: widget.theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('MOOD DISTRIBUTION', ink),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              // Full 220px donut whenever it fits; shrink with the
              // card on narrow phones instead of forcing overflow.
              final double donutSize = constraints.maxWidth
                  .clamp(180.0, 220.0)
                  .toDouble();
              return Center(
                child: SizedBox(
                  width: donutSize,
                  height: donutSize,
                  child: GestureDetector(
                    onTapUp: (details) {
                      final Offset local = details.localPosition;
                      final Offset center = Offset(
                        donutSize / 2,
                        donutSize / 2,
                      );
                      final Offset d = local - center;
                      final double radius = d.distance;
                      final double scale = donutSize / 220;
                      // Only the ring itself is tappable (not the hole).
                      if (radius < 60 * scale || radius > 112 * scale) {
                        return;
                      }
                      double angle =
                          (math.atan2(d.dy, d.dx) + math.pi / 2) %
                          (math.pi * 2);
                      for (final _DonutArc arc in arcs) {
                        final double end = arc.start + arc.sweep;
                        // Arcs are stored from -pi/2; normalise to 0..2pi.
                        final double s =
                            (arc.start + math.pi / 2) % (math.pi * 2);
                        final double e = (end + math.pi / 2) % (math.pi * 2);
                        final bool inside = s <= e
                            ? angle >= s && angle <= e
                            : angle >= s || angle <= e;
                        if (inside) {
                          setState(() {
                            _selectedMood = _selectedMood == arc.mood
                                ? null
                                : arc.mood;
                          });
                          return;
                        }
                      }
                    },
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: _anim,
                          builder: (context, _) => CustomPaint(
                            size: Size(donutSize, donutSize),
                            painter: _DonutPainter(
                              arcs: arcs,
                              progress: _anim.value,
                              selected: _selectedMood,
                              lightScene: _lightScene,
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: donutSize * 0.58,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  spotlight == null
                                      ? '—'
                                      : spotlight.labelRoman,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: AppFonts.jakarta(
                                    color: ink,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  spotlight == null
                                      ? 'No entries'
                                      : '${_pct(spotlightShare)}% · '
                                            '$spotlightCount '
                                            '${spotlightCount == 1 ? 'entry' : 'entries'}',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: AppFonts.jakarta(
                                    color: inkSoft,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _selectedMood == null
                                      ? 'DOMINANT MOOD'
                                      : 'TAP AGAIN TO CLEAR',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: AppFonts.jakarta(
                                    color: inkFaint,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          ...Mood.values.map((mood) {
            final int count = data.counts[mood]!;
            final double share = data.total > 0 ? count / data.total : 0;
            final Color color = _moodMark(mood);
            final bool selected = _selectedMood == mood;
            final bool dimmed = _selectedMood != null && !selected;
            return GestureDetector(
              onTap: count == 0
                  ? null
                  : () => setState(() {
                      _selectedMood = selected ? null : mood;
                    }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: count == 0
                            ? color.withValues(alpha: 0.50)
                            : color.withValues(alpha: dimmed ? 0.4 : 1.0),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        mood.labelRoman,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.jakarta(
                          color: ink.withValues(alpha: dimmed ? 0.68 : 1.0),
                          fontSize: 14,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '$count',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.jakarta(
                        color: inkSoft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 52,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '${_pct(share)}%',
                          maxLines: 1,
                          softWrap: false,
                          textAlign: TextAlign.right,
                          style: AppFonts.jakarta(color: inkSoft, fontSize: 13),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ----- Intensity trend line -----

  Widget _trendCard(
    _ReportData data,
    Color ink,
    Color inkSoft,
    Color inkFaint,
  ) {
    final List<_DayPoint> points = data.intensityPoints;
    final String note;
    if (points.isEmpty) {
      note =
          'No intensity logged in this range yet — add an '
          'intensity when you log a mood and the trend appears here.';
    } else if (data.trend == null) {
      note =
          'Average intensity '
          '${data.averageIntensity!.toStringAsFixed(1)} / 10 across '
          '${points.length} ${points.length == 1 ? 'day' : 'days'} '
          'with intensity data. Log a few more days to see the trend direction.';
    } else {
      note =
          'Average intensity '
          '${data.averageIntensity!.toStringAsFixed(1)} / 10 — trend '
          '${data.trend!.toLowerCase()} (second half of the range vs '
          'the first half).';
    }

    return GlassCard(
      accent: widget.accent,
      theme: widget.theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('INTENSITY TREND', ink),
          const SizedBox(height: 16),
          if (points.isEmpty)
            Text(
              'No intensity data in this range yet.',
              style: AppFonts.jakarta(color: inkSoft, fontSize: 13),
            )
          else ...[
            SizedBox(
              height: 150,
              width: double.infinity,
              child: AnimatedBuilder(
                animation: _anim,
                builder: (context, _) => CustomPaint(
                  painter: _TrendLinePainter(
                    points: points,
                    progress: _anim.value,
                    lineColor: _accentMark,
                    labelColor: inkFaint,
                    ringColor: ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _shortDate(points.first.day),
                      maxLines: 1,
                      softWrap: false,
                      style: AppFonts.jakarta(color: inkFaint, fontSize: 11),
                    ),
                  ),
                ),
                if (points.length > 2)
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _shortDate(points[points.length ~/ 2].day),
                        maxLines: 1,
                        softWrap: false,
                        style: AppFonts.jakarta(color: inkFaint, fontSize: 11),
                      ),
                    ),
                  ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      _shortDate(points.last.day),
                      maxLines: 1,
                      softWrap: false,
                      style: AppFonts.jakarta(color: inkFaint, fontSize: 11),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text(
            note,
            style: AppFonts.jakarta(color: inkSoft, fontSize: 13, height: 1.45),
          ),
        ],
      ),
    );
  }

  String _shortDate(DateTime day) => '${day.day} ${_monthShort[day.month - 1]}';

  // ----- Weather vs. mood correlation -----

  Widget _weatherCard(
    _ReportData data,
    Color ink,
    Color inkSoft,
    Color inkFaint,
  ) {
    final int maxBucket = _WeatherBucket.values
        .map((b) => data.buckets[b]!.length)
        .fold(0, math.max);

    return GlassCard(
      frosted: false,
      accent: widget.accent,
      theme: widget.theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('WEATHER & MOOD', ink),
          const SizedBox(height: 14),
          if (data.insights.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color:
                    (widget.theme?.cardFill ??
                            Colors.white.withValues(alpha: 0.28))
                        .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                'Log a few more days to unlock insights — each '
                'insight needs at least 5 entries in the group it '
                'compares.',
                style: AppFonts.jakarta(
                  color: inkSoft,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            )
          else
            ...data.insights.map(
              (line) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.auto_awesome, color: _accentMark, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        line,
                        style: AppFonts.jakarta(
                          color: ink,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
          ..._WeatherBucket.values.map((bucket) {
            final List<MoodLogEntry> entries = data.buckets[bucket]!;
            final Mood? dominant = _dominantOf(entries);
            final double? avg = _avgIntensityOf(entries);
            final double fraction = maxBucket > 0
                ? entries.length / maxBucket
                : 0;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        bucket.icon,
                        color: bucket.colorOn(lightScene: _lightScene),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          bucket.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(
                            color: ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          dominant == null
                              ? '—'
                              : '${dominant.labelRoman} · ${entries.length} '
                                    '${entries.length == 1 ? 'entry' : 'entries'}'
                                    '${avg == null ? '' : ' · avg ${avg.toStringAsFixed(1)}'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: AppFonts.jakarta(color: inkSoft, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: fraction.clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: inkFaint.withValues(alpha: 0.25),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        bucket.colorOn(lightScene: _lightScene),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 10),
          Text(
            data.noWeatherCount == 0
                ? 'Every entry in this range has a weather snapshot.'
                : '${data.noWeatherCount} '
                      '${data.noWeatherCount == 1 ? 'entry' : 'entries'} '
                      'in this range had no weather snapshot and are '
                      'excluded from this section.',
            style: AppFonts.jakarta(color: inkFaint, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }

  // ----- Top triggers & activity tags -----

  Widget _tagsCard(_ReportData data, Color ink, Color inkSoft, Color inkFaint) {
    final bool hasTags =
        data.tagPositive.isNotEmpty || data.tagStressful.isNotEmpty;
    final List<MapEntry<String, int>> positive =
        data.tagPositive.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    final List<MapEntry<String, int>> stressful =
        data.tagStressful.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    return GlassCard(
      frosted: false,
      accent: widget.accent,
      theme: widget.theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('TOP TRIGGERS & ACTIVITIES', ink),
          const SizedBox(height: 14),
          if (!hasTags)
            Text(
              'No tagged entries in this range yet — add a tag when '
              'you log a mood and the patterns appear here.',
              style: AppFonts.jakarta(
                color: inkSoft,
                fontSize: 13,
                height: 1.45,
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _tagColumn(
                    'WITH POSITIVE MOODS',
                    positive,
                    _moodMark(Mood.khush),
                    ink,
                    inkSoft,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _tagColumn(
                    'WITH STRESSFUL MOODS',
                    stressful,
                    _moodMark(Mood.ghussa),
                    ink,
                    inkSoft,
                  ),
                ),
              ],
            ),
          if (data.tagNeutralCount > 0) ...[
            const SizedBox(height: 12),
            Text(
              'Thaka Hua is neutral — ${data.tagNeutralCount} tagged '
              '${data.tagNeutralCount == 1 ? 'entry' : 'entries'} with '
              'Thaka Hua are counted in neither column.',
              style: AppFonts.jakarta(
                color: inkFaint,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tagColumn(
    String title,
    List<MapEntry<String, int>> rows,
    Color color,
    Color ink,
    Color inkSoft,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.jakarta(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Text('—', style: AppFonts.jakarta(color: inkSoft, fontSize: 13))
        else
          ...rows
              .take(5)
              .map(
                (row) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(
                            color: ink,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '×${row.value}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.jakarta(
                          color: inkSoft,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ],
    );
  }

  // ----- Time-of-day pattern -----

  Widget _timeOfDayCard(
    _ReportData data,
    Color ink,
    Color inkSoft,
    Color inkFaint,
  ) {
    final int maxSlot = _TimeSlot.values
        .map((s) => data.slots[s]!.length)
        .fold(0, math.max);

    return GlassCard(
      frosted: false,
      accent: widget.accent,
      theme: widget.theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('TIME OF DAY', ink),
          const SizedBox(height: 14),
          ..._TimeSlot.values.map((slot) {
            final List<MoodLogEntry> entries = data.slots[slot]!;
            final Mood? dominant = _dominantOf(entries);
            final double fraction = maxSlot > 0 ? entries.length / maxSlot : 0;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 88,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            slot.label,
                            maxLines: 1,
                            softWrap: false,
                            style: AppFonts.jakarta(
                              color: ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          slot.hours,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(
                            color: inkFaint,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          dominant == null
                              ? '—'
                              : '${dominant.labelRoman} · ${entries.length}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: AppFonts.jakarta(color: inkSoft, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: fraction.clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: inkFaint.withValues(alpha: 0.25),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        dominant == null ? inkFaint : _moodMark(dominant),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 10),
          Text(
            data.bestSlotLine ??
                'Log a few more days to unlock this — the best vs '
                    'toughest time needs at least 3 entries in each '
                    'compared slot.',
            style: AppFonts.jakarta(color: inkSoft, fontSize: 13, height: 1.45),
          ),
        ],
      ),
    );
  }

  // ----- Share card + CSV export -----

  Widget _shareCard(_ReportData data, Color ink, Color inkSoft) {
    return GlassCard(
      frosted: false,
      accent: widget.accent,
      theme: widget.theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle('SHARE YOUR REPORT', ink),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _shareSummaryCard(data),
            icon: const Icon(Icons.share_outlined, size: 18),
            label: Text(
              'Share Summary Card',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: _filledAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _exporting ? null : () => _exportCsv(data),
            icon: _exporting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _accentMark,
                    ),
                  )
                : const Icon(Icons.download_outlined, size: 18),
            label: Text(
              _exporting ? 'Preparing CSV…' : 'Export CSV (${data.total})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: ink,
              side: BorderSide(color: ink.withValues(alpha: 0.55)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Opens the live preview sheet for the summary card (v1.4.0):
  /// the user sees the exact card, then taps Share Image or Save
  /// to Gallery. The PNG is rendered lazily by the sheet, only
  /// when Share/Save is tapped — opening the sheet itself is
  /// instant, so there is no "making your card" wait here.
  void _shareSummaryCard(_ReportData data) {
    final Mood? dominant = data.dominant;
    if (dominant == null) return;
    final String insightLine = data.insights.isNotEmpty
        ? data.insights.first
        : 'Every mood logged is a step toward knowing yourself.';
    // Top weather pattern = the biggest weather bucket in range
    // (null when no entry in range has a weather snapshot — the
    // card then shows no weather pill, never a fake pattern).
    _WeatherBucket? topBucket;
    int topCount = 0;
    for (final MapEntry<_WeatherBucket, List<MoodLogEntry>> entry
        in data.buckets.entries) {
      if (entry.value.length > topCount) {
        topCount = entry.value.length;
        topBucket = entry.key;
      }
    }
    final (WeatherCondition, bool)? topWeather = switch (topBucket) {
      _WeatherBucket.sunny => (WeatherCondition.clear, true),
      _WeatherBucket.rainy => (WeatherCondition.rain, true),
      _WeatherBucket.cloudyFoggy => (WeatherCondition.cloudy, true),
      _WeatherBucket.night => (WeatherCondition.clear, false),
      null => null,
    };
    final String summaryTitle = switch (_range) {
      _ReportRange.seven => 'Weekly Mood Summary',
      _ReportRange.thirty => 'Monthly Mood Summary',
      _ReportRange.all => 'All-Time Mood Summary',
    };
    // Deterministic quote for the dominant mood (first library
    // quote — real and attributed, same library as Home).
    final MoodQuote quote = moodQuotes[dominant]!.first;
    final String fileName = 'mood-weather-report-${_range.fileTag}.png';
    showShareCardPreview(
      context: context,
      card: ReportSummaryCard(
        dominantMood: dominant,
        summaryTitle: summaryTitle,
        totalEntries: data.total,
        streak: widget.logService!.currentStreak(),
        averageIntensity: data.averageIntensity,
        topMoods: data.topMoods,
        insightLine: insightLine,
        quote: quote,
        cityName: widget.cityName,
        topWeatherLabel: topBucket?.label,
        topWeatherCondition: topWeather?.$1,
        topWeatherIsDay: topWeather?.$2 ?? true,
      ),
      cardSize: const Size(kReportCardWidth, kReportCardHeight),
      fileName: fileName,
      shareText:
          'My mood report (${_range.cardLabel}): mostly '
          '${dominant.labelRoman}, ${data.total} entries, '
          '${widget.logService!.currentStreak()}-day streak.',
      subject: 'Mood Weather report',
      accent: widget.accent,
      theme: widget.theme,
    );
  }

  Future<void> _exportCsv(_ReportData data) async {
    setState(() => _exporting = true);
    try {
      final String csv = _buildCsv(data.entries);
      final String fileName = 'mood-weather-report-${_range.fileTag}.csv';
      final File file = File('${Directory.systemTemp.path}/$fileName');
      await file.writeAsString(csv);
      await Share.shareXFiles(
        <XFile>[XFile(file.path)],
        subject: 'Mood Weather report (${_range.cardLabel})',
        text:
            'My mood entries — ${_range.cardLabel} '
            '(${data.total} entries).',
        fileNameOverrides: <String>[fileName],
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export the CSV. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _buildCsv(List<MoodLogEntry> entries) {
    String cell(Object? value) {
      final String text = value?.toString() ?? '';
      if (text.contains(',') || text.contains('"') || text.contains('\n')) {
        return '"${text.replaceAll('"', '""')}"';
      }
      return text;
    }

    final StringBuffer out = StringBuffer();
    out.writeln(
      'Date,Time,Mood,Intensity (1-10),Tags,Note,Weather condition,'
      'Temperature (C),Humidity (%),Wind (km/h),City,Day or Night,Sample',
    );
    // Oldest first — a spreadsheet reads top to bottom.
    for (final MoodLogEntry e in entries.reversed) {
      final DateTime ts = e.timestamp;
      out.writeln(
        [
          cell(MoodLogService.dateKey(ts)),
          cell(
            '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}',
          ),
          cell(e.mood.labelRoman),
          cell(e.intensity),
          cell(e.tags.join('; ')),
          cell(e.note),
          cell(e.weatherCondition?.label),
          cell(e.temperatureC),
          cell(e.humidity),
          cell(e.windKmh),
          cell(e.city),
          cell(
            e.isDay == null
                ? ''
                : e.isDay!
                ? 'Day'
                : 'Night',
          ),
          cell(e.isSample ? 'Yes' : 'No'),
        ].join(','),
      );
    }
    return out.toString();
  }
}

const List<String> _monthShort = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Animated mood-distribution donut: one arc per mood with a
/// count, coloured by the mood's theme accent. The sweep grows
/// with [progress]; the selected slice draws thicker and the rest
/// fade, so a tap spotlights one mood.
class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.arcs,
    required this.progress,
    required this.selected,
    required this.lightScene,
  });

  final List<_DonutArc> arcs;
  final double progress;
  final Mood? selected;

  /// v1.12.1 — light scene arcs use each mood's filledAccent.
  final bool lightScene;

  /// Pre-allocated (v1.9.1): no Paint() per arc per frame.
  final Paint _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double scale = size.width / 220;
    final double radius = 78 * scale;
    for (final _DonutArc arc in arcs) {
      final bool isSelected = selected == arc.mood;
      final bool dimmed = selected != null && !isSelected;
      final MoodTheme arcTheme = MoodTheme.byMood[arc.mood]!;
      _paint
        ..color = (lightScene ? arcTheme.filledAccent : arcTheme.accent)
            .withValues(alpha: dimmed ? 0.35 : 1.0)
        ..strokeWidth = (isSelected ? 34 : 26) * scale;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        arc.start,
        arc.sweep * progress.clamp(0.0, 1.0),
        false,
        _paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.arcs != arcs ||
      old.progress != progress ||
      old.selected != selected ||
      old.lightScene != lightScene;
}

/// Smooth intensity trend line: one point per day (that day's
/// average intensity), joined with a Catmull-Rom curve, with a
/// soft area fill underneath. The line draws in from the left
/// with [progress]; days without intensity data have no point.
class _TrendLinePainter extends CustomPainter {
  _TrendLinePainter({
    required this.points,
    required this.progress,
    required this.lineColor,
    required this.labelColor,
    required this.ringColor,
  });

  final List<_DayPoint> points;
  final double progress;
  final Color lineColor;
  final Color labelColor;

  /// v1.12.1 — dot ring in the scene ink (was white, invisible
  /// on light glass).
  final Color ringColor;

  /// Pre-allocated paints + cached area gradient / grid labels
  /// (v1.9.1): the draw-in animation repaints every frame, so
  /// paint() must not allocate Paints, shaders or TextPainters.
  final Paint _gridPaint = Paint()..strokeWidth = 1;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _linePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _dotPaint = Paint();
  final Paint _dotRingPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final Path _linePath = Path();
  final Path _fillPath = Path();
  Rect? _gradientRect;
  Color? _gradientColor;
  final Map<String, TextPainter> _labelCache = <String, TextPainter>{};

  TextPainter _label(String text) {
    return _labelCache.putIfAbsent(
      '$text-${labelColor.toARGB32()}',
      () => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(color: labelColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const double topPad = 12;
    const double bottomPad = 10;
    const double sidePad = 10;
    final double plotHeight = size.height - topPad - bottomPad;
    final double plotWidth = size.width - sidePad * 2;

    double yFor(double value) => topPad + (1 - (value - 1) / 9) * plotHeight;

    // Gridlines at 1 / 5 / 10 with tiny labels.
    _gridPaint.color = labelColor.withValues(alpha: 0.55);
    for (final double level in <double>[1, 5, 10]) {
      final double y = yFor(level);
      canvas.drawLine(
        Offset(sidePad, y),
        Offset(size.width - sidePad, y),
        _gridPaint,
      );
      _label(level.toInt().toString()).paint(canvas, Offset(0, y - 5));
    }

    Offset pointAt(int i) {
      final double x = points.length == 1
          ? sidePad + plotWidth / 2
          : sidePad + plotWidth * i / (points.length - 1);
      return Offset(x, yFor(points[i].average.clamp(1.0, 10.0)));
    }

    // Smooth path through the points (Catmull-Rom → cubic).
    final Path linePath = _linePath..reset();
    linePath.moveTo(pointAt(0).dx, pointAt(0).dy);
    for (int i = 0; i < points.length - 1; i++) {
      final Offset p0 = pointAt(i == 0 ? 0 : i - 1);
      final Offset p1 = pointAt(i);
      final Offset p2 = pointAt(i + 1);
      final Offset p3 = pointAt(
        i + 2 < points.length ? i + 2 : points.length - 1,
      );
      linePath.cubicTo(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
        p2.dx,
        p2.dy,
      );
    }

    final double revealWidth = size.width * progress.clamp(0.0, 1.0);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, revealWidth, size.height));

    // Soft area fill under the line. The gradient shader is
    // cached and rebuilt only when size/colour change (v1.9.1).
    final Path fillPath = _fillPath
      ..reset()
      ..addPath(linePath, Offset.zero)
      ..lineTo(pointAt(points.length - 1).dx, size.height - bottomPad)
      ..lineTo(pointAt(0).dx, size.height - bottomPad)
      ..close();
    final Rect gradientRect = Rect.fromLTWH(0, topPad, size.width, plotHeight);
    if (_gradientRect != gradientRect || _gradientColor != lineColor) {
      _gradientRect = gradientRect;
      _gradientColor = lineColor;
      _fillPaint.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.25),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(gradientRect);
    }
    canvas.drawPath(fillPath, _fillPaint);
    _linePaint.color = lineColor;
    canvas.drawPath(linePath, _linePaint);
    _dotPaint.color = lineColor;
    _dotRingPaint.color = ringColor;
    for (int i = 0; i < points.length; i++) {
      final Offset p = pointAt(i);
      canvas.drawCircle(p, 4.5, _dotPaint);
      canvas.drawCircle(p, 4.5, _dotRingPaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TrendLinePainter old) =>
      old.points != points ||
      old.progress != progress ||
      old.lineColor != lineColor ||
      old.labelColor != labelColor ||
      old.ringColor != ringColor;
}
