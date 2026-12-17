import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../data/mood_quotes.dart';
import '../models/mood.dart';
import '../services/audio_coordinator.dart';
import '../services/mood_log_service.dart';
import '../services/user_profile_service.dart';
import '../services/weather_service.dart';
import '../services/weekly_report.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/forecast_strip.dart';
import '../widgets/glass_card.dart';
import '../widgets/liquid_orb_hero.dart';
import '../widgets/mood_orb.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/scroll_activity.dart';
import '../widgets/weather_chip.dart';
import '../widgets/weekly_report_card.dart';

/// Home screen (v3) — the reference image, rebuilt with real assets.
///
/// v4.5 — compact first screen: the hero orb is 24% of the screen
/// height, the greeting / stats / quote paddings are tightened, and
/// the mood orbs are 70 px, so ALL 6 mood orbs sit above the bottom
/// navigation bar with zero scrolling on standard mobile screens.
/// The feeling card, weekly report and share button below still
/// scroll, exactly as before.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.selected,
    required this.theme,
    required this.greeting,
    required this.quote,
    required this.snapshot,
    required this.loadingWeather,
    required this.weatherError,
    required this.forecast,
    required this.logDays,
    required this.logUnavailable,
    required this.onSelectMood,
    required this.onNextQuote,
    required this.onReloadWeather,
    required this.onOpenCitySearch,
    required this.onShare,
    this.temperatureUnit = TemperatureUnit.celsius,
    this.breathingMode = false,
    required this.onToggleBreathing,
    required this.onLongPressOrb,
    this.showRescueCard = false,
    this.rescueTilawatTitle = '',
    this.rescueTilawatId,
    this.audioStateListenable,
    required this.onRescueBreathe,
    required this.onRescueTilawat,
    required this.onDismissRescue,
    this.admireMode = false,
    this.onAdmireStart,
    this.onAdmireEnd,
    this.heroKey,
  });

  final Mood selected;
  final MoodTheme theme;
  final String greeting;
  final MoodQuote quote;
  final WeatherSnapshot? snapshot;
  final bool loadingWeather;
  final bool weatherError;
  final List<ForecastDay>? forecast;
  final List<MoodLogDay>? logDays;
  final bool logUnavailable;
  final void Function(Mood mood) onSelectMood;
  final VoidCallback onNextQuote;
  final VoidCallback onReloadWeather;
  final VoidCallback onOpenCitySearch;
  final VoidCallback onShare;

  /// Temperature unit (v1.0.0 — Settings). The Home weather pill
  /// converts its Celsius snapshot at display time only.
  final TemperatureUnit temperatureUnit;

  /// v1.5.0 — guided 4-7-8 breathing mode: the centre orb runs
  /// the breathing scale cycle (state lives in the shell).
  /// Long-press the orb or tap the small "Breathe" pill below it
  /// to enter; tap "Exit" to leave.
  final bool breathingMode;

  /// Toggles breathing mode (Breathe pill / Exit pill).
  final VoidCallback onToggleBreathing;

  /// Long-press on the centre orb — starts breathing mode.
  final VoidCallback onLongPressOrb;

  /// v1.5.0 — Mood Rescue card: true only for Udaas, Ghussa and
  /// Pareshan, and only until dismissed once this session (the
  /// shell owns the dismissed set).
  final bool showRescueCard;

  /// Title of the mood-matched recitation for the Rescue card's
  /// play button (e.g. 'Surah Ad-Duha').
  final String rescueTilawatTitle;

  /// Registry id of the rescue Tilawat, for its loading/playing
  /// state (v1.15.0).
  final String? rescueTilawatId;

  /// Coordinator playback state; only the rescue card listens,
  /// so audio changes never rebuild the whole Home screen.
  final ValueListenable<AudioPlaybackState>? audioStateListenable;

  /// Rescue card: "1-Min Breathing" — starts breathing mode and
  /// auto-exits after ~1 minute.
  final VoidCallback onRescueBreathe;

  /// Rescue card: "Play Recommended Tilawat" — starts the
  /// mood-matched recitation via the coordinator's normal
  /// manual-play path.
  final VoidCallback onRescueTilawat;

  /// Rescue card dismissed (X or swipe) — never reappears for
  /// this mood in the same session.
  final VoidCallback onDismissRescue;

  /// v1.9.0 — hold-to-admire: true while the user press-and-
  /// holds the eye button. Every foreground element except
  /// the centre orb (and the scene behind everything) fades
  /// out over 250 ms and stops taking touches; releasing the
  /// finger fades it all back. State lives in the shell, which
  /// also fades the AppBar, audio pill and bottom nav.
  final bool admireMode;

  /// Press-and-hold started on the eye icon (top-right).
  final VoidCallback? onAdmireStart;

  /// Long-press released or cancelled (v1.9.0) — UI returns.
  final VoidCallback? onAdmireEnd;

  /// v1.9.0 — spotlight target for step 2 of the quick feature
  /// tour (the centre 3D liquid orb). Owned by the shell.
  final GlobalKey? heroKey;

  /// v4.12 — a subtle dark drop shadow keeps text crisp over the
  /// dark storm valley (and the other dark scenes: Thaka Hua,
  /// Ghussa). Light scenes keep plain text — a dark shadow under
  /// dark ink would look muddy.
  List<Shadow>? get _textShadow => theme.isDarkScene
      ? const <Shadow>[
          Shadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 1)),
        ]
      : null;

  /// v1.9.0 — hold-to-admire fade: foreground UI fades out over
  /// 250 ms while the user holds the eye button, and ignores
  /// touches while hidden so invisible buttons can never be
  /// tapped. At rest (opacity 1) this costs nothing — the
  /// layout, sizes and animations are exactly as before.
  Widget _fade(Widget child) {
    return IgnorePointer(
      ignoring: admireMode,
      child: AnimatedOpacity(
        opacity: admireMode ? 0.0 : 1.0,
        duration: const Duration(milliseconds: 250),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // v1.13.0 — hold-to-admire lives ONLY on the small eye
    // button (top-right, outside the scrollable area). The old
    // full-screen long-press GestureDetector competed with
    // vertical drag scrolling and made Home feel stuck.
    return Stack(
      children: [
        SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: kLightScrollPhysics,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Personalised greeting. Uses the header colour —
                // crisp white on Udaas, where the storm clouds cover
                // the top of the screen. v4.9 — a subtle drop shadow
                // keeps it crisp over the richer Khush dawn sky.
                _fade(
                  Text(
                    greeting,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.jakarta(
                      color: theme.headerTextColor.withValues(alpha: 0.92),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      // v1.12.1 — the Khush/Pur-Sukoon header colour
                      // is ivory over a bright sky, so light scenes
                      // get a strong shadow (black 0.45, blur 12);
                      // dark scenes keep the subtle one.
                      shadows: theme.isDarkScene
                          ? const <Shadow>[
                              Shadow(
                                color: Color(0x40000000),
                                blurRadius: 6,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : const <Shadow>[
                              Shadow(
                                color: Color(0x73000000),
                                blurRadius: 12,
                                offset: Offset(0, 1),
                              ),
                            ],
                    ),
                  ).animate().fadeIn(duration: 500.ms),
                ),
                // v4.5 — tightened: 4 px (was 6 px).
                const SizedBox(height: 4),
                // Big 3D liquid orb hero, live-weather chip overlapping
                // its bottom-right corner. v4.5 — the hero is 24% of
                // the screen height (~203 px on a 390x844 phone).
                // v1.5.0 — long-press the orb to start guided 4-7-8
                // breathing; the small pill below it does the same.
                Center(
                  child: PauseOnScroll(
                    child: GestureDetector(
                      key: heroKey,
                      onLongPress: () {
                        unawaited(HapticFeedback.mediumImpact());
                        onLongPressOrb();
                      },
                      child: LiquidOrbHero(
                        mood: selected,
                        theme: theme,
                        // v1.9.0 — the orb itself stays in admire
                        // mode; its weather chip is UI, so it fades.
                        chip: _fade(_weatherChip()),
                        breathing: breathingMode,
                      ),
                    ),
                  ),
                ),
                // v1.5.0 — compact Breathe / Exit pill under the orb
                // (28 px, so the orb grid below still fits above the
                // bottom nav with zero scrolling — v4.5 constraint).
                _fade(
                  Center(
                    child: _BreathePill(
                      breathing: breathingMode,
                      theme: theme,
                      onTap: onToggleBreathing,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                // Humidity + wind, only when the numbers are live, with
                // refresh + city search beside them.
                _fade(
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (snapshot != null && snapshot!.isLive)
                          Flexible(
                            child: Text(
                              snapshot!.details,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.jakarta(
                                // v1.12.1 — direct on artwork: secondary,
                                // not faint.
                                color: theme.textSecondary,
                                fontSize: 12,
                                shadows: _textShadow,
                              ),
                            ),
                          ),
                        _iconButton(
                          icon: Icons.refresh,
                          tooltip: 'Refresh live weather',
                          onPressed: loadingWeather ? null : onReloadWeather,
                        ),
                        _iconButton(
                          icon: Icons.search,
                          tooltip: 'Change city',
                          onPressed: onOpenCitySearch,
                        ),
                      ],
                    ),
                  ),
                ),
                // v4.5 — tightened: 6 px (was 10 px).
                const SizedBox(height: 6),
                // Quote — tap for the next one (v1.3.0: frosted-glass
                // quote card, adaptive per scene — see [_QuoteCard]).
                // Tap cycles the quote; admire mode lives only
                // on the eye icon, never on this card.
                _fade(
                  GestureDetector(
                    onTap: onNextQuote,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 400),
                      transitionBuilder: (child, animation) =>
                          FadeTransition(opacity: animation, child: child),
                      child: _QuoteCard(
                        key: ValueKey<String>(quote.text),
                        quote: quote,
                        theme: theme,
                      ),
                    ),
                  ),
                ),
                // v4.5 — tightened: 2 px (was 4 px).
                const SizedBox(height: 2),
                _fade(
                  Text(
                    'Tap the quote for another one',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.jakarta(
                      // v1.12.1 — direct on artwork: secondary.
                      color: theme.textSecondary,
                      fontSize: 12,
                      shadows: _textShadow,
                    ),
                  ),
                ),
                // v4.5 — tightened: 12 px (was 20 px).
                const SizedBox(height: 12),
                _fade(
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'HOW ARE YOU FEELING TODAY?',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      style: AppFonts.jakarta(
                        color: theme.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.5,
                        shadows: _textShadow,
                      ),
                    ),
                  ),
                ),
                // v4.5 — tightened: 10 px (was 16 px).
                const SizedBox(height: 10),
                // Mood selector — 6 real 3D orb images, 3 x 2.
                // v1.14.0: cell width comes from LayoutBuilder
                // ((availableWidth - spacing) / 3); the orb keeps
                // its original proportion of the cell, clamped so
                // compact phones shrink it and large phones do
                // not balloon it. Row extent is intrinsic
                // (orb + gap + label), never an aspect ratio that
                // can starve the label.
                _fade(
                  // v1.9.1 perf: the orb grid (float animations +
                  // labels) repaints isolated from the rest of
                  // the foreground; each orb already has its own
                  // boundary inside MoodOrb.
                  PauseOnScroll(
                    child: RepaintBoundary(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final double cellWidth =
                              (constraints.maxWidth - 16) / 3;
                          final double orbSize = (cellWidth * 0.69).clamp(
                            60.0,
                            76.0,
                          );
                          return GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 3,
                                      mainAxisSpacing: 10,
                                      crossAxisSpacing: 8,
                                      // Orb + 6 px gap + label line,
                                      // with headroom at 1.15 scale.
                                      mainAxisExtent: orbSize + 30,
                                    ),
                                itemCount: Mood.values.length,
                                itemBuilder: (context, index) {
                                  final mood = Mood.values[index];
                                  return MoodOrb(
                                    mood: mood,
                                    screenTheme: theme,
                                    selected: mood == selected,
                                    onTap: () => onSelectMood(mood),
                                    floatDelay: Duration(
                                      milliseconds: index * 200,
                                    ),
                                    size: orbSize,
                                  );
                                },
                              )
                              .animate()
                              .fadeIn(delay: 200.ms)
                              .slideY(begin: 0.05, end: 0, duration: 500.ms);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // Feeling card + 7-day forecast strip (mockup).
                _fade(_feelingCard()),
                // v1.5.0 — Mood Rescue card: only for Udaas, Ghussa
                // and Pareshan, below the feeling card (never between
                // the hero and the orb grid — v4.5 layout rule).
                if (showRescueCard) ...[
                  const SizedBox(height: 16),
                  _fade(
                    audioStateListenable == null
                        ? _MoodRescueCard(
                            mood: selected,
                            tilawatTitle: rescueTilawatTitle,
                            theme: theme,
                            onBreathe: onRescueBreathe,
                            onPlayTilawat: onRescueTilawat,
                            onDismiss: onDismissRescue,
                          )
                        : ValueListenableBuilder<AudioPlaybackState>(
                            valueListenable: audioStateListenable!,
                            builder: (context, audioState, _) {
                              return _MoodRescueCard(
                                mood: selected,
                                tilawatTitle: rescueTilawatTitle,
                                theme: theme,
                                isLoading:
                                    audioState.loading &&
                                    audioState.loadingTrackId ==
                                        rescueTilawatId,
                                isPlaying:
                                    audioState.playing &&
                                    audioState.trackId == rescueTilawatId,
                                onBreathe: onRescueBreathe,
                                onPlayTilawat: onRescueTilawat,
                                onDismiss: onDismissRescue,
                              );
                            },
                          ),
                  ),
                ],
                const SizedBox(height: 16),
                // Weekly report — real shares of logged days (Phase 5).
                _fade(_weeklyReportSection()),
                const SizedBox(height: 16),
                // Share button (Phase 4): renders the mood card to PNG
                // and opens the platform share sheet.
                _fade(
                  _ShareButton(
                    onTap: onShare,
                    accent: theme.accent,
                    theme: theme,
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
        // Dedicated admire button — press & hold to fade the UI
        // and view the full atmosphere; release to bring it back.
        Positioned(
          top: 4,
          right: 12,
          child: Tooltip(
            message: 'Press & hold the eye icon to view full atmosphere',
            child: GestureDetector(
              onLongPressStart: (_) => onAdmireStart?.call(),
              onLongPressEnd: (_) => onAdmireEnd?.call(),
              onLongPressCancel: () => onAdmireEnd?.call(),
              child: AnimatedOpacity(
                opacity: admireMode ? 0.35 : 1.0,
                duration: const Duration(milliseconds: 250),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.chipFill.withValues(
                      alpha: (theme.chipFill.a + 0.25).clamp(0.0, 0.88),
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.visibility_outlined,
                    color: theme.textPrimary,
                    size: 19,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// "Feeling: (mood) — (feeling)" card with the 7-day forecast
  /// strip underneath, as in the mockup. The strip hides when the
  /// forecast could not be loaded (never faked).
  Widget _feelingCard() {
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Feeling: ${selected.labelRoman} — ${selected.feeling}',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(
              color: theme.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              shadows: _textShadow,
            ),
          ),
          const SizedBox(height: 14),
          if (forecast != null && forecast!.isNotEmpty)
            ForecastStrip(days: forecast!, accent: theme.accent, theme: theme)
          else
            Text(
              'The 7-day forecast could not be loaded.',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: theme.textSecondary,
                fontSize: 13,
                shadows: _textShadow,
              ),
            ),
        ],
      ),
    );
  }

  /// Weekly report section: the real report once the log is loaded,
  /// matching the log section's loading / unavailable states.
  Widget _weeklyReportSection() {
    if (logDays != null) {
      return WeeklyReportCard(
        report: WeeklyReport(logDays!),
        accent: theme.accent,
        theme: theme,
      );
    }
    if (logUnavailable) {
      return PlaceholderCard(
        icon: Icons.bar_chart_outlined,
        title: 'WEEKLY REPORT',
        message:
            'The weekly report needs the mood log, which could not be '
            'opened on this device.',
        theme: theme,
      );
    }
    return PlaceholderCard(
      icon: Icons.bar_chart_outlined,
      title: 'WEEKLY REPORT',
      message: 'Opening your mood log…',
      theme: theme,
    );
  }

  /// Chip for the current weather state: loading placeholder, live
  /// snapshot, or the honest unavailable state.
  Widget _weatherChip() {
    if (snapshot != null) {
      return WeatherChip(
        snapshot: snapshot!,
        theme: theme,
        temperatureUnit: temperatureUnit,
      );
    }
    if (weatherError) {
      return WeatherUnavailableChip(onRetry: onReloadWeather, theme: theme);
    }
    // Loading: an hourglass — never a made-up temperature or city.
    return WeatherLoadingChip(theme: theme);
  }

  Widget _iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    // v4.5 — compact 32 px buttons (was the 48 px default), so
    // the weather stats row stays slim and the orbs fit above
    // the bottom nav.
    return IconButton(
      icon: Icon(icon, color: theme.textPrimary, size: 20),
      tooltip: tooltip,
      onPressed: onPressed,
      padding: const EdgeInsets.all(4),
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
    );
  }
}

/// v1.5.0 — compact "Breathe" / "Exit" pill under the centre
/// orb. Tapping it toggles guided 4-7-8 breathing mode; long-
/// pressing the orb does the same. One light haptic per tap.
class _BreathePill extends StatelessWidget {
  const _BreathePill({
    required this.breathing,
    required this.theme,
    required this.onTap,
  });

  final bool breathing;
  final MoodTheme theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        unawaited(HapticFeedback.lightImpact());
        onTap();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 28),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          // v1.12.1 — idle pill is theme glass (the old white
          // 0.14 fill + white text was invisible on the light
          // Khush/Pur-Sukoon scenes); breathing fills with the
          // deepened accent so the white label stays readable.
          color: breathing
              ? theme.filledAccent
              : theme.chipFill.withValues(
                  alpha: (theme.chipFill.a + 0.25).clamp(0.0, 0.88),
                ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: breathing ? theme.filledAccent : theme.chipBorder,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              breathing ? Icons.close : Icons.self_improvement_outlined,
              color: breathing ? Colors.white : theme.textPrimary,
              size: 15,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                breathing ? 'Exit breathing' : 'Breathe · 4-7-8',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: breathing ? Colors.white : theme.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// v1.5.0 — "Mood Rescue" mini-card, shown only for Udaas,
/// Ghussa and Pareshan. Frosted glass (same [GlassCard] as the
/// feeling card above it), dismissible via the X or a horizontal
/// swipe; once dismissed it never reappears for that mood in the
/// same session (the shell owns the dismissed set).
///
/// Two one-tap actions:
/// - "1-Min Breathing" — launches the breathing orb immediately
///   (auto-exits after ~1 minute).
/// - `Play <Tilawat>` — starts the mood-matched recitation via
///   the coordinator's normal manual-play path, so ducking and
///   the pill state stay correct.
class _MoodRescueCard extends StatelessWidget {
  const _MoodRescueCard({
    required this.mood,
    required this.tilawatTitle,
    required this.theme,
    this.isLoading = false,
    this.isPlaying = false,
    required this.onBreathe,
    required this.onPlayTilawat,
    required this.onDismiss,
  });

  final Mood mood;
  final String tilawatTitle;
  final MoodTheme theme;

  /// Rescue Tilawat is loading / playing (v1.15.0 spinner).
  final bool isLoading;
  final bool isPlaying;
  final VoidCallback onBreathe;
  final VoidCallback onPlayTilawat;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey<String>('rescue-${mood.id}'),
      direction: DismissDirection.horizontal,
      onDismissed: (_) => onDismiss(),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Icon(Icons.close, color: Colors.white54),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Icon(Icons.close, color: Colors.white54),
      ),
      child: GlassCard(
        frosted: false,
        accent: theme.accent,
        theme: theme,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.spa_outlined, color: theme.textPrimary, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mood Rescue',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.jakarta(
                      color: theme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    unawaited(HapticFeedback.lightImpact());
                    onDismiss();
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close,
                      color: theme.textSecondary,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Feeling ${mood.labelRoman}? Take a minute — '
              'breathe with the orb, or listen to $tilawatTitle.',
              style: AppFonts.jakarta(
                color: theme.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _RescueAction(
                    label: '1-Min Breathing',
                    icon: Icons.self_improvement_outlined,
                    filled: true,
                    // v1.12.1 — deepened accent: white label on the
                    // pale raw accent failed contrast.
                    accent: theme.filledAccent,
                    onTap: onBreathe,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _RescueAction(
                    label: isLoading
                        ? 'Loading…'
                        : isPlaying
                        ? 'Pause $tilawatTitle'
                        : 'Play $tilawatTitle',
                    icon: isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.menu_book_outlined,
                    isLoading: isLoading,
                    filled: false,
                    accent: theme.accent,
                    onTap: onPlayTilawat,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One Rescue action button — filled accent for breathing,
/// outlined glass for Tilawat.
class _RescueAction extends StatelessWidget {
  const _RescueAction({
    required this.label,
    required this.icon,
    this.isLoading = false,
    required this.filled,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isLoading;
  final bool filled;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        unawaited(HapticFeedback.lightImpact());
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: BoxDecoration(
          color: filled ? accent : Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: filled
              ? null
              : Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1,
                ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            else
              Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Glossy liquid-glass share pill (v3 spec: borderRadius 40, share
/// icon, "Share Mood & Weather Card", right chevron). Tapping it
/// renders the mood card to PNG and opens the platform share sheet.
class _ShareButton extends StatelessWidget {
  const _ShareButton({
    required this.onTap,
    required this.accent,
    required this.theme,
  });

  final VoidCallback onTap;

  /// Active mood's accent colour (v3.1) — share pill border tint.
  final Color accent;

  /// Active mood's theme (v4) — adaptive text + glass.
  final MoodTheme theme;

  /// v4.12 — same dark-scene drop shadow as the home screen
  /// texts, so the share label stays crisp over the dark storm
  /// valley (and the other dark scenes).
  List<Shadow>? get _textShadow => theme.isDarkScene
      ? const <Shadow>[
          Shadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 1)),
        ]
      : null;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // v1.5.0 — one light pulse per button press.
        unawaited(HapticFeedback.lightImpact());
        onTap();
      },
      child: GlassCard(
        borderRadius: 40,
        accent: accent,
        theme: theme,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.share_outlined, color: theme.textPrimary, size: 20),
            const SizedBox(width: 10),
            // Flexible + ellipsis (v4.5): on a narrow screen
            // (or with a large system font) the label must
            // shrink instead of overflowing the pill.
            Flexible(
              child: Text(
                'Share Mood & Weather Card',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jakarta(
                  color: theme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  shadows: _textShadow,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, color: theme.textPrimary, size: 20),
          ],
        ),
      ),
    );
  }
}

/// Frosted-glass quote card (v1.3.0; fixed-place one-language
/// layout v1.8.0).
///
/// `ClipRRect` borderRadius 18 + faux-glass gradient fill
/// (v1.13.0 — no real-time backdrop blur).
/// Bright scenes (Khush, Pur-Sukoon) get warm white glass
/// (white 0.45) with dark charcoal text (#1E1926); dark scenes
/// (Udaas, Ghussa, Thaka Hua, Pareshan) get dark glass
/// (black 0.48) with off-white text (#F8F6FC) — every word and
/// the author name stay 100% readable on every mood.
///
/// ONE language only (v1.8.0): an Urdu couplet shows ONLY the
/// Urdu script (RTL — Noto Nastaliq Urdu via google_fonts,
/// v1.5.0; falls back to the system font offline) + author; an
/// English quote shows ONLY the English text + author. No Roman
/// transliteration, no meaning line stacked underneath.
///
/// Stable place (v1.8.0, min-height since v1.14.0): the card
/// keeps a [minHeight] floor so normal quotes never move the
/// mood orbs below, but it grows instead of clipping when a
/// long quote meets a narrow screen or larger text. Long
/// English quotes still scale their font down; a line cap with
/// ellipsis remains the hard safety net.
class _QuoteCard extends StatelessWidget {
  const _QuoteCard({super.key, required this.quote, required this.theme});

  final MoodQuote quote;
  final MoodTheme theme;

  /// Minimum card height (v1.14.0 — was a fixed 136 px height;
  /// the card now grows rather than clipping long quotes).
  static const double minHeight = 136;

  /// English font size by quote length, so even the longest
  /// quote in the library fits the fixed card (v1.8.0).
  double get _englishFontSize {
    final int length = quote.text.length;
    if (length <= 70) return 17;
    if (length <= 120) return 15;
    if (length <= 170) return 13.5;
    return 12;
  }

  @override
  Widget build(BuildContext context) {
    final bool bright = !theme.isDarkScene;
    final Color textColor = bright
        ? const Color(0xFF1E1926)
        : const Color(0xFFF8F6FC);
    // v1.13.0 faux glass: gradient fill slightly stronger than
    // the old blurred fill (white 0.45 / black 0.48) so quote
    // contrast is unchanged without the blur.
    final List<Color> fillColors = bright
        ? <Color>[
            Colors.white.withValues(alpha: 0.58),
            Colors.white.withValues(alpha: 0.48),
          ]
        : <Color>[
            Colors.black.withValues(alpha: 0.58),
            Colors.black.withValues(alpha: 0.50),
          ];
    final Color border = bright
        ? Colors.white.withValues(alpha: 0.55)
        : Colors.white.withValues(alpha: 0.25);

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: minHeight),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: fillColors,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border, width: 1),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (quote.hasUrdu)
                Text(
                  quote.urduText!,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  // v1.5.0 — Noto Nastaliq Urdu (line height 1.8
                  // for the tall sloping script).
                  style: AppFonts.notoNastaliqUrdu(
                    color: textColor,
                    fontSize: 17,
                    height: 1.8,
                  ),
                )
              else
                Text(
                  '"${quote.text}"',
                  textAlign: TextAlign.center,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.playfairItalic(
                    color: textColor,
                    fontSize: _englishFontSize,
                    height: 1.4,
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                '— ${quote.author}',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jakarta(
                  color: textColor.withValues(alpha: 0.85),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
