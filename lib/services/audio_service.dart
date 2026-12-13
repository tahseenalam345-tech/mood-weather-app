import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import 'audio_prefix_cache_service.dart';
import 'user_profile_service.dart';

/// One audio track: a bundled asset plus the stable public URL the
/// same file was downloaded from. When the asset is missing (a fresh
/// clone — binary MP3s cannot be pushed to GitHub via the API), the
/// service streams the remote URL instead, so the app never crashes
/// and music still plays.
///
/// v1.7.0 (APK shrink): Tilawat + Calm Music are [streamFirst] —
/// their MP3s (~52 MB) are no longer bundled, so the player goes
/// straight to [remoteUrl] and never attempts the deleted asset
/// (no failed-asset delay or error flash). The ambient loops and
/// the thunder clap stay bundled and asset-first exactly as
/// before; only [AudioService] honours this flag, and every track
/// it plays is Tilawat or Calm Music.
class AudioTrack {
  const AudioTrack({
    required this.assetPath,
    required this.remoteUrl,
    this.streamFirst = false,
  });

  /// e.g. 'assets/audio/khush.mp3'. For [streamFirst] tracks this
  /// is now only the registry identity (sheet highlight, pill
  /// naming) plus an offline fallback if the file still exists.
  final String assetPath;

  /// Stable public direct-download URL for the same file.
  final String remoteUrl;

  /// True for Tilawat + Calm Music (v1.7.0): stream [remoteUrl]
  /// first, fall back to the bundled asset only if streaming
  /// fails. False (ambient loops, thunder): asset first, remote
  /// URL only when the asset is missing.
  final bool streamFirst;
}

/// Per-mood background music + Tilawat (v2).
///
/// - Music mode: one ambient track per mood; switching mood switches
///   the track (looped). Tilawat mode: the recitation plays instead,
///   whatever the mood.
/// - The player starts paused; the user starts it from the AppBar
///   play button (and the setting). Audio never auto-starts — mobile
///   browsers / OS policy and politeness both argue against it.
/// - Every failure (missing asset, no network, missing plugin) is
///   swallowed: the service reports `playing == false` and the app
///   keeps working silently.
class AudioService {
  AudioService({AudioPlayer? player}) : _player = player ?? AudioPlayer() {
    // v1.3.1 — the player is the ONLY source of truth for playback
    // state: every play/pause/loading/completed event comes from
    // playerStateStream. Nothing in this class flips `playing` by
    // hand any more — the old hand-flipped mirror is what desynced
    // the pill and the sheet rows from the real player.
    _stateSub = _player.playerStateStream.listen(_onPlayerState);
    _errorSub = _player.playbackEventStream.listen(
      (_) {},
      onError: _onPlaybackError,
    );
  }

  final AudioPlayer _player;

  late final StreamSubscription<PlayerState> _stateSub;
  late final StreamSubscription<PlaybackEvent> _errorSub;

  /// First-seconds prefix cache (v1.15.0): a verified prefix is
  /// served from disk and streaming continues from there; any
  /// cache failure falls back to plain streaming below.
  final AudioPrefixCacheService _prefixCache = AudioPrefixCacheService.instance;

  /// A tap-initiated play has not reached the player yet, so
  /// [loading] is true from the tap itself (v1.15.0), not only
  /// once the player reports loading/buffering.
  bool _pendingPlay = false;

  /// Invalidates stale async loads when a newer pick supersedes
  /// one still streaming in.
  int _loadGeneration = 0;

  bool _usingPrefixCache = false;
  bool _prefixFallbackAttempted = false;
  bool _lastAutoplayIntent = false;

  /// Local asset + remote fallback per mood (CC0 ambient, Internet
  /// Archive) and for Tilawat (Alafasy, Ayat al-Kursi, everyayah.com).
  static const Map<Mood, AudioTrack> musicTracks = {
    Mood.khush: AudioTrack(
      assetPath: 'assets/audio/khush.mp3',
      remoteUrl: 'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_bright_v1.mp3',
      streamFirst: true,
    ),
    Mood.udaas: AudioTrack(
      assetPath: 'assets/audio/udaas.mp3',
      remoteUrl: 'https://archive.org/download/rain-sounds-gentle-rain-thunderstorms/gentle-rainfall-16960.mp3',
      streamFirst: true,
    ),
    Mood.ghussa: AudioTrack(
      assetPath: 'assets/audio/ghussa.mp3',
      remoteUrl: 'https://archive.org/download/CubeDronebeginning/cube%20drone%20%28beginning%29.mp3',
      streamFirst: true,
    ),
    Mood.thakaHua: AudioTrack(
      assetPath: 'assets/audio/thaka.mp3',
      remoteUrl:
          'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_calm_v3.mp3',
      streamFirst: true,
    ),
    Mood.pareshan: AudioTrack(
      assetPath: 'assets/audio/pareshan.mp3',
      remoteUrl:
          'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_warm_v1.mp3',
      streamFirst: true,
    ),
    Mood.purSukoon: AudioTrack(
      assetPath: 'assets/audio/sukoon.mp3',
      remoteUrl:
          'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_calm_v1.mp3',
      streamFirst: true,
    ),
  };

  static const AudioTrack tilawatTrack = AudioTrack(
    assetPath: 'assets/audio/tilawat.mp3',
    remoteUrl: 'https://everyayah.com/data/Alafasy_128kbps/002255.mp3',
    streamFirst: true,
  );

  AudioChoice _choice = AudioChoice.music;

  /// v1.14.0 — absolute speaker mute. The AppBar speaker used to
  /// mute ONLY the ambient bed, so Music/Tilawat kept playing
  /// under a muted icon. While true this player never starts:
  /// explicit picks load paused and play on unmute instead.
  bool _muted = false;
  bool get isMuted => _muted;

  Mood? _mood;
  AudioTrack? _current;
  bool _started = false;

  /// A track the user picked explicitly from the Audio Studio sheet
  /// (v1.2.0). While set, mood changes must NOT switch the track:
  /// the pick stays until the user picks something else or flips
  /// the Music/Tilawat choice in Settings. Null means the player
  /// follows the mood under the current choice.
  AudioTrack? _specificTrack;

  /// The explicitly picked track, if any (v1.2.0).
  AudioTrack? get specificTrack => _specificTrack;

  /// True when a track is loaded but paused (v1.2.0) — the pill
  /// can resume it without re-picking.
  bool get hasLoadedTrack => _started && _current != null;

  /// Whether audio is currently playing. Driven EXCLUSIVELY by
  /// [playerStateStream] (see [_onPlayerState]) — never set by
  /// hand. Listened to by the coordinator, which drives the pill
  /// and the Audio Studio sheet.
  final ValueNotifier<bool> playing = ValueNotifier<bool>(false);

  /// True while the player is loading or buffering a track
  /// (v1.3.1) — also driven exclusively by [playerStateStream].
  /// The pill and the sheet rows show a spinner while this is
  /// true for the active track.
  final ValueNotifier<bool> loading = ValueNotifier<bool>(false);

  /// Increments every time the player reports a track completed
  /// (v1.3.1). The coordinator listens and hands the soundscape
  /// back to the ambient bed — a finished recitation must not
  /// leave the bed ducked and the pill naming a dead track.
  final ValueNotifier<int> completedCount = ValueNotifier<int>(0);

  /// Playback failures the user should hear about (v1.15.1): a
  /// load that never starts, a resume that throws, or a late
  /// stream error with no fallback left. [lastPlaybackError]
  /// holds the plain-language message; this counter increments
  /// per failure so the coordinator/shell can snackbar it —
  /// a tapped Tilawat/Music row must never fail silently.
  final ValueNotifier<int> playbackErrors = ValueNotifier<int>(0);
  String? lastPlaybackError;
  DateTime? _lastErrorAt;

  void _reportPlaybackError(String message) {
    // One failure can arrive twice (play() future + playback
    // event stream); collapse repeats inside 2 seconds.
    final DateTime now = DateTime.now();
    if (_lastErrorAt != null &&
        now.difference(_lastErrorAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastErrorAt = now;
    lastPlaybackError = message;
    playbackErrors.value++;
  }

  /// Fires play() WITHOUT awaiting it (v1.15.1): just_audio's
  /// play() future completes only on pause/stop/completion, and
  /// with LoopMode.all that is effectively never — awaiting it
  /// hung every caller (coordinator pending/spinner forever,
  /// duck-after-play unreachable). Same pattern as
  /// VoiceNotePlayer._play: late errors route to the reporter,
  /// and playerStateStream clears the pending spinner the
  /// moment sound actually starts.
  void _playNow() {
    unawaited(
      _player.play().catchError((Object e, StackTrace st) {
        _pendingPlay = false;
        _syncLoading();
        // Paused/muted since the tap: not a failure to report.
        if (!_lastAutoplayIntent || _muted) return;
        _reportPlaybackError(
          'Could not play this track. Check your connection '
          'and try again.',
        );
      }),
    );
  }

  /// The track currently loaded (null until the first play).
  AudioTrack? get currentTrack => _current;

  AudioChoice get choice => _choice;

  /// The one place playback state is ever written (v1.3.1):
  /// straight from just_audio's playerStateStream. `playing`
  /// follows the player's real `playing` flag — a completion, a
  /// playback error, a dropped stream or an OS interruption all
  /// flip it off here, so the pill and the sheet can never show
  /// Pause while the player is actually stopped.
  void _syncLoading() {
    loading.value =
        _pendingPlay ||
        _player.processingState == ProcessingState.loading ||
        _player.processingState == ProcessingState.buffering;
  }

  void _onPlayerState(PlayerState state) {
    playing.value = state.playing;
    if (state.playing ||
        state.processingState == ProcessingState.completed ||
        // Play was fired but the player settled ready/idle and
        // NOT playing (focus denied, dead stream): the start
        // attempt is over, so the spinner must not hang.
        (_pendingPlay &&
            !state.playing &&
            (state.processingState == ProcessingState.ready ||
                state.processingState == ProcessingState.idle))) {
      _pendingPlay = false;
    }
    loading.value =
        _pendingPlay ||
        state.processingState == ProcessingState.loading ||
        state.processingState == ProcessingState.buffering;
    if (state.processingState == ProcessingState.completed) {
      _lastAutoplayIntent = false;
      completedCount.value++;
    }
  }

  /// Late playback error (v1.15.0): if the prefix-cache source
  /// failed mid-stream, retry once as plain streaming (then the
  /// bundled asset) at the same position instead of going
  /// silent. Any other error just clears the loading state.
  void _onPlaybackError(Object error, StackTrace stackTrace) {
    final AudioTrack? track = _current;
    if (track == null || !_usingPrefixCache || _prefixFallbackAttempted) {
      _pendingPlay = false;
      loading.value = false;
      // Late error with no fallback left (v1.15.1): surface it
      // instead of going silent under a stale pill. Only when
      // playback was actually wanted — a paused/idle player
      // erroring in the background needs no snackbar.
      if (track != null && (_lastAutoplayIntent || playing.value)) {
        _lastAutoplayIntent = false;
        _reportPlaybackError(
          'Playback stopped — check your connection and tap '
          'play to try again.',
        );
      }
      return;
    }
    _prefixFallbackAttempted = true;
    _usingPrefixCache = false;
    final int generation = ++_loadGeneration;
    final Duration position = _player.position;
    final bool autoplay = _lastAutoplayIntent && !_muted;
    _pendingPlay = autoplay;
    _syncLoading();
    unawaited(() async {
      bool loaded = false;
      try {
        await _player.setUrl(track.remoteUrl);
        loaded = true;
      } catch (_) {
        loaded = false;
      }
      if (!loaded) {
        try {
          await _player.setAsset(track.assetPath);
          loaded = true;
        } catch (_) {
          loaded = false;
        }
      }
      if (generation != _loadGeneration) return;
      if (!loaded) {
        _current = null;
        _pendingPlay = false;
        loading.value = false;
        if (autoplay) {
          _reportPlaybackError(
            'Could not play this track. Check your connection '
            'and try again.',
          );
        }
        return;
      }
      try {
        if (position > Duration.zero) await _player.seek(position);
      } catch (_) {
        // Seek is best-effort; playback continues from the top.
      }
      // v1.15.1: never await play() — see _playNow. Pending
      // clears from playerStateStream when sound starts.
      if (autoplay && generation == _loadGeneration) _playNow();
    }());
  }

  /// The track that should play for [mood] under the current choice.
  AudioTrack trackFor(Mood mood) {
    if (_choice == AudioChoice.tilawat) return tilawatTrack;
    return musicTracks[mood]!;
  }

  /// Sets the mood the music follows. If audio is already playing,
  /// the track switches (looped); if paused, the new track is loaded
  /// so the next play starts it. No-op when the track would not
  /// change. v1.2.0: a track the user picked explicitly from the
  /// Audio Studio sheet is NEVER switched by a mood change — the
  /// pick stays until the user picks something else or flips the
  /// Music/Tilawat choice in Settings.
  Future<void> setMood(Mood mood) async {
    _mood = mood;
    if (!_started || _specificTrack != null) return;
    final AudioTrack wanted = trackFor(mood);
    if (wanted == _current && playing.value) return;
    await _load(wanted, autoplay: playing.value && !_muted);
  }

  /// Switches between Music and Tilawat. Reloads the track for the
  /// current mood under the new choice. v1.2.0: an explicit sheet
  /// pick is cleared — the Settings choice is authoritative for
  /// the default, mood-following track.
  Future<void> setChoice(AudioChoice choice) async {
    if (choice == _choice && _started) return;
    _choice = choice;
    _specificTrack = null;
    if (!_started || _mood == null) return;
    await _load(trackFor(_mood!), autoplay: playing.value && !_muted);
  }

  /// Plays one explicit track from the Audio Studio sheet
  /// (v1.2.0): a Tilawat recitation or a calm instrumental. The
  /// track becomes the specific track, so mood changes no longer
  /// switch it. When the same track is already loaded but paused,
  /// playback resumes in place — the position is kept, which
  /// matters for a 17-minute Yaseen.
  /// Returns true when the track loaded and playback was
  /// started (or queued while muted), false on load failure —
  /// the coordinator ducks the bed only on true (v1.15.1).
  Future<bool> playTrack(AudioTrack track) async {
    _started = true;
    _specificTrack = track;
    if (_current == track) {
      if (playing.value) return true;
      return _resumeCurrent();
    }
    return _load(track, autoplay: !_muted);
  }

  /// Starts playback (loads the current mood's track first, or
  /// resumes the explicitly picked track when one is set). Safe to
  /// call repeatedly — a second call while playing is a no-op.
  /// v1.2.0: when the wanted track is already loaded but paused,
  /// playback resumes in place instead of reloading from the top.
  Future<bool> play() async {
    _started = true;
    final AudioTrack track =
        _specificTrack ??
        (_mood != null ? trackFor(_mood!) : musicTracks[Mood.khush]!);
    if (_current == track) {
      if (playing.value) return true;
      return _resumeCurrent();
    }
    return _load(track, autoplay: !_muted);
  }

  /// Absolute mute (v1.14.0): pausing + volume-zeroing this
  /// player too, not just the ambient bed. Unmuting restores the
  /// volume; the coordinator decides whether playback resumes
  /// (only when it was playing before the mute, or was picked
  /// explicitly while muted).
  Future<void> setMuted(bool muted) async {
    _muted = muted;
    if (muted) {
      _pendingPlay = false;
      loading.value = false;
    }
    try {
      if (muted) {
        await _player.setVolume(0.0);
        await _player.pause();
      } else {
        await _player.setVolume(0.5);
      }
    } catch (_) {
      // Audio is best-effort.
    }
  }

  /// Pauses playback (keeps the track loaded). The stream reports
  /// the pause — nothing is flipped here by hand (v1.3.1).
  Future<void> pause() async {
    _pendingPlay = false;
    _lastAutoplayIntent = false;
    try {
      await _player.pause();
    } catch (_) {
      // Audio is best-effort; a pause failure just means silence.
    }
    _syncLoading();
  }

  /// Toggles play / pause.
  Future<void> toggle() async {
    if (playing.value) {
      await pause();
    } else {
      await play();
    }
  }

  /// Resumes the already-loaded track in place (v1.2.0): just_audio
  /// keeps the position across pause(), so a paused Yaseen resumes
  /// where it stopped instead of restarting from the top.
  Future<bool> _resumeCurrent() async {
    // Muted pick: queued intent, plays on unmute — not a failure.
    if (_muted) return true;
    _lastAutoplayIntent = true;
    _pendingPlay = true;
    loading.value = true;
    // v1.15.1: fire-and-forget — awaiting play() hung until
    // pause/completion. Pending clears when the stream reports
    // playing (or ready/idle-not-playing, or an error).
    _playNow();
    return true;
  }

  /// Loads [track], then plays when [autoplay] is true. Any
  /// failure leaves [playing] false.
  ///
  /// v1.7.0 — every track this service plays is Tilawat or Calm
  /// Music, and all of them are [AudioTrack.streamFirst]: the
  /// remote URL is attempted FIRST and the bundled asset only as
  /// an offline fallback (the MP3s are no longer bundled, so an
  /// asset-first attempt would always fail first). A track
  /// without the flag keeps the old asset-first order.
  Future<bool> _load(AudioTrack track, {required bool autoplay}) async {
    final int generation = ++_loadGeneration;
    _current = track;
    _usingPrefixCache = false;
    _prefixFallbackAttempted = false;
    _lastAutoplayIntent = autoplay;
    if (autoplay && !_muted) {
      // Spinner from the tap, before any network/disk work.
      _pendingPlay = true;
      loading.value = true;
    }
    try {
      await _player.setLoopMode(LoopMode.all);
      await _player.setVolume(_muted ? 0.0 : 0.5);
    } catch (_) {
      // Loop/volume are best-effort.
    }
    if (generation != _loadGeneration) return true;
    bool loaded = false;
    if (track.streamFirst) {
      // v1.15.0 — verified first-seconds prefix first: playback
      // starts from disk and streams on from the prefix end.
      final AudioSource? prefixSource = await _prefixCache.sourceFor(
        id: track.assetPath,
        url: track.remoteUrl,
      );
      if (generation != _loadGeneration) return true;
      if (prefixSource != null) {
        try {
          await _player.setAudioSource(prefixSource);
          loaded = true;
          _usingPrefixCache = true;
        } catch (_) {
          loaded = false;
          _usingPrefixCache = false;
        }
      }
      if (!loaded) {
        try {
          await _player.setUrl(track.remoteUrl);
          loaded = true;
        } catch (_) {
          // Stream failed (offline?) — fall through to the asset.
          loaded = false;
        }
      }
      if (!loaded) {
        try {
          await _player.setAsset(track.assetPath);
          loaded = true;
        } catch (_) {
          loaded = false;
        }
      }
    } else {
      try {
        await _player.setAsset(track.assetPath);
        loaded = true;
      } catch (_) {
        // Asset missing (fresh clone) — fall through to the URL.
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
    }
    if (generation != _loadGeneration) return true;
    if (!loaded) {
      // Nothing loaded — the player has no source, so the stream
      // reports not-playing on its own. Clear the current track so
      // `hasLoadedTrack` stays honest (v1.3.1), and clear the
      // spinner so a failure never spins forever (v1.15.0).
      _current = null;
      _pendingPlay = false;
      loading.value = false;
      if (autoplay && !_muted) {
        _reportPlaybackError(
          'Could not play this track. Check your connection '
          'and try again.',
        );
      }
      return false;
    }
    // Re-check mute after the async load: a mute pressed while
    // the track was streaming in must still win.
    // v1.15.1: fire-and-forget play() — the caller (coordinator)
    // must regain control immediately to duck the bed and clear
    // its pending spinner; _pendingPlay clears from the state
    // stream when sound starts.
    if (autoplay && !_muted) {
      _playNow();
    } else {
      _pendingPlay = false;
      _syncLoading();
    }
    return true;
  }

  Future<void> dispose() async {
    await _stateSub.cancel();
    await _errorSub.cancel();
    playing.dispose();
    loading.dispose();
    completedCount.dispose();
    playbackErrors.dispose();
    try {
      await _player.dispose();
    } catch (_) {
      // Best-effort.
    }
  }
}
