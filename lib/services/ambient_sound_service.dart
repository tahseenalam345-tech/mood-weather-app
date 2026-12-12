import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import 'audio_service.dart';

/// Realistic looping ambient nature soundscapes, one per mood (v4.10).
///
/// SEPARATE from the per-mood MUSIC ([AudioService]): a second
/// [AudioPlayer] instance with its own volume and mute state, so
/// the music and the ambient bed play as two layers and never
/// fight over one player.
///
/// Behaviour:
/// - The service auto-starts when the app opens ([start] is called
///   from the shell after the first frame) and follows the mood:
///   switching mood cross-fades to the new loop over 600 ms
///   (300 ms out, swap, 300 ms in).
/// - The mute toggle (AppBar) persists in the user profile; when
///   muted the player fades out and pauses, when unmuted it fades
///   back in on the current mood's loop.
/// - App lifecycle: the shell pauses the player when the app goes
///   to the background and resumes it on return (only when it was
///   playing and is not muted).
/// - Every failure is swallowed, exactly like [AudioService]: a
///   missing asset falls back to the stable public URL (the same
///   Mixkit file); when both fail the ambient just stays silent
///   and the app keeps working.
/// - v4.12 — the Udaas thunder is a SEPARATE short clap on its
///   own player ([playThunder]), fired by the lightning timer at
///   the exact moment the bolt appears. The rain loop itself has
///   thunder baked in and cannot be timed — this sample is the
///   sync. Missing file falls back to the Mixkit URL; when both
///   fail the thunder just stays silent and the rain loop keeps
///   playing.
/// - v1.2.0 — the pill-pause rule: an explicit pill-pause
///   ([pauseByUser]) sticks until an explicit play tap
///   ([resumeByUser]) or track pick ([playTrack]); mood changes,
///   tab changes, unmuting and background-resume never override
///   it. [duck]/[resume] let the audio coordinator fade the bed
///   out while Music/Tilawat plays and back in when it pauses, so
///   the two layers never clash.
class AmbientSoundService {
  AmbientSoundService({
    AudioPlayer? player,
    bool muted = false,
    double volume = targetVolume,
  }) : _player = player ?? AudioPlayer(),
       _muted = muted,
       _volume = volume.clamp(0.0, 1.0) {
    mutedNotifier.value = muted;
    // v1.3.1 — same single-source-of-truth rule as AudioService:
    // the bed's `playing` comes only from playerStateStream.
    _stateSub = _player.playerStateStream.listen(_onPlayerState);
    // v1.15.1 — late bed errors (stream drop mid-loop) route
    // here; surfaced only for explicit picks (see
    // [_reportPlaybackError] gating), never for auto-start.
    _errorSub = _player.playbackEventStream.listen(
      (_) {},
      onError: _onPlaybackError,
    );
  }

  final AudioPlayer _player;

  late final StreamSubscription<PlayerState> _stateSub;
  late final StreamSubscription<PlaybackEvent> _errorSub;

  /// One-shot Udaas thunder clap (v4.12), synced to the visual
  /// lightning. A separate short sample — Mixkit "Mid strength
  /// single thunder" #1298, trimmed so the crack lands ~0.3 s
  /// after the flash — on its own player, so it plays OVER the
  /// rain loop. The rain loop itself has thunder baked in and
  /// cannot be timed; this sample is the sync. Delivered as a
  /// separate MP3 (not in the GitHub push — binaries cannot go
  /// through the API); the code falls back to the Mixkit URL
  /// when the file is missing, and stays silent when both fail.
  static const AudioTrack thunderTrack = AudioTrack(
    assetPath: 'assets/audio/thunder_clap.mp3',
    remoteUrl:
        'https://assets.mixkit.co/active_storage/sfx/1298/1298-preview.mp3',
  );

  /// The thunder player: one-shot, never looped, louder than
  /// the ambient bed (0.7 vs 0.35) so the clap cuts through
  /// the rain.
  final AudioPlayer _thunderPlayer = AudioPlayer();
  bool _thunderLoaded = false;
  bool _thunderFailed = false;

  /// One ambient loop per mood: a bundled asset plus the stable
  /// public URL of the same file (Mixkit Sound Effects Free
  /// License, no attribution required). The Ghussa remote is the
  /// storm bed only — the bundled file also layers campfire
  /// crackles under it (mixed locally with ffmpeg).
  static const Map<Mood, AudioTrack> ambientTracks = {
    Mood.khush: AudioTrack(
      assetPath: 'assets/audio/khush_morning.mp3',
      remoteUrl:
          'https://assets.mixkit.co/active_storage/sfx/2472/2472-preview.mp3',
    ),
    Mood.udaas: AudioTrack(
      assetPath: 'assets/audio/udaas_rain.mp3',
      remoteUrl:
          'https://assets.mixkit.co/active_storage/sfx/2402/2402-preview.mp3',
    ),
    Mood.ghussa: AudioTrack(
      assetPath: 'assets/audio/ghussa_storm.mp3',
      remoteUrl:
          'https://assets.mixkit.co/active_storage/sfx/2404/2404-preview.mp3',
    ),
    Mood.thakaHua: AudioTrack(
      assetPath: 'assets/audio/thaka_night.mp3',
      remoteUrl:
          'https://assets.mixkit.co/active_storage/sfx/1789/1789-preview.mp3',
    ),
    // v4.13.6 — was Mixkit "Deep cinematic wind hum" #1177.
    // That file is a deep sub-300 Hz drone (measured: full-band
    // mean -13.6 dB but only -41.2 dB above 300 Hz, -61.8 dB
    // above 1 kHz) — on a phone speaker, which reproduces
    // almost nothing below ~300 Hz, it plays but sounds like
    // silence. Replaced with Mixkit "Wind blowing ambience"
    // #2658 (62 s, loop-trimmed to a seamless 54 s): full-band
    // -21.5 dB, -26.5 dB above 300 Hz — clearly audible on a
    // phone speaker. Same filename, same asset-first fallback
    // chain; only the remote target changed.
    Mood.pareshan: AudioTrack(
      assetPath: 'assets/audio/pareshan_wind.mp3',
      remoteUrl:
          'https://assets.mixkit.co/active_storage/sfx/2658/2658-preview.mp3',
    ),
    Mood.purSukoon: AudioTrack(
      assetPath: 'assets/audio/sukoon_breeze.mp3',
      remoteUrl:
          'https://assets.mixkit.co/active_storage/sfx/61/61-preview.mp3',
    ),
  };

  /// Bonus manual-pick loop with NO mood (v1.2.0): Mixkit "Sea
  /// coast breaking waves" #1206, 60 s loop. Not in [ambientTracks]
  /// — no mood maps to it — it lives in the Audio Studio's Mood
  /// Sounds tab and in [AudioLibrary.ambientLibrary].
  static const AudioTrack oceanTrack = AudioTrack(
    assetPath: 'assets/audio/ocean_dusk.mp3',
    remoteUrl:
        'https://assets.mixkit.co/active_storage/sfx/1206/1206-preview.mp3',
  );

  /// Full ambient volume — quiet enough to sit under the music.
  static const double targetVolume = 0.35;

  /// Cross-fade time when switching moods (300 ms out + 300 ms in).
  static const Duration fadeDuration = Duration(milliseconds: 300);

  bool _muted;
  bool get isMuted => _muted;

  /// Ambient bed volume (v1.0.0 — Settings slider), 0.0–1.0.
  /// Defaults to [targetVolume] (0.35). The fade target
  /// everywhere below is [_volume], never the constant.
  double _volume;
  double get volume => _volume;

  /// Applies a new ambient volume immediately when the bed is
  /// playing, and remembers it as the fade target for the next
  /// mood switch / unmute / resume. Persistence lives with the
  /// caller (the user profile).
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    if (!_muted && playing.value) {
      try {
        await _player.setVolume(_volume);
      } catch (_) {
        // Audio is best-effort.
      }
    }
  }

  /// Listened to by the AppBar mute/unmute toggle.
  final ValueNotifier<bool> mutedNotifier = ValueNotifier<bool>(false);

  Mood? _mood;
  AudioTrack? _current;

  /// Explicit Mood Sounds pick (v1.14.0): remembered even when
  /// picked while muted, so unmuting plays the pick instead of
  /// silently reverting to the mood loop. Cleared by [setMood].
  AudioTrack? _manualTrack;
  bool _started = false;

  /// True when the user explicitly paused the bed with the header
  /// pill (v1.2.0 — the pill-pause rule). While set, NOTHING
  /// resumes the bed on its own: not a mood change, not a tab
  /// change, not unmuting, not returning from the background.
  /// Only an explicit play tap ([resumeByUser]) or an explicit
  /// track pick ([playTrack]) clears it.
  bool _userPaused = false;

  /// Whether the bed is held paused by an explicit pill-pause.
  bool get isUserPaused => _userPaused;

  /// The track currently loaded as the bed (null until the first
  /// start). The coordinator reads this to name the pill.
  AudioTrack? get currentTrack => _current;

  /// The one place bed playback state is ever written (v1.3.1):
  /// straight from just_audio's playerStateStream. A completion,
  /// a playback error, a dropped stream or an OS interruption all
  /// flip `playing` off here — the old hand-flipped mirror could
  /// stay stuck on `true` after any of those, which is exactly
  /// how the pill showed Pause while the bed was silent.
  /// A tap-initiated bed start has not reached the player yet,
  /// so [loading] is true from the tap itself (v1.15.0).
  bool _pendingPlay = false;

  /// Invalidates stale async loads superseded by a newer pick.
  int _loadGeneration = 0;

  void _syncLoading() {
    loading.value =
        _pendingPlay ||
        _player.processingState == ProcessingState.loading ||
        _player.processingState == ProcessingState.buffering;
  }

  void _onPlayerState(PlayerState state) {
    playing.value = state.playing;
    if (state.playing) {
      _hasPlayedOnce = true;
      _pendingPlay = false;
    } else if (_pendingPlay &&
        (state.processingState == ProcessingState.ready ||
            state.processingState == ProcessingState.idle ||
            state.processingState == ProcessingState.completed)) {
      // Play fired but player settled not-playing: start
      // attempt over, spinner must not hang (v1.15.1).
      _pendingPlay = false;
    }
    loading.value =
        _pendingPlay ||
        state.processingState == ProcessingState.loading ||
        state.processingState == ProcessingState.buffering;
  }

  /// Whether ambient audio is currently audible.
  final ValueNotifier<bool> playing = ValueNotifier<bool>(false);

  /// True while the bed player is loading or buffering a loop
  /// (v1.3.1) — driven exclusively by [playerStateStream].
  final ValueNotifier<bool> loading = ValueNotifier<bool>(false);

  /// Explicit-pick failures the user should hear about
  /// (v1.15.1): a Mood Sounds row / pill resume / unmute that
  /// cannot start, or an explicit pick dropping mid-play.
  /// Auto-start and mood-following failures stay silent, as
  /// before. Message in [lastPlaybackError]; counter per event.
  final ValueNotifier<int> playbackErrors = ValueNotifier<int>(0);
  String? lastPlaybackError;
  DateTime? _lastErrorAt;

  /// The current bed start came from an explicit user pick, so
  /// its failure/late error is surfaced. Cleared by mood-follow
  /// and auto-start paths.
  bool _explicitStart = false;

  void _reportPlaybackError(String message) {
    final DateTime now = DateTime.now();
    if (_lastErrorAt != null &&
        now.difference(_lastErrorAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastErrorAt = now;
    lastPlaybackError = message;
    playbackErrors.value++;
  }

  void _onPlaybackError(Object error, StackTrace stackTrace) {
    _pendingPlay = false;
    _syncLoading();
    if (_explicitStart && !_muted && !_userPaused) {
      _reportPlaybackError(
        'This sound stopped — check your connection and tap '
        'it again.',
      );
    }
  }

  /// Fires play() WITHOUT awaiting it (v1.15.1): just_audio's
  /// play() future completes only on pause/stop/completion —
  /// with LoopMode.all, never. Awaiting it hung the coordinator
  /// pending spinner forever and made the fade-in after it
  /// unreachable (pick silent at volume 0). Late errors route
  /// to the reporter when [reportFailure]; the state stream
  /// clears pending when sound starts.
  void _playNow({required bool reportFailure}) {
    unawaited(
      _player.play().catchError((Object e, StackTrace st) {
        _pendingPlay = false;
        _syncLoading();
        if (reportFailure && !_muted && !_userPaused) {
          _reportPlaybackError(
            'Could not play this sound. Check your connection '
            'and try again.',
          );
        }
      }),
    );
  }

  /// Token that invalidates an in-flight fade when a newer
  /// operation supersedes it (quick mood taps).
  int _fadeToken = 0;

  /// True once the bed has actually been audible this session
  /// (v1.9.0). The launch retry in [start] only fires while this
  /// is false — after the bed has played once, a paused bed is a
  /// legitimate state (pill-pause, duck under Music/Tilawat,
  /// background) that nothing may override.
  bool _hasPlayedOnce = false;

  /// Token that cancels pending launch retries (v1.9.0) when the
  /// user mutes or pill-pauses, or the service is disposed.
  int _launchToken = 0;

  /// Starts the ambient bed for the current mood (Khush on first
  /// launch). Safe to call repeatedly — a second call is a no-op
  /// while the bed is already playing. When muted, nothing plays
  /// but the service is marked started so unmuting starts it.
  ///
  /// v1.9.0 — self-healing launch: this used to be a single
  /// attempt fired during the launch transition (right after the
  /// login gate / cold start). If that one attempt was
  /// interrupted — the OS denying the first audio-focus request,
  /// or a lifecycle pause racing the first load — the bed stayed
  /// silent on the default Khush mood until the user switched
  /// moods, even though nothing was muted or pill-paused. Now
  /// the attempt verifies itself: while the bed has never been
  /// audible this session and playback is allowed (started, not
  /// muted, not pill-paused), it retries a couple of times with
  /// a short settle delay. The retries stop the moment the bed
  /// plays, the user mutes / pill-pauses, or the service is
  /// disposed — and they can never unduck the bed under
  /// Music/Tilawat, because by then it has already played once.
  Future<void> start() async {
    if (_started && playing.value) return;
    _started = true;
    _explicitStart = false;
    if (_muted) return;
    final int token = ++_launchToken;
    final AudioTrack track = _mood != null
        ? ambientTracks[_mood]!
        : ambientTracks[Mood.khush]!;
    await _load(track, autoplay: true);
    for (final Duration delay in const <Duration>[
      Duration(milliseconds: 800),
      Duration(seconds: 2),
    ]) {
      if (_hasPlayedOnce || playing.value) return;
      await Future<void>.delayed(delay);
      if (token != _launchToken ||
          !_started ||
          _muted ||
          _userPaused ||
          _hasPlayedOnce ||
          playing.value) {
        return;
      }
      await resume();
    }
  }

  /// Cancels pending launch retries (v1.9.0). The coordinator
  /// calls this the moment Music/Tilawat starts, so a retry can
  /// never bring the bed in underneath a recitation the user
  /// started manually in the first seconds after launch.
  void cancelLaunchRetries() {
    _launchToken++;
  }

  /// Follows the mood. When ambient is playing, cross-fades to the
  /// new loop over 600 ms; when paused/muted, just records the
  /// mood so the next start plays it. No-op when the loop would
  /// not change. v1.2.0: a pill-pause sticks — a mood change
  /// records the mood but never resumes a user-paused bed.
  Future<void> setMood(Mood mood) async {
    _mood = mood;
    _manualTrack = null;
    _explicitStart = false;
    if (!_started || _muted || _userPaused) return;
    final AudioTrack wanted = ambientTracks[mood]!;
    if (wanted == _current && playing.value) return;
    _pendingPlay = true;
    loading.value = true;
    final int token = ++_fadeToken;
    await _fadeTo(0.0, token);
    if (token != _fadeToken) return;
    final bool loaded = await _load(wanted, autoplay: false);
    if (token != _fadeToken || _muted) return;
    if (!loaded) {
      _pendingPlay = false;
      _syncLoading();
      return;
    }
    // v1.15.1: fire play, then fade in — awaiting play() made
    // this fade unreachable (bed silent at volume 0).
    _playNow(reportFailure: false);
    await _fadeTo(_volume, token);
    if (token == _fadeToken) _syncLoading();
  }

  /// Plays one explicit ambient loop from the Audio Studio's Mood
  /// Sounds tab (v1.2.0) — a manual override of the mood-following
  /// bed (e.g. Ocean Dusk, which has no mood). Cross-fades to it
  /// the same way [setMood] does, but never touches [_mood]: the
  /// next mood change returns to the mood loop. An explicit pick
  /// is a play intent, so it clears a pill-pause. No-op while
  /// muted (the pick is remembered by the coordinator; unmuting
  /// plays the mood loop).
  /// Returns true when the pick loaded and playback started
  /// (or is remembered while muted), false on load failure —
  /// surfaced via [playbackErrors] (v1.15.1).
  Future<bool> playTrack(AudioTrack track) async {
    _manualTrack = track;
    _userPaused = false;
    _explicitStart = true;
    if (!_started) _started = true;
    if (_muted) return true;
    if (track == _current && playing.value) return true;
    // Spinner from the tap, across the cross-fade + load.
    _pendingPlay = true;
    loading.value = true;
    final int token = ++_fadeToken;
    await _fadeTo(0.0, token);
    if (token != _fadeToken) return true;
    final bool loaded = await _load(track, autoplay: false);
    if (token != _fadeToken || _muted) return loaded;
    if (!loaded) {
      _pendingPlay = false;
      _syncLoading();
      _reportPlaybackError(
        'Could not play this sound. Check your connection '
        'and try again.',
      );
      return false;
    }
    _playNow(reportFailure: true);
    await _fadeTo(_volume, token);
    if (token == _fadeToken) _syncLoading();
    return true;
  }

  /// Explicit pill-pause (v1.2.0): fades the bed out and holds it
  /// paused until the user taps play again. Mood changes, tab
  /// changes, unmuting and background-resume all respect it.
  Future<void> pauseByUser() async {
    _pendingPlay = false;
    _syncLoading();
    _userPaused = true;
    _launchToken++; // v1.9.0 — a pill-pause cancels launch retries.
    await _fadePause();
  }

  /// Explicit pill-play (v1.2.0): clears the pill-pause and fades
  /// the bed back in (only when started and not muted).
  Future<bool> resumeByUser() async {
    _userPaused = false;
    _explicitStart = true;
    return resume(reportFailure: true);
  }

  /// Fades the bed out and pauses it WITHOUT setting the
  /// pill-pause flag (v1.2.0): used when Music/Tilawat starts, so
  /// the two never clash. The coordinator fades it back in with
  /// [resume] when the music pauses.
  Future<void> duck() async {
    if (!playing.value) return;
    await _fadePause();
  }

  /// Fades the bed back in when it is allowed to play (v1.2.0):
  /// started, not muted, not pill-paused, not already playing.
  /// Used after Music/Tilawat pauses ([duck] counterpart) and by
  /// [resumeFromBackground].
  Future<bool> resume({bool reportFailure = false}) async {
    if (!_started || _muted || _userPaused || playing.value) {
      return playing.value;
    }
    _pendingPlay = true;
    loading.value = true;
    final AudioTrack track =
        _current ??
        (_mood != null ? ambientTracks[_mood]! : ambientTracks[Mood.khush]!);
    bool loaded = true;
    if (_current != track) {
      loaded = await _load(track, autoplay: false);
    }
    final int token = ++_fadeToken;
    if (_muted || _userPaused) {
      _pendingPlay = false;
      _syncLoading();
      return false;
    }
    if (!loaded) {
      _pendingPlay = false;
      _syncLoading();
      if (reportFailure) {
        _reportPlaybackError(
          'Could not play this sound. Check your connection '
          'and try again.',
        );
      }
      return false;
    }
    _playNow(reportFailure: reportFailure);
    await _fadeTo(_volume, token);
    if (token == _fadeToken) _syncLoading();
    return true;
  }

  /// Shared fade-out + pause used by [pauseByUser], [duck] and
  /// [pauseForBackground]. Returns without touching [playing]
  /// when an in-flight fade supersedes it.
  Future<void> _fadePause() async {
    _pendingPlay = false;
    _syncLoading();
    if (!playing.value) return;
    final int token = ++_fadeToken;
    await _fadeTo(0.0, token);
    if (token != _fadeToken) return;
    try {
      await _player.pause();
    } catch (_) {
      // Audio is best-effort; a pause failure just means silence.
    }
  }

  /// Mutes (fades out + pauses) or unmutes (loads the current
  /// mood's loop and fades back in). Persistence lives with the
  /// caller (the user profile).
  Future<void> setMuted(bool muted, {bool resumeOnUnmute = true}) async {
    _muted = muted;
    mutedNotifier.value = muted;
    // v1.9.0 — muting cancels any pending launch retry; unmuting
    // starts the bed itself below, so no retry is needed either.
    _launchToken++;
    final int token = ++_fadeToken;
    if (muted) {
      _pendingPlay = false;
      loading.value = false;
      // v1.14.0 — mute is absolute and immediate: silence the bed
      // AND any thunder clap already sounding, with no fade race
      // a superseding operation can cancel. (The old fade-then-
      // pause returned early when its token was superseded, and
      // never touched the thunder player at all.)
      try {
        await _player.setVolume(0.0);
        await _player.pause();
        await _thunderPlayer.pause();
      } catch (_) {
        // Audio is best-effort.
      }
    } else {
      if (!resumeOnUnmute || !_started || _userPaused) return;
      _explicitStart = true;
      _pendingPlay = true;
      loading.value = true;
      final AudioTrack track =
          _manualTrack ??
          (_mood != null ? ambientTracks[_mood]! : ambientTracks[Mood.khush]!);
      final bool loaded = await _load(track, autoplay: false);
      if (token != _fadeToken || _muted) return;
      if (!loaded) {
        _pendingPlay = false;
        _syncLoading();
        _reportPlaybackError(
          'Could not play this sound. Check your connection '
          'and try again.',
        );
        return;
      }
      _playNow(reportFailure: true);
      await _fadeTo(_volume, token);
      if (token == _fadeToken) _syncLoading();
    }
  }

  /// Pauses for the app going to the background.
  Future<void> pauseForBackground() async {
    await _fadePause();
  }

  /// Resumes after the app returns to the foreground — only when
  /// the service was started, is not muted, and is not held by an
  /// explicit pill-pause (v1.2.0).
  Future<void> resumeFromBackground() async {
    await resume();
  }

  /// Plays one thunder clap, synced to a lightning flash
  /// (v4.12). No-op when muted or when the sample could not be
  /// loaded — the rain loop keeps playing. Safe to call
  /// repeatedly: a strike restarts the clap from the top.
  Future<void> playThunder() async {
    if (_muted || _userPaused || _thunderFailed) return;
    if (!_thunderLoaded) {
      try {
        await _thunderPlayer.setLoopMode(LoopMode.off);
        await _thunderPlayer.setVolume(0.7);
        await _thunderPlayer.setAsset(thunderTrack.assetPath);
        _thunderLoaded = true;
      } catch (_) {
        try {
          await _thunderPlayer.setUrl(thunderTrack.remoteUrl);
          _thunderLoaded = true;
        } catch (_) {
          // Thunder is best-effort: silence is acceptable, and
          // the rain loop keeps playing underneath.
          _thunderFailed = true;
          return;
        }
      }
    }
    if (_muted || _userPaused) return;
    try {
      await _thunderPlayer.seek(Duration.zero);
      if (_muted || _userPaused) return;
      // Fire-and-forget (v1.15.1): no play() is awaited anywhere.
      unawaited(_thunderPlayer.play().catchError((Object _) {}));
    } catch (_) {
      // Best-effort: a failed clap just means silence.
    }
  }

  /// Steps the player volume toward [target] over [fadeDuration]
  /// in ~10 steps. Aborts early when [token] is superseded.
  Future<void> _fadeTo(double target, int token) async {
    double from;
    try {
      from = _player.volume;
    } catch (_) {
      from = 0.0;
    }
    const int steps = 10;
    final int stepMs = fadeDuration.inMilliseconds ~/ steps;
    for (int i = 1; i <= steps; i++) {
      if (token != _fadeToken) return;
      if (_muted && target > 0) return;
      final double v = from + (target - from) * (i / steps);
      try {
        await _player.setVolume(v);
      } catch (_) {
        return;
      }
      if (i < steps) {
        await Future<void>.delayed(Duration(milliseconds: stepMs));
      }
    }
  }

  /// Loads [track], asset first, remote URL on failure, then plays
  /// when [autoplay] is true (fading in from silence). Any failure
  /// leaves [playing] false.
  Future<bool> _load(AudioTrack track, {required bool autoplay}) async {
    final int generation = ++_loadGeneration;
    _current = track;
    if (autoplay && !_muted && !_userPaused) {
      _pendingPlay = true;
      loading.value = true;
    }
    try {
      await _player.setLoopMode(LoopMode.all);
      await _player.setVolume(0.0);
    } catch (_) {
      // Loop/volume are best-effort.
    }
    bool loaded = false;
    try {
      await _player.setAsset(track.assetPath);
      loaded = true;
    } catch (_) {
      loaded = false;
    }
    if (!loaded) {
      try {
        await _player.setUrl(track.remoteUrl);
        loaded = true;
      } catch (_) {
        loaded = false;
      }
    }
    if (generation != _loadGeneration) return true;
    if (!loaded) {
      // No source loaded — clear the current track so the
      // coordinator stops naming a dead loop (v1.3.1), and clear
      // the spinner so failure never spins forever (v1.15.0).
      _current = null;
      _pendingPlay = false;
      loading.value = false;
      return false;
    }
    if (autoplay && !_muted && !_userPaused) {
      _playNow(reportFailure: _explicitStart);
      await _fadeTo(_volume, ++_fadeToken);
      if (generation == _loadGeneration) _syncLoading();
    }
    return true;
  }

  Future<void> dispose() async {
    _launchToken++; // v1.9.0 — no launch retry may fire after this.
    await _stateSub.cancel();
    await _errorSub.cancel();
    playing.dispose();
    loading.dispose();
    playbackErrors.dispose();
    mutedNotifier.dispose();
    try {
      await _player.dispose();
    } catch (_) {
      // Best-effort.
    }
    try {
      await _thunderPlayer.dispose();
    } catch (_) {
      // Best-effort.
    }
  }
}
