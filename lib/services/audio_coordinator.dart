// ignore_for_file: prefer_initializing_formals — the coordinator's
// fields are private, so the public named parameters (ambient:,
// music:) cannot be initializing formals.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/mood.dart';
import 'ambient_sound_service.dart';
import 'audio_library.dart';
import 'audio_prefix_cache_service.dart';
import 'audio_service.dart';
import 'voice_note_service.dart';

/// Which layer is (or was) the foreground sound.
enum AudioSource { ambient, music, tilawat }

/// The header pill's one true playback state (v1.2.0). The pill
/// and the Audio Studio sheet both listen to this — never to the
/// two players directly — so the display can never disagree with
/// the coordinator's decisions.
class AudioPlaybackState {
  const AudioPlaybackState({
    required this.source,
    required this.playing,
    required this.trackName,
    this.trackTag,
    this.trackId,
    required this.pillPaused,
    this.loading = false,
    this.loadingTrackId,
    this.pending = false,
  });

  /// The layer the name belongs to.
  final AudioSource source;

  /// Actually audible right now.
  final bool playing;

  /// Display name, e.g. 'Rain & Thunder', 'Surah Ad-Duha'.
  final String trackName;

  /// Mood / recommendation line, e.g. 'Udaas'.
  final String? trackTag;

  /// Registry id of the track (for the sheet's playing highlight).
  final String? trackId;

  /// True when the bed is held by an explicit pill-pause.
  final bool pillPaused;

  /// True while any player is loading/buffering a track (v1.3.1).
  final bool loading;

  /// Registry id of the track currently loading, if any (v1.3.1).
  final String? loadingTrackId;

  /// A play tap is being acted on right now (v1.15.0): the pill
  /// shows a spinner and further play taps are ignored until the
  /// load resolves, so double-taps cannot stack or cancel.
  final bool pending;
}

/// The ONE audio coordinator (v1.2.0) — owns the interplay between
/// the ambient bed ([AmbientSoundService]) and the Music/Tilawat
/// player ([AudioService]). The shell, the header pill and the
/// Audio Studio sheet all talk to this class; the two players
/// never get driven from three call sites again.
///
/// STRICT RULES, enforced here:
/// - Ambient auto-plays on launch and follows the mood / tab.
///   Mute (Hive-persisted) is the only thing that stops it.
/// - Music & Tilawat are STRICTLY manual: nothing starts that
///   player except an explicit user tap (pill play, or a sheet
///   row). No auto-play on launch or mood change — verified by
///   grep: the only calls to [AudioService.play]/[playTrack] in
///   the app are in this file.
/// - While Music/Tilawat plays, the ambient bed is smoothly
///   fade-paused ([AmbientSoundService.duck]); when the music
///   pauses or stops, the bed fades back in — the two never clash.
/// - Pill-pause sticks: an explicit pill-pause is only cleared by
///   another explicit play tap or an explicit track pick. A mood
///   change, a tab change, unmuting, or returning from the
///   background never overrides it (enforced in the ambient
///   service via its `_userPaused` flag, and here by never
///   calling resume paths on those events).
/// - Lifecycle: backgrounding stops ALL audio at once (ambient +
///   music/Tilawat). Returning restores ONLY the ambient (when
///   unmuted and not pill-paused) — Music/Tilawat NEVER
///   auto-resumes.
/// - A manual Mood Sounds pick overrides the mood loop until the
///   next real mood change. A manual Music/Tilawat pick stays
///   across mood changes until another pick or a Settings
///   Music/Tilawat choice flip.
class AudioCoordinator {
  AudioCoordinator({
    required AmbientSoundService ambient,
    required AudioService music,
  }) : _ambient = ambient,
       _music = music {
    // v1.14.0 — a persisted mute must gate Music/Tilawat from
    // the first frame too, not only after the next toggle.
    unawaited(_music.setMuted(_ambient.isMuted));
    _ambient.playing.addListener(_refreshState);
    _music.playing.addListener(_refreshState);
    // v1.3.1 — the pill and the sheet also need the loading
    // state (spinner on the buffering track), and the completion
    // signal (a finished recitation hands the soundscape back
    // to the bed).
    _ambient.loading.addListener(_refreshState);
    _music.loading.addListener(_refreshState);
    _music.completedCount.addListener(_onMusicCompleted);
    // v1.15.1 — playback failures from either player surface
    // through one event the shell snackbars (Studio / pill /
    // Rescue taps must never fail silently).
    _ambient.playbackErrors.addListener(_onAmbientError);
    _music.playbackErrors.addListener(_onMusicError);
  }

  final AmbientSoundService _ambient;
  final AudioService _music;

  /// The effective mood the bed + banner follow: the Home mood,
  /// or the Weather tab's city mood while tab 1 is active. The
  /// Audio Studio banner listens to this, so it stays live across
  /// mood picks and city changes.
  final ValueNotifier<Mood> effectiveMood = ValueNotifier<Mood>(Mood.khush);

  /// The pill / sheet playback state. Always reflects the true
  /// player state — never a fake "playing" display.
  final ValueNotifier<AudioPlaybackState> state =
      ValueNotifier<AudioPlaybackState>(
        const AudioPlaybackState(
          source: AudioSource.ambient,
          playing: false,
          trackName: 'Morning Birds',
          trackTag: 'Khush',
          trackId: 'khush_morning',
          pillPaused: false,
        ),
      );

  /// Manual Mood Sounds override (null = following the mood).
  LibraryTrack? _manualAmbient;

  /// What the bed is loaded with right now.
  LibraryTrack? _currentAmbientEntry;

  /// Last explicitly picked Music/Tilawat entry.
  LibraryTrack? _lastMusicEntry;

  /// Its layer (music vs tilawat).
  AudioSource? _lastMusicKind;

  /// True while the bed is ducked under playing music.
  bool _ducked = false;

  /// Most recently pill-paused layer — the pill resumes this one
  /// first. Set only by explicit pill/sheet pauses, never by the
  /// lifecycle stop.
  AudioSource? _lastPausedSource;

  bool _disposed = false;

  /// v1.14.0 — Music/Tilawat was audible when the speaker was
  /// muted (or was picked explicitly while muted): unmuting
  /// resumes it. The old mute only silenced the ambient bed, so
  /// the icon showed OFF while the recitation/music kept playing.
  bool _resumeMusicOnUnmute = false;

  /// Play tap currently being acted on (v1.15.0): set synchronously
  /// in the tap handler so the tapped row/pill spins immediately,
  /// before either player reports loading.
  String? _pendingTrackId;
  AudioSource? _pendingSource;
  int _pendingGeneration = 0;

  int _beginPending(LibraryTrack entry, AudioSource kind) {
    _pendingTrackId = entry.id;
    _pendingSource = kind;
    final int generation = ++_pendingGeneration;
    _refreshState();
    return generation;
  }

  void _endPending(int generation) {
    if (generation != _pendingGeneration) return;
    _pendingTrackId = null;
    _pendingSource = null;
    _refreshState();
  }

  bool get _hasPendingPlay => _pendingTrackId != null;

  /// Playback failure event for the shell's snackbar (v1.15.1).
  /// [lastErrorMessage] is set before the counter increments.
  final ValueNotifier<int> errorEvents = ValueNotifier<int>(0);
  String? lastErrorMessage;

  void _onAmbientError() {
    final String? message = _ambient.lastPlaybackError;
    if (message == null) return;
    lastErrorMessage = message;
    errorEvents.value++;
    _refreshState();
  }

  void _onMusicError() {
    final String? message = _music.lastPlaybackError;
    if (message == null) return;
    lastErrorMessage = message;
    errorEvents.value++;
    _refreshState();
  }

  // ---------------------------------------------------------------
  // Tilawat + Calm Music prefix pre-warm (v1.15.0).
  // ---------------------------------------------------------------

  bool _prewarmStarted = false;
  bool _prewarmBackgrounded = false;

  /// Starts the silent first-seconds pre-warm for all 7 Tilawat
  /// + 12 Calm Music tracks. Called by the shell a few seconds
  /// after Home settles; runs sequentially in the background,
  /// pauses while Music/Tilawat/a voice note is playing or the
  /// app is backgrounded, and never blocks the UI. Cache files
  /// are checked every launch, so an OS cache clear re-warms
  /// quietly. Tracks that fail get one same-session retry pass
  /// ~60 s later (v1.15.1) — a transient CDN/network blip no
  /// longer waits for the next launch.
  void startAudioPrewarm() {
    if (_prewarmStarted || _disposed || kIsWeb) return;
    _prewarmStarted = true;
    unawaited(_runAudioPrewarm());
  }

  bool get _prewarmBlocked =>
      _disposed ||
      _prewarmBackgrounded ||
      _pendingSource != null ||
      _music.playing.value ||
      _music.loading.value ||
      (_ducked && !_ambient.isMuted);

  Future<void> _runAudioPrewarm() async {
    final List<AudioPrefixTrack> tracks = <AudioPrefixTrack>[
      for (final LibraryTrack entry in <LibraryTrack>[
        ...AudioLibrary.tilawatLibrary,
        ...AudioLibrary.calmMusicLibrary,
      ])
        AudioPrefixTrack(
          id: entry.track.assetPath,
          url: entry.track.remoteUrl,
          durationSeconds: _durationSecondsOf(entry.durationLabel),
        ),
    ];
    final List<AudioPrefixTrack> failed = await _prewarmPass(tracks);
    if (failed.isEmpty || _disposed) return;
    // One same-session retry pass for the failures (v1.15.1),
    // ~60 s later, still pausing for playback/background.
    for (int i = 0; i < 30 && !_disposed; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (_disposed) return;
    await _prewarmPass(failed);
  }

  /// One sequential pass; returns the tracks that really failed
  /// (offline/CDN). Aborts for playback retry the same track
  /// once playback stops, exactly as before. Note the pending
  /// block clears as soon as a tapped track finishes loading
  /// and play is fired (v1.15.1) — [_prewarmBlocked] then rides
  /// on music loading/playing, so pre-warm resumes after the
  /// first play pauses instead of stalling forever.
  Future<List<AudioPrefixTrack>> _prewarmPass(
    List<AudioPrefixTrack> tracks,
  ) async {
    final List<AudioPrefixTrack> failed = <AudioPrefixTrack>[];
    for (final AudioPrefixTrack track in tracks) {
      bool ready = false;
      while (!ready) {
        while (_prewarmBlocked && !_disposed) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
        if (_disposed) return failed;
        ready = await AudioPrefixCacheService.instance.prewarmOne(
          track,
          shouldContinue: () => !_prewarmBlocked,
        );
        if (!ready && !_prewarmBlocked) {
          break;
        }
      }
      if (!ready) failed.add(track);
      if (_disposed) return failed;
      // Small settle between tracks: one download at a time,
      // never a burst competing with the UI or the bed.
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    return failed;
  }

  static int _durationSecondsOf(String label) {
    final List<String> parts = label.split(':');
    int seconds = 0;
    for (final String part in parts) {
      seconds = seconds * 60 + (int.tryParse(part.trim()) ?? 0);
    }
    return seconds;
  }

  // ---------------------------------------------------------------
  // Ambient: launch + mood / tab following.
  // ---------------------------------------------------------------

  /// Starts the ambient bed (called by the shell after the first
  /// frame). Auto-play for the ambient only — the music player is
  /// never started here.
  Future<void> start() async {
    await _ambient.start();
    _refreshState();
  }

  /// Absolute speaker mute (v1.14.0): silences EVERY layer —
  /// ambient bed, thunder, Music and Tilawat. Unmuting restores
  /// exactly what was playing: Music/Tilawat resumes if it was
  /// audible at mute time (bed stays ducked under it), otherwise
  /// the ambient bed fades back in (unless pill-paused/ducked).
  Future<void> setMuted(bool muted) async {
    if (muted) {
      if (_music.playing.value) _resumeMusicOnUnmute = true;
      // A voice note already playing is paused too — mute is
      // absolute, no layer stays audible (v1.14.1). Its pause
      // fires the Log page's unduck, which respects the mute.
      await VoiceNotePlayer.pauseAllForMute();
      await _music.setMuted(true);
      await _ambient.setMuted(true);
    } else {
      final bool resumeMusic = _resumeMusicOnUnmute;
      _resumeMusicOnUnmute = false;
      await _ambient.setMuted(false, resumeOnUnmute: !resumeMusic && !_ducked);
      await _music.setMuted(false);
      if (resumeMusic) {
        _ambient.cancelLaunchRetries();
        final bool started = await _music.play();
        if (started) {
          _ducked = true;
          await _ambient.duck();
        }
      }
    }
    _refreshState();
  }

  /// Home mood change: clears the manual bed override and follows
  /// the new mood. The music player switches track only when it is
  /// mood-following (no explicit sheet pick) — see [AudioService].
  Future<void> setMood(Mood mood) async {
    _manualAmbient = null;
    effectiveMood.value = mood;
    _currentAmbientEntry = AudioLibrary.ambientForMood(mood);
    await _ambient.setMood(mood);
    await _music.setMood(mood);
    _refreshState();
  }

  /// Tab-aware bed (v4.14.3): the Weather tab's city mood while
  /// tab 1 is active, the Home mood everywhere else. A real change
  /// of the effective mood clears the manual bed override; merely
  /// visiting another tab (Log, Report, Settings) with the same
  /// effective mood keeps a manual pick playing.
  Future<void> setTabMood(Mood mood) async {
    final bool changed = mood != effectiveMood.value;
    effectiveMood.value = mood;
    if (!changed && _manualAmbient != null) {
      _refreshState();
      return;
    }
    _manualAmbient = null;
    _currentAmbientEntry = AudioLibrary.ambientForMood(mood);
    await _ambient.setMood(mood);
    _refreshState();
  }

  // ---------------------------------------------------------------
  // Pill play / pause (single source of truth).
  // ---------------------------------------------------------------

  /// One-tap Play/Pause from the header pill.
  /// - Music/Tilawat playing → pause it, fade the bed back in.
  /// - Ambient playing → pill-pause it (sticks until play again).
  /// - Nothing playing → resume the most recently pill-paused
  ///   layer (music keeps its position), else the bed.
  /// v1.5.0 — one medium haptic pulse per pill tap, here at the
  /// single entry point, so it fires once no matter the caller.
  Future<void> togglePill() async {
    unawaited(HapticFeedback.mediumImpact());
    // v1.15.0 — a load is already being acted on: ignore the
    // tap (the pill spinner says why) instead of pausing the
    // bed underneath a track that is about to start.
    if (_hasPendingPlay) return;
    if (_music.playing.value) {
      await _music.pause();
      _resumeMusicOnUnmute = false;
      _lastPausedSource = _lastMusicKind ?? AudioSource.music;
      await _unduckAmbient();
      _refreshState();
      return;
    }
    if (_ambient.playing.value) {
      await _ambient.pauseByUser();
      _lastPausedSource = AudioSource.ambient;
      _refreshState();
      return;
    }
    if (_lastPausedSource == AudioSource.music && _music.hasLoadedTrack) {
      final LibraryTrack? entry =
          _lastMusicEntry ??
          AudioLibrary.findMusicByAsset(_music.currentTrack?.assetPath);
      final int generation = entry == null
          ? -1
          : _beginPending(entry, _lastMusicKind ?? AudioSource.music);
      try {
        if (_ambient.isMuted) _resumeMusicOnUnmute = true;
        // v1.9.0 — manual music start cancels ambient launch
        // retries, so the bed can never fade in underneath it.
        _ambient.cancelLaunchRetries();
        final bool started = await _music.play();
        if (started) await _duckAmbient();
        _lastPausedSource = null;
      } finally {
        if (generation >= 0) _endPending(generation);
        _refreshState();
      }
      return;
    }
    if (_ambient.isUserPaused) {
      final LibraryTrack entry =
          _currentAmbientEntry ??
          AudioLibrary.ambientForMood(effectiveMood.value);
      final int generation = _beginPending(entry, AudioSource.ambient);
      try {
        await _ambient.resumeByUser();
        _lastPausedSource = null;
      } finally {
        _endPending(generation);
        _refreshState();
      }
      return;
    }
    if (_music.hasLoadedTrack && _lastMusicEntry != null) {
      final int generation = _beginPending(
        _lastMusicEntry!,
        _lastMusicKind ?? AudioSource.music,
      );
      try {
        if (_ambient.isMuted) _resumeMusicOnUnmute = true;
        _ambient.cancelLaunchRetries(); // v1.9.0 — see above.
        final bool started = await _music.play();
        if (started) await _duckAmbient();
      } finally {
        _endPending(generation);
        _refreshState();
      }
      return;
    }
    // Nothing to resume (muted, or never started): start the bed.
    final LibraryTrack entry =
        _currentAmbientEntry ??
        AudioLibrary.ambientForMood(effectiveMood.value);
    final int generation = _beginPending(entry, AudioSource.ambient);
    try {
      await _ambient.resumeByUser();
    } finally {
      _endPending(generation);
      _refreshState();
    }
  }

  // ---------------------------------------------------------------
  // Audio Studio picks.
  // ---------------------------------------------------------------

  /// Mood Sounds row tap: plays that loop as the bed (manual
  /// override until the next real mood change). Tapping the
  /// currently-playing row pauses it (pill-pause rule). While
  /// Music/Tilawat is playing, picking a bed sound pauses the
  /// music first — the two never play together.
  Future<void> playAmbientTrack(LibraryTrack entry) async {
    if (_hasPendingPlay) return;
    if (!_music.playing.value &&
        _currentAmbientEntry?.id == entry.id &&
        _ambient.playing.value) {
      await _ambient.pauseByUser();
      _lastPausedSource = AudioSource.ambient;
      _refreshState();
      return;
    }
    final int generation = _beginPending(entry, AudioSource.ambient);
    try {
      if (_music.playing.value) {
        await _music.pause();
        _ducked = false;
        _lastPausedSource = _lastMusicKind ?? AudioSource.music;
      }
      _manualAmbient = entry;
      _currentAmbientEntry = entry;
      await _ambient.playTrack(entry.track);
      _lastPausedSource = null;
    } finally {
      _endPending(generation);
      _refreshState();
    }
  }

  /// Tilawat / Calm Music row tap: plays that track on the music
  /// player and smoothly fade-pauses the bed. Tapping the
  /// currently-playing row pauses it and fades the bed back in.
  /// A paused long recitation resumes in place (position kept).
  Future<void> playLibraryTrack(LibraryTrack entry, AudioSource kind) async {
    if (_hasPendingPlay) return;
    final bool isCurrentRow =
        _music.playing.value &&
        _music.currentTrack?.assetPath == entry.track.assetPath;
    if (isCurrentRow) {
      await _music.pause();
      _lastPausedSource = kind;
      await _unduckAmbient();
      _refreshState();
      return;
    }
    _lastMusicEntry = entry;
    _lastMusicKind = kind;
    final int generation = _beginPending(entry, kind);
    try {
      if (_ambient.isMuted) _resumeMusicOnUnmute = true;
      // v1.9.0 — manual Tilawat/Music start cancels ambient
      // launch retries (bed must never fade in underneath).
      _ambient.cancelLaunchRetries();
      // v1.15.1: playTrack returns once loaded + play fired
      // (play() itself is never awaited), so pending clears,
      // pause/switch work while playing, and the bed ducks
      // under Tilawat/Music instead of sounding beneath it.
      // On load failure the service already reported the
      // error for the snackbar; the bed stays unducked.
      final bool started = await _music.playTrack(entry.track);
      if (started) await _duckAmbient();
      _lastPausedSource = null;
    } finally {
      _endPending(generation);
      _refreshState();
    }
  }

  /// The Settings Music/Tilawat choice flipped: the explicit sheet
  /// pick is cleared (the choice is authoritative for the default
  /// track) and the pill re-names whatever is now loaded.
  void onAudioChoiceChanged() {
    _lastMusicEntry = null;
    _lastMusicKind = null;
    _refreshState();
  }

  // ---------------------------------------------------------------
  // Voice notes (v1.10.3): the Log page reports voice playback
  // through these so a note is never buried under the bed.
  // ---------------------------------------------------------------

  /// A voice note started playing: fade-pause the bed under it,
  /// exactly like Music/Tilawat. If the bed is not currently
  /// audible but would be (unmuted, not pill-paused) — e.g. it
  /// was just paused by the audio-focus loss when the voice
  /// player requested focus — still remember to restore it.
  Future<void> duckForVoiceNote() async {
    _ambient.cancelLaunchRetries();
    if (_ambient.playing.value) {
      _ducked = true;
      await _ambient.duck();
    } else if (!_ambient.isMuted && !_ambient.isUserPaused) {
      _ducked = true;
    }
    _refreshState();
  }

  /// Voice playback paused/finished/stopped: fade the bed back
  /// in (only when it was ducked for the note — a pill-pause or
  /// mute is never overridden).
  Future<void> unduckAfterVoiceNote() async {
    await _unduckAmbient();
    _refreshState();
  }

  // ---------------------------------------------------------------
  // Lifecycle: stop ALL on background, ambient-only on resume.
  // ---------------------------------------------------------------

  /// App backgrounded: stops ALL audio immediately — ambient AND
  /// Music/Tilawat (the music player was the old gap: it kept
  /// playing after minimise).
  Future<void> pauseAllForBackground() async {
    _prewarmBackgrounded = true;
    _ducked = false;
    await _ambient.pauseForBackground();
    await _music.pause();
    _refreshState();
  }

  /// App foregrounded: restores ONLY the ambient (when unmuted
  /// and not pill-paused). Music/Tilawat NEVER auto-resumes — the
  /// user restarts it from the pill or the sheet.
  Future<void> resumeAfterBackground() async {
    _prewarmBackgrounded = false;
    await _ambient.resumeFromBackground();
    _refreshState();
  }

  // ---------------------------------------------------------------
  // Internals.
  // ---------------------------------------------------------------

  /// A non-looping Music/Tilawat track finished (v1.3.1): the
  /// player reports `completed` on its stream, so `isPlaying`
  /// is already false. Hand the soundscape back to the bed and
  /// forget the finished pick, so the pill names the bed again
  /// instead of a dead track.
  void _onMusicCompleted() {
    _lastMusicEntry = null;
    _lastMusicKind = null;
    _lastPausedSource = null;
    unawaited(_unduckAmbient());
    _refreshState();
  }

  /// Fade-pauses the bed under playing music (no-op when the bed
  /// is not playing, e.g. muted or pill-paused).
  Future<void> _duckAmbient() async {
    if (!_ambient.playing.value) return;
    _ducked = true;
    await _ambient.duck();
  }

  /// Fades the bed back in after the music pauses — only when it
  /// was ducked (never overrides a pill-pause or mute).
  Future<void> _unduckAmbient() async {
    if (!_ducked) return;
    _ducked = false;
    await _ambient.resume();
  }

  /// Rebuilds [state] from the true player state. Called after
  /// every coordinator action and whenever either player's
  /// `playing` / `loading` notifier fires (e.g. a load failure
  /// flips it off, or a track completes).
  ///
  /// v1.3.1 — `playing` and `loading` now come straight from the
  /// players' `playerStateStream` (via the services), never from
  /// a hand-flipped mirror. `loadingTrackId` names the track
  /// currently buffering, so the pill and the sheet rows can show
  /// a spinner on exactly that track instead of a stale icon.
  void _refreshState() {
    if (_disposed) return;
    final bool loading =
        _hasPendingPlay || _music.loading.value || _ambient.loading.value;
    final String? loadingTrackId =
        _pendingTrackId ??
        (_music.loading.value
            ? (_lastMusicEntry?.id ??
                  AudioLibrary.findMusicByAsset(_music.currentTrack?.assetPath)
                      ?.id)
            : _ambient.loading.value
            ? (_currentAmbientEntry?.id ??
                  AudioLibrary.ambientForMood(effectiveMood.value).id)
            : null);
    if (_music.playing.value) {
      final LibraryTrack? entry =
          _lastMusicEntry ??
          AudioLibrary.findMusicByAsset(_music.currentTrack?.assetPath);
      final AudioSource kind =
          _lastMusicKind ??
          ((entry?.id.startsWith('tilawat') ?? false)
              ? AudioSource.tilawat
              : AudioSource.music);
      state.value = AudioPlaybackState(
        source: kind,
        playing: true,
        trackName: entry?.title ?? 'Music',
        trackTag: entry?.tag,
        trackId: entry?.id,
        pillPaused: false,
        loading: loading,
        loadingTrackId: loadingTrackId,
        pending: _hasPendingPlay,
      );
      return;
    }
    if (_ambient.playing.value) {
      final LibraryTrack entry =
          _currentAmbientEntry ??
          AudioLibrary.ambientForMood(effectiveMood.value);
      state.value = AudioPlaybackState(
        source: AudioSource.ambient,
        playing: true,
        trackName: entry.title,
        trackTag: entry.tag,
        trackId: entry.id,
        pillPaused: false,
        loading: loading,
        loadingTrackId: loadingTrackId,
        pending: _hasPendingPlay,
      );
      return;
    }
    // Nothing audible: name the track the pill would resume.
    if (_lastPausedSource == AudioSource.music && _music.hasLoadedTrack) {
      final LibraryTrack? entry =
          _lastMusicEntry ??
          AudioLibrary.findMusicByAsset(_music.currentTrack?.assetPath);
      final AudioSource kind =
          _lastMusicKind ??
          ((entry?.id.startsWith('tilawat') ?? false)
              ? AudioSource.tilawat
              : AudioSource.music);
      state.value = AudioPlaybackState(
        source: kind,
        playing: false,
        trackName: entry?.title ?? 'Music',
        trackTag: entry?.tag,
        trackId: entry?.id,
        pillPaused: false,
        loading: loading,
        loadingTrackId: loadingTrackId,
        pending: _hasPendingPlay,
      );
      return;
    }
    final LibraryTrack entry =
        _currentAmbientEntry ??
        AudioLibrary.ambientForMood(effectiveMood.value);
    state.value = AudioPlaybackState(
      source: AudioSource.ambient,
      playing: false,
      trackName: entry.title,
      trackTag: entry.tag,
      trackId: entry.id,
      pillPaused: _ambient.isUserPaused,
      loading: loading,
      loadingTrackId: loadingTrackId,
      pending: _hasPendingPlay,
    );
  }

  void dispose() {
    _disposed = true;
    _ambient.playing.removeListener(_refreshState);
    _music.playing.removeListener(_refreshState);
    _ambient.loading.removeListener(_refreshState);
    _music.loading.removeListener(_refreshState);
    _music.completedCount.removeListener(_onMusicCompleted);
    _ambient.playbackErrors.removeListener(_onAmbientError);
    _music.playbackErrors.removeListener(_onMusicError);
    effectiveMood.dispose();
    state.dispose();
    errorEvents.dispose();
  }
}
