import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/mood_log_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/info_sheet.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/scroll_activity.dart';

/// Report page (v1.18.0 — simplified): ONLY the mood
/// distribution donut + the time-of-day pattern, both driven by
/// the timeframe switcher (7 days / 30 days / all time), all
/// computed from the user's REAL logged entries
/// ([MoodLogService.allRichEntries]). Trend chart, weather
/// buckets/insights, tag analytics, share card, CSV export and
/// the weekly summary were removed in v1.18.0 (originals in
/// extra/originals-full/).
///
/// * Donut: tap a slice or legend row to spotlight that mood.
/// * Time of day: Morning 5–11 / Afternoon 11–17 / Evening
///   17–21 / Night 21–5, with the best vs toughest line.
///
/// Sample entries count like any other entry — they are the seed
/// data that makes the charts alive; the Log page already
/// explains (and removes) them.
class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.logService,
    required this.logDays,
    required this.logUnavailable,
    required this.accent,
    this.theme,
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

  /// "Last 7 days" style label for the header subtitle.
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

/// Analytics for the selected range: donut counts + time-of-day
/// slots, computed once per build from the entries in range.
class _ReportData {
  _ReportData({
    required this.counts,
    required this.total,
    required this.dominant,
    required this.slots,
    required this.bestSlotLine,
  });

  final Map<Mood, int> counts;
  final int total;

  /// Most-logged mood in range, or null when there are no entries.
  final Mood? dominant;

  final Map<_TimeSlot, List<MoodLogEntry>> slots;

  /// "You feel best … / toughest …" line, or null when the slots
  /// are too thin (fewer than 3 entries in the compared slots).
  final String? bestSlotLine;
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

/// Computes the donut + time-of-day numbers from [entries]
/// (already filtered to the selected range, newest first).
_ReportData _compute(List<MoodLogEntry> entries) {
  final int total = entries.length;
  final Map<Mood, int> counts = <Mood, int>{
    for (final Mood m in Mood.values) m: 0,
  };
  for (final MoodLogEntry e in entries) {
    counts[e.mood] = counts[e.mood]! + 1;
  }
  final Mood? dominant = _dominantOf(entries);

  final Map<_TimeSlot, List<MoodLogEntry>> slots =
      <_TimeSlot, List<MoodLogEntry>>{
        for (final _TimeSlot s in _TimeSlot.values) s: <MoodLogEntry>[],
      };
  for (final MoodLogEntry e in entries) {
    slots[_slotFor(e.timestamp)]!.add(e);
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

  return _ReportData(
    counts: counts,
    total: total,
    dominant: dominant,
    slots: slots,
    bestSlotLine: bestSlotLine,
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
              _donutCard(data, ink, inkSoft, inkFaint),
              const SizedBox(height: 16),
              _timeOfDayCard(data, ink, inkSoft, inkFaint),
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
              'most-logged one; on a tie, the most recent wins.',
        ),
        InfoSheetSection(
          icon: Icons.schedule_outlined,
          heading: 'Time of day',
          body:
              'Positive moods are Khush and Pur-Sukoon; stressful '
              'moods are Ghussa, Pareshan and Udaas; Thaka Hua is '
              'neutral and counted in neither column. Time slots '
              'are Morning 5–11 AM, Afternoon 11 AM–5 PM, Evening '
              '5–9 PM and Night 9 PM–5 AM. The best vs toughest '
              'time needs at least 3 entries in each slot compared.',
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
}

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
