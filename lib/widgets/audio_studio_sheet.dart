import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/audio_coordinator.dart';
import '../services/audio_library.dart';
import '../theme/mood_theme.dart';
import 'glass_card.dart';
import 'scroll_activity.dart';

/// Audio Studio bottom sheet (v1.2.0) — three clean tabs:
/// Mood Sounds | Tilawat | Calm Music.
///
/// - At the top, a "Recommended for Current Mood" banner with the
///   top suggested Sound + Tilawat for the ACTIVE mood — live: it
///   listens to the coordinator's effective mood, so it follows
///   Home mood picks and Weather-tab city changes.
/// - Each tab lists its tracks as clean rows (icon, name, mood
///   tag, duration, play/pause). Tapping a row plays it; tapping
///   the currently-playing row pauses it (pill-pause rule for the
///   bed; music pause fades the bed back in).
/// - Mood Sounds rows play the loop as the ambient bed — a manual
///   override until the next real mood change.
/// - Borderless frosted-glass style (GlassCard, no Divider lines),
///   consistent with the Settings redesign and the city sheet.
class AudioStudioSheet extends StatefulWidget {
  const AudioStudioSheet({
    super.key,
    required this.coordinator,
    required this.theme,
  });

  final AudioCoordinator coordinator;

  /// Active scene theme (accent drives the selected tab + playing
  /// highlights). Captured when the sheet opens.
  final MoodTheme theme;

  @override
  State<AudioStudioSheet> createState() => _AudioStudioSheetState();
}

class _AudioStudioSheetState extends State<AudioStudioSheet> {
  /// 0 = Mood Sounds, 1 = Tilawat, 2 = Calm Music.
  int _tab = 0;

  /// Inline playback-failure banner (v1.15.1): a Scaffold
  /// snackbar would sit behind this modal sheet, so a tapped
  /// row that cannot play says so right here. Auto-clears.
  String? _errorMessage;
  Timer? _errorTimer;

  @override
  void initState() {
    super.initState();
    widget.coordinator.errorEvents.addListener(_onAudioError);
  }

  @override
  void dispose() {
    widget.coordinator.errorEvents.removeListener(_onAudioError);
    _errorTimer?.cancel();
    super.dispose();
  }

  void _onAudioError() {
    if (!mounted) return;
    setState(() => _errorMessage = widget.coordinator.lastErrorMessage);
    _errorTimer?.cancel();
    _errorTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _errorMessage = null);
    });
  }

  AudioCoordinator get _coordinator => widget.coordinator;

  static const List<String> _tabLabels = <String>[
    'Mood Sounds',
    'Tilawat',
    'Calm Music',
  ];

  bool _isPlayingRow(AudioPlaybackState state, LibraryTrack entry) {
    return state.playing && state.trackId == entry.id;
  }

  /// v1.3.1 — the row currently buffering (spinner, not an icon).
  bool _isLoadingRow(AudioPlaybackState state, LibraryTrack entry) {
    return state.loading && state.loadingTrackId == entry.id;
  }

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.sizeOf(context);
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final double usableHeight = (screenSize.height - keyboardInset).clamp(
      0.0,
      screenSize.height,
    );
    final double maxHeight = usableHeight * 0.92 < screenSize.height * 0.75
        ? usableHeight * 0.92
        : screenSize.height * 0.75;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: const BoxDecoration(
            color: Color(0xFF1E1B3A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Sounds & Tilawat',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        // v1.5.0 — one light pulse per button press.
                        unawaited(HapticFeedback.lightImpact());
                        Navigator.of(context).pop();
                      },
                      customBorder: const CircleBorder(),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          Icons.close,
                          color: Colors.white.withValues(alpha: 0.7),
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Mood sounds, recitation & calm music',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 12.5,
                  ),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF9AA2).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Color(0xFFFF9AA2),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFFFC9CE),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _RecommendationBanner(coordinator: _coordinator),
                const SizedBox(height: 14),
                _SegmentedTabs(
                  labels: _tabLabels,
                  selected: _tab,
                  // v1.12.1 — filledAccent under the white selected label.
                  accent: widget.theme.filledAccent,
                  onSelected: (int index) => setState(() => _tab = index),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ValueListenableBuilder<AudioPlaybackState>(
                    valueListenable: _coordinator.state,
                    builder: (context, audioState, _) {
                      final List<LibraryTrack> entries;
                      final IconData icon;
                      final Future<void> Function(LibraryTrack) onTap;
                      switch (_tab) {
                        case 1:
                          entries = AudioLibrary.tilawatLibrary;
                          icon = Icons.menu_book_outlined;
                          onTap = (LibraryTrack entry) => _coordinator
                              .playLibraryTrack(entry, AudioSource.tilawat);
                        case 2:
                          entries = AudioLibrary.calmMusicLibrary;
                          icon = Icons.music_note_outlined;
                          onTap = (LibraryTrack entry) => _coordinator
                              .playLibraryTrack(entry, AudioSource.music);
                        case 0:
                        default:
                          entries = AudioLibrary.ambientLibrary;
                          icon = Icons.waves_outlined;
                          onTap = _coordinator.playAmbientTrack;
                      }
                      return ListView.builder(
                        physics: kLightScrollPhysics,
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final LibraryTrack entry = entries[index];
                          return _TrackRow(
                            entry: entry,
                            icon: icon,
                            isPlaying: _isPlayingRow(audioState, entry),
                            isLoading: _isLoadingRow(audioState, entry),
                            // v1.12.1 — playing glyph: deepened on light
                            // scenes, raw accent on dark ones.
                            accent: widget.theme.isDarkScene
                                ? widget.theme.accent
                                : widget.theme.filledAccent,
                            onTap: () => onTap(entry),
                          );
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Music & Tilawat play only when you tap — they never auto-start.',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Recommended for {mood}" banner — live: follows the
/// coordinator's effective mood (Home picks + Weather city
/// changes). Two tappable picks: the mood's sound + its Tilawat.
class _RecommendationBanner extends StatelessWidget {
  const _RecommendationBanner({required this.coordinator});

  final AudioCoordinator coordinator;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Mood>(
      valueListenable: coordinator.effectiveMood,
      builder: (context, mood, _) {
        final LibraryTrack sound = AudioLibrary.ambientForMood(mood);
        final LibraryTrack tilawat = AudioLibrary.recommendedTilawatFor(mood);
        return GlassCard(
          frosted: false,
          padding: const EdgeInsets.all(14),
          borderRadius: 18,
          child: ValueListenableBuilder<AudioPlaybackState>(
            valueListenable: coordinator.state,
            builder: (context, audioState, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Recommended for ${mood.labelRoman}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _BannerPick(
                    icon: Icons.waves_outlined,
                    label: sound.title,
                    detail: 'Mood Sound · ${sound.durationLabel}',
                    isPlaying:
                        audioState.playing && audioState.trackId == sound.id,
                    isLoading:
                        audioState.loading &&
                        audioState.loadingTrackId == sound.id,
                    onTap: () => coordinator.playAmbientTrack(sound),
                  ),
                  const SizedBox(height: 6),
                  _BannerPick(
                    icon: Icons.menu_book_outlined,
                    label: tilawat.title,
                    detail: 'Tilawat · ${tilawat.durationLabel}',
                    isPlaying:
                        audioState.playing && audioState.trackId == tilawat.id,
                    isLoading:
                        audioState.loading &&
                        audioState.loadingTrackId == tilawat.id,
                    onTap: () => coordinator.playLibraryTrack(
                      tilawat,
                      AudioSource.tilawat,
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// One tappable pick inside the recommendation banner.
class _BannerPick extends StatelessWidget {
  const _BannerPick({
    required this.icon,
    required this.label,
    required this.detail,
    required this.isPlaying,
    required this.isLoading,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String detail;
  final bool isPlaying;

  /// v1.3.1 — buffering: shows a spinner instead of an icon.
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      // v1.5.0 — one light pulse per banner pick tap.
      onTap: () {
        unawaited(HapticFeedback.lightImpact());
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isPlaying || isLoading
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 11.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // v1.3.1 — a buffering pick shows a spinner, never a
            // stale Play/Pause icon.
            isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    isPlaying
                        ? Icons.pause_circle_filled
                        : Icons.play_circle_filled,
                    color: Colors.white,
                    size: 22,
                  ),
          ],
        ),
      ),
    );
  }
}

/// Three-way segmented tab control (Mood Sounds | Tilawat |
/// Calm Music) in the app's frosted style.
class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({
    required this.labels,
    required this.selected,
    required this.accent,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final Color accent;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: List<Widget>.generate(labels.length, (int index) {
          final bool isSelected = index == selected;
          return Expanded(
            child: InkWell(
              // v1.5.0 — one light pulse per tab tap.
              onTap: () {
                unawaited(HapticFeedback.lightImpact());
                onSelected(index);
              },
              borderRadius: BorderRadius.circular(9),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  labels[index],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.82),
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// One track row: icon, name, mood tag, duration, play/pause.
/// No Divider lines — rows are separated by spacing and the
/// playing row gets a soft highlight instead.
class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.entry,
    required this.icon,
    required this.isPlaying,
    required this.isLoading,
    required this.accent,
    required this.onTap,
  });

  final LibraryTrack entry;
  final IconData icon;
  final bool isPlaying;

  /// v1.3.1 — buffering: shows a spinner instead of an icon.
  final bool isLoading;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: InkWell(
        // v1.5.0 — one light pulse per track-row tap.
        onTap: () {
          unawaited(HapticFeedback.lightImpact());
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: isPlaying || isLoading
                ? Colors.white.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isPlaying || isLoading
                      ? accent.withValues(alpha: 0.35)
                      : Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.tag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                entry.durationLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 6),
              // v1.3.1 — a buffering row shows a spinner, never a
              // stale Play/Pause icon.
              isLoading
                  ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      isPlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_filled,
                      color: isPlaying ? accent : Colors.white,
                      size: 26,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
