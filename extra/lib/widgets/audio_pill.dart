import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/audio_coordinator.dart';
import '../theme/mood_theme.dart';
import 'scroll_activity.dart';

/// Header audio pill (v1.2.0; v1.2.1 pill-overflow fix) — the single
/// audio control in the top bar, replacing the old standalone music
/// button. Lives in the AppBar's bottom row on the Home and Weather
/// tabs (see [AudioPillBar]).
///
/// v1.2.1 — the pill's Row overflowed on narrow phones (the
/// 'Sounds & Tilawat' button ran past the pill's right edge and
/// Flutter's debug overflow banner painted inside the pill). The
/// studio button is now a compact icon + 'Sounds', paddings are
/// tightened, and the track name stays in an [Expanded] with
/// ellipsis, so the whole row fits with room to spare.
///
/// Shows the TRUE current state, driven by the coordinator — never
/// a fake "playing" display:
/// - a live equalizer wave that animates ONLY while audio is
///   actually playing (a playback-state-driven bar animation;
///   just_audio has no FFT, so this is not a real spectrum),
/// - the active track name (e.g. 'Rain & Thunder', 'Surah Ad-Duha'),
/// - a one-tap Play/Pause button (pill-pause rule: an explicit
///   pause sticks until play is tapped again),
/// - a 'Sounds & Tilawat' button opening the Audio Studio sheet.
/// Tapping the track name also opens the sheet.
///
/// v1.3.1 — the state is driven by the players'
/// playerStateStream via the coordinator: while a track buffers
/// and nothing is audible yet, the play/pause icon becomes a
/// spinner, so the pill can never show Pause while silent.
class AudioPill extends StatefulWidget {
  const AudioPill({
    super.key,
    required this.coordinator,
    required this.theme,
    required this.onOpenStudio,
  });

  final AudioCoordinator coordinator;

  /// Active scene theme — the pill's glass + text follow it.
  final MoodTheme theme;

  final VoidCallback onOpenStudio;

  @override
  State<AudioPill> createState() => _AudioPillState();
}

class _AudioPillState extends State<AudioPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _eqController;

  @override
  void initState() {
    super.initState();
    _eqController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    widget.coordinator.state.addListener(_syncEq);
    // v1.13.0: EQ wave pauses while scrolling.
    scrollActiveNotifier.addListener(_syncEq);
    _syncEq();
  }

  @override
  void dispose() {
    widget.coordinator.state.removeListener(_syncEq);
    scrollActiveNotifier.removeListener(_syncEq);
    _eqController.dispose();
    super.dispose();
  }

  /// The wave runs only while something is actually playing
  /// and the user is not scrolling (v1.13.0).
  void _syncEq() {
    if (!mounted) return;
    if (widget.coordinator.state.value.playing && !scrollActiveNotifier.value) {
      if (!_eqController.isAnimating) _eqController.repeat();
    } else {
      _eqController.stop();
    }
  }

  String _subtitle(AudioPlaybackState state) {
    if (!state.playing) return 'Paused';
    switch (state.source) {
      case AudioSource.ambient:
        return 'Mood Sound · ${state.trackTag ?? ''}';
      case AudioSource.music:
        return 'Calm Music · ${state.trackTag ?? ''}';
      case AudioSource.tilawat:
        return 'Tilawat · Alafasy';
    }
  }

  @override
  Widget build(BuildContext context) {
    // v1.12.1 — textPrimary, not headerTextColor: the Khush
    // header colour is ivory, invisible on this light glass pill.
    final Color textColor = widget.theme.textPrimary;
    // Flat translucent faux-glass pill (no backdrop blur on
    // this small always-visible bar); fill alpha boosted so it
    // reads exactly as frosted over the live scene.
    final Color pillFill = widget.theme.cardFill.withValues(
      alpha: (widget.theme.cardFill.a + 0.16).clamp(0.0, 0.88),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(21),
      child: Container(
        // v1.14.0: min-height, not fixed — the pill can grow
        // with text instead of clipping it. At the capped
        // 1.15 scale the content still fits the 54 px AppBar
        // bottom row exactly as before.
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
        decoration: BoxDecoration(
          color: pillFill,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: widget.theme.cardBorder, width: 1),
        ),
        child: ValueListenableBuilder<AudioPlaybackState>(
          valueListenable: widget.coordinator.state,
          builder: (context, audioState, _) {
            return Row(
              children: [
                _Equalizer(
                  controller: _eqController,
                  playing: audioState.playing,
                  color: textColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: widget.onOpenStudio,
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          audioState.trackName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _subtitle(audioState),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor.withValues(alpha: 0.82),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => widget.coordinator.togglePill(),
                  customBorder: const CircleBorder(),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    // v1.3.1 — while a track is buffering and
                    // nothing is audible yet, show a spinner
                    // instead of a stale Play/Pause icon.
                    // v1.15.0 — a pending play tap spins here too,
                    // even while the bed is still audible, because
                    // pill taps are ignored until the load lands.
                    child:
                        audioState.pending ||
                            (audioState.loading && !audioState.playing)
                        ? SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: textColor,
                            ),
                          )
                        : Icon(
                            audioState.playing
                                ? Icons.pause_circle_filled
                                : Icons.play_circle_filled,
                            color: textColor,
                            size: 26,
                          ),
                  ),
                ),
                const SizedBox(width: 2),
                InkWell(
                  onTap: widget.onOpenStudio,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.library_music_outlined,
                          color: textColor,
                          size: 17,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          // v1.2.1 — short label: the full
                          // 'Sounds & Tilawat' overflowed the pill
                          // on narrow phones.
                          'Sounds',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Playback-state-driven equalizer wave: four bars rising and
/// falling out of phase while audio plays, flat while paused.
/// NOT a real spectrum — just_audio exposes no FFT.
class _Equalizer extends StatelessWidget {
  const _Equalizer({
    required this.controller,
    required this.playing,
    required this.color,
  });

  final AnimationController controller;
  final bool playing;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // v1.2.1 — 20, not 19: the four bars + gaps are 19.5 wide
      // and the 19 box overflowed by half a pixel of its own.
      width: 20,
      height: 16,
      // v1.8.0 perf: eq repaint isolated in its own layer.
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List<Widget>.generate(4, (int i) {
                final double phase = (controller.value + i * 0.22) % 1.0;
                final double height = playing
                    ? 4 + 12 * (0.5 + 0.5 * math.sin(phase * 2 * math.pi))
                    : 4;
                return Container(
                  width: 3,
                  height: height,
                  margin: EdgeInsets.only(right: i == 3 ? 0 : 2.5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: playing ? 1.0 : 0.7),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}

/// AppBar bottom row carrying the [AudioPill] (v1.2.0). Shown only
/// on the Home and Weather tabs, so the pill gets the full header
/// width — track name, play/pause and the studio button all fit
/// without crowding the 'Mood Weather' title or the mute /
/// settings actions.
class AudioPillBar extends StatelessWidget implements PreferredSizeWidget {
  const AudioPillBar({
    super.key,
    required this.coordinator,
    required this.theme,
    required this.onOpenStudio,
  });

  final AudioCoordinator coordinator;
  final MoodTheme theme;
  final VoidCallback onOpenStudio;

  @override
  Size get preferredSize => const Size.fromHeight(54);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: AudioPill(
        coordinator: coordinator,
        theme: theme,
        onOpenStudio: onOpenStudio,
      ),
    );
  }
}
