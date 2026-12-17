import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Voice notes for the mood log (v1.6.0).
///
/// A note is a short (max 30 seconds) recording saved as an `.m4a`
/// file in the app's documents folder (`voice_notes/<entry-id>.m4a`)
/// and referenced from the entry by path. Notes are LOCAL-ONLY:
/// the cloud sync ([CloudMoodLogService]) only ever sends a day →
/// mood id, so a voice-note path can never leave the device.
///
/// Honest limits:
/// - The mic permission is the gate: [VoiceNoteRecorder.start]
///   returns [VoiceNoteStart.denied] when it is off, and the sheet
///   says so plainly instead of crashing.
/// - The 30-second cap is enforced by a timer inside the recorder:
///   at 30s the take stops itself ([onAutoStop] fires).
/// - Playback state comes ONLY from the player's
///   [AudioPlayer.playerStateStream] (the v1.3.1 discipline) — no
///   hand-flipped `playing` boolean anywhere, so the card's
///   play/pause icon can never lie about the player.
/// - v1.10.3 — recording is MONO voice config and playback runs
///   on just_audio (the same engine as the ambient bed and
///   Music/Tilawat). The old stereo capture + audioplayers
///   playback path could produce a take that silently never
///   played back; every failure now surfaces as a plain message
///   instead of a dead play button.

/// Where a finished recording ended up, and how long it ran.
class VoiceNoteResult {
  const VoiceNoteResult({required this.path, required this.seconds});

  final String path;

  /// Whole seconds, rounded.
  final int seconds;
}

/// Why [VoiceNoteRecorder.start] did (not) start.
enum VoiceNoteStart {
  /// Recording is running.
  started,

  /// The mic permission is off (or the request was denied).
  denied,

  /// The recorder could not start (no mic, platform error, ...).
  error,
}

/// Local voice-note files: one `.m4a` per entry id.
class VoiceNoteStorage {
  VoiceNoteStorage._();

  static const String _dirName = 'voice_notes';

  static Future<Directory> _dir() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory dir = Directory('${docs.path}/$_dirName');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// The file a recording for [entryId] is saved to. The file may
  /// not exist yet — callers check with [exists].
  static Future<String> pathForEntry(String entryId) async {
    final Directory dir = await _dir();
    return '${dir.path}/$entryId.m4a';
  }

  /// Deletes the note file for [entryId], if any. Never throws.
  static Future<void> deleteForEntry(String entryId) async {
    try {
      final String path = await pathForEntry(entryId);
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // A missing or undeletable file is not an error for the log.
    }
  }

  /// Deletes the note at [path], if it exists. Never throws.
  static Future<void> deleteFile(String path) async {
    try {
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // See [deleteForEntry].
    }
  }

  static Future<bool> exists(String path) async {
    try {
      return await File(path).exists();
    } catch (_) {
      return false;
    }
  }
}

/// One voice-note take: mic permission, 30-second cap, live
/// elapsed time + mic level for the soundwave.
class VoiceNoteRecorder {
  VoiceNoteRecorder() : _recorder = AudioRecorder();

  /// Hard cap: a take stops itself at 30 seconds.
  static const int maxSeconds = 30;

  final AudioRecorder _recorder;

  Timer? _capTimer;
  Timer? _tickTimer;
  DateTime? _startedAt;
  String? _path;
  StreamSubscription<Amplitude>? _amplitudeSub;

  /// Seconds recorded so far (ticks while recording).
  final ValueNotifier<Duration> elapsed = ValueNotifier(Duration.zero);

  /// True while a take is running.
  final ValueNotifier<bool> recording = ValueNotifier<bool>(false);

  /// Live mic level 0.0–1.0 for the soundwave bars. 0 when idle.
  final ValueNotifier<double> level = ValueNotifier<double>(0);

  /// Fires when the 30-second cap stops the take by itself. The
  /// widget finishes the UI from the [VoiceNoteResult] it gets
  /// from [stop] — this callback only says "it stopped on its
  /// own, go and collect it".
  VoidCallback? onAutoStop;

  bool _starting = false;
  bool _stopping = false;
  bool _disposed = false;

  /// Starts a take for [entryId]. Returns [VoiceNoteStart.denied]
  /// when the mic permission is off and [VoiceNoteStart.error]
  /// when the mic cannot start (busy in a call, no mic, platform
  /// error) — the caller shows a plain message and nothing
  /// crashes. Never throws.
  Future<VoiceNoteStart> start(String entryId) async {
    if (recording.value) return VoiceNoteStart.started;
    // v1.10.4 — a double-tap must not race two native starts:
    // the second one used to throw into a half-started recorder.
    if (_starting || _stopping || _disposed) return VoiceNoteStart.error;
    _starting = true;
    try {
      final bool allowed = await _recorder.hasPermission();
      if (!allowed) return VoiceNoteStart.denied;
      final String path = await VoiceNoteStorage.pathForEntry(entryId);
      // A re-record replaces the old take: delete the previous
      // file first so the muxer never appends to (or trips over)
      // a stale recording at the same path.
      await VoiceNoteStorage.deleteFile(path);
      await _recorder.start(
        // v1.10.3 — MONO voice config. The plugin defaults
        // (stereo, 44.1kHz, 128kbps) are music settings: stereo
        // mic capture is unreliable on budget Android phones
        // (most have a single mic) and can yield a silent or
        // unplayable take. Mono AAC-LC is what every voice-note
        // app records, and it plays back everywhere.
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 96000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      // Sheet closed while the native start was in flight: the
      // notifiers are disposed, so stop the take we just started
      // and bail out without touching them.
      if (_disposed) {
        try {
          await _recorder.cancel();
        } catch (_) {
          // Already idle.
        }
        return VoiceNoteStart.error;
      }
      _path = path;
      _startedAt = DateTime.now();
      final DateTime startedAt = _startedAt!;
      recording.value = true;
      elapsed.value = Duration.zero;
      level.value = 0;
      _tickTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        elapsed.value = DateTime.now().difference(startedAt);
      });
      _amplitudeSub = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 120))
          .listen((Amplitude amp) {
            // dBFS, roughly -60 (silence) to 0 (loud). Map to 0–1.
            final double v = ((amp.current + 55) / 55).clamp(0.0, 1.0);
            level.value = v;
          }, onError: (_) {});
      _capTimer = Timer(const Duration(seconds: maxSeconds), () {
        // The cap stops the take; the widget collects the result
        // through [stop] when it hears [onAutoStop].
        onAutoStop?.call();
      });
      return VoiceNoteStart.started;
    } catch (e) {
      // Mic busy (e.g. a WhatsApp call holds it), encoder or
      // platform failure: reset the native recorder so the next
      // tap starts from a clean state, and report honestly.
      debugPrint('Voice note start failed: $e');
      await _cleanupTimers();
      if (!_disposed) {
        recording.value = false;
        elapsed.value = Duration.zero;
        level.value = 0;
      }
      _path = null;
      _startedAt = null;
      try {
        await _recorder.cancel();
      } catch (_) {
        // Already idle — nothing to reset.
      }
      return VoiceNoteStart.error;
    } finally {
      _starting = false;
    }
  }

  /// Stops the take and returns where it landed + how long it ran.
  /// Returns null when nothing was recording. Never throws.
  Future<VoiceNoteResult?> stop() async {
    if (!recording.value || _stopping) return null;
    _stopping = true;
    try {
      return await _stopTake();
    } finally {
      _stopping = false;
    }
  }

  Future<VoiceNoteResult?> _stopTake() async {
    await _cleanupTimers();
    recording.value = false;
    level.value = 0;
    try {
      final String? stoppedPath = await _recorder.stop();
      final String path = stoppedPath ?? _path ?? '';
      final DateTime start = _startedAt ?? DateTime.now();
      final int seconds = DateTime.now()
          .difference(start)
          .inSeconds
          .clamp(0, maxSeconds);
      _path = null;
      _startedAt = null;
      if (path.isEmpty) return null;
      // A sub-second tap is not a note — drop the empty file.
      if (seconds < 1) {
        await VoiceNoteStorage.deleteFile(path);
        return null;
      }
      // v1.10.3 — never save an entry pointing at a file that
      // cannot play. A real 1s mono AAC take is ~12KB; anything
      // missing or near-empty means capture failed (mic/encoder),
      // so drop it and let the sheet say so plainly instead of
      // saving a dead voice note.
      final File file = File(path);
      final int length = await file.exists() ? await file.length() : 0;
      if (length < 1024) {
        debugPrint(
          'Voice note discarded: $path is $length bytes '
          'after ${seconds}s (capture failed).',
        );
        await VoiceNoteStorage.deleteFile(path);
        return null;
      }
      return VoiceNoteResult(path: path, seconds: seconds);
    } catch (e) {
      debugPrint('Voice note stop failed: $e');
      _path = null;
      _startedAt = null;
      try {
        await _recorder.cancel();
      } catch (_) {
        // Already idle.
      }
      return null;
    }
  }

  /// Discards the take in progress (and its file). Never throws.
  Future<void> cancel() async {
    await _cleanupTimers();
    recording.value = false;
    level.value = 0;
    try {
      await _recorder.cancel();
    } catch (_) {
      // The take is gone either way.
    }
    _path = null;
    _startedAt = null;
  }

  Future<void> _cleanupTimers() async {
    _capTimer?.cancel();
    _capTimer = null;
    _tickTimer?.cancel();
    _tickTimer = null;
    await _amplitudeSub?.cancel();
    _amplitudeSub = null;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    // Detach first: no auto-stop callback may fire into a sheet
    // that is being torn down.
    onAutoStop = null;
    await cancel();
    elapsed.dispose();
    recording.dispose();
    level.dispose();
    try {
      await _recorder.dispose();
    } catch (_) {
      // Dispose is best-effort.
    }
  }
}

/// What a [VoiceNotePlayer.toggle] tap did — so the card can
/// say exactly what happened instead of a generic failure (or,
/// worse, silence).
enum VoiceNoteToggle {
  /// Playback started from the top.
  started,

  /// The playing note was paused.
  paused,

  /// A paused note resumed in place.
  resumed,

  /// The file is gone (or empty) — e.g. an entry saved before
  /// the v1.10.2 draft fix pointed at an orphaned recording.
  missing,

  /// The file exists but could not be played (corrupt take).
  failed,

  /// A load is already in flight (v1.15.0): the tap was ignored
  /// so double-taps cannot stack loads or cancel a note that is
  /// just about to start.
  ignored,
}

/// Plays voice notes back from timeline cards (v1.6.0).
///
/// ONE player for the whole Log page: tapping a second card stops
/// the first note, so two notes never talk over each other.
///
/// v1.10.3 — playback runs on just_audio, the same engine as the
/// ambient bed and Music/Tilawat (audioplayers is gone). The old
/// path could fail silently: a corrupt/empty take made the
/// player error asynchronously AFTER toggle had already reported
/// success, so the play button simply did nothing. Now the file
/// is checked before play, load errors return
/// [VoiceNoteToggle.failed], and late playback errors fire
/// [onPlaybackError] — the card always says what happened.
///
/// Playback state is driven EXCLUSIVELY by
/// [AudioPlayer.playerStateStream] (the v1.3.1 discipline):
/// [playing] is true exactly while the player reports playing,
/// and [currentPath] clears when the note finishes or stops —
/// nothing here flips state by hand except clearing on error.
class VoiceNotePlayer {
  VoiceNotePlayer() : _player = AudioPlayer() {
    _live.add(this);
    _stateSub = _player.playerStateStream.listen(_onPlayerState);
    _errorSub = _player.playbackEventStream.listen(
      (_) {},
      onError: _onPlaybackError,
    );
    // v1.15.0 — elapsed seconds for the card. The notifier only
    // changes when the whole second changes, and only the time
    // label listens to it, so playback never rebuilds the card
    // or the Log list every second.
    _positionSub = _player.positionStream.listen((Duration position) {
      if (currentPath.value == null) return;
      int seconds = position.inSeconds;
      final int? total = durationSeconds.value;
      if (total != null && total > 0 && seconds > total) seconds = total;
      if (seconds < 0) seconds = 0;
      if (positionSeconds.value != seconds) {
        positionSeconds.value = seconds;
      }
    });
    _durationSub = _player.durationStream.listen((Duration? duration) {
      if (duration == null) return;
      final int seconds = duration.inSeconds;
      if (durationSeconds.value != seconds) {
        durationSeconds.value = seconds;
      }
    });
  }

  /// Every live player, so the absolute speaker mute (v1.14.0)
  /// can silence a note that is already playing — the player is
  /// owned by the Log page, outside the AudioCoordinator, and
  /// muting mid-note used to leave it audible under a muted
  /// speaker icon (v1.14.1).
  static final Set<VoiceNotePlayer> _live = <VoiceNotePlayer>{};

  /// Pauses any playing voice note (position kept, so the card
  /// can resume it after unmuting). Never throws.
  static Future<void> pauseAllForMute() async {
    for (final VoiceNotePlayer player in List<VoiceNotePlayer>.of(_live)) {
      if (!player.playing.value) continue;
      player._starting = false;
      player.loading.value = false;
      player.loadingPath.value = null;
      try {
        await player._player.pause();
      } catch (_) {
        // Best-effort: mute must never throw.
      }
    }
  }

  final AudioPlayer _player;
  late final StreamSubscription<PlayerState> _stateSub;
  late final StreamSubscription<PlaybackEvent> _errorSub;
  late final StreamSubscription<Duration> _positionSub;
  late final StreamSubscription<Duration?> _durationSub;

  /// Path of the note currently loaded, or null when idle.
  final ValueNotifier<String?> currentPath = ValueNotifier<String?>(null);

  /// True exactly while the player reports playing.
  final ValueNotifier<bool> playing = ValueNotifier<bool>(false);

  /// True from the tap until the note is actually playing (or
  /// fails/pauses/completes) — the card shows a spinner instead
  /// of a stale play icon (v1.15.0).
  final ValueNotifier<bool> loading = ValueNotifier<bool>(false);

  /// Path whose load is in flight, so only that card spins.
  final ValueNotifier<String?> loadingPath = ValueNotifier<String?>(null);

  /// Whole seconds played of the current note (v1.15.0). Pause
  /// keeps it; completion/stop resets it to zero.
  final ValueNotifier<int> positionSeconds = ValueNotifier<int>(0);

  /// Player-reported duration of the current note, when known.
  /// The card falls back to the stored duration until this lands.
  final ValueNotifier<int?> durationSeconds = ValueNotifier<int?>(null);

  /// Fires when playback fails AFTER [toggle] already reported
  /// started/resumed (async platform error). The Log page shows
  /// a plain snackbar; without this the failure was silent.
  VoidCallback? onPlaybackError;

  /// The file actually loaded in the player (resume is only
  /// valid while this matches [currentPath]).
  String? _loadedPath;

  /// A tap-initiated start/resume has not reached audible
  /// playback yet. Keeps [loading] true across the gap between
  /// the tap and the player's first loading/playing state.
  bool _starting = false;

  /// Invalidates an in-flight toggle when stop/error supersedes
  /// it, so a late load cannot resurrect a stopped note.
  int _toggleGeneration = 0;

  void _clearLoading() {
    _starting = false;
    loading.value = false;
    loadingPath.value = null;
  }

  void _onPlayerState(PlayerState state) {
    final bool completed = state.processingState == ProcessingState.completed;
    playing.value = state.playing && !completed;
    if (completed) {
      // The note ended: no card shows a pause icon for a
      // finished note, and the next tap reloads from the top.
      _toggleGeneration++;
      _clearLoading();
      currentPath.value = null;
      _loadedPath = null;
      positionSeconds.value = 0;
      durationSeconds.value = null;
      return;
    }
    if (state.playing) {
      _clearLoading();
    } else if (state.processingState == ProcessingState.loading ||
        state.processingState == ProcessingState.buffering) {
      if (currentPath.value != null || loadingPath.value != null) {
        loading.value = true;
      }
    } else if (!_starting) {
      loading.value = false;
      loadingPath.value = null;
    }
  }

  void _onPlaybackError(Object error, StackTrace stackTrace) {
    debugPrint('Voice note playback error: $error');
    _toggleGeneration++;
    _clearLoading();
    playing.value = false;
    currentPath.value = null;
    _loadedPath = null;
    positionSeconds.value = 0;
    durationSeconds.value = null;
    onPlaybackError?.call();
  }

  /// Play / pause for the note at [path]. Tapping the playing
  /// note pauses it; tapping a paused note resumes it; tapping a
  /// different note switches to it. The result says exactly
  /// what happened so the card can message honestly.
  Future<VoiceNoteToggle> toggle(String path) async {
    // Double-tap while a note is loading: ignored consistently.
    // A buffering-but-audible note can still be paused.
    if (loading.value && !playing.value) {
      return VoiceNoteToggle.ignored;
    }
    final int generation = ++_toggleGeneration;
    try {
      if (currentPath.value == path && playing.value) {
        _clearLoading();
        await _player.pause();
        return VoiceNoteToggle.paused;
      }
      if (currentPath.value == path && !playing.value && _loadedPath == path) {
        _starting = true;
        loadingPath.value = path;
        loading.value = true;
        _play();
        return VoiceNoteToggle.resumed;
      }
      // Spinner from the tap itself, before the file check/load.
      _starting = true;
      loadingPath.value = path;
      loading.value = true;
      // Never hand the player a missing or empty file: entries
      // saved before the v1.10.2 draft fix can point at
      // orphaned recordings, and those must say so plainly.
      final File file = File(path);
      if (!await file.exists() || await file.length() == 0) {
        if (generation == _toggleGeneration) _clearLoading();
        return VoiceNoteToggle.missing;
      }
      if (generation != _toggleGeneration) {
        return VoiceNoteToggle.ignored;
      }
      currentPath.value = path;
      positionSeconds.value = 0;
      durationSeconds.value = null;
      await _player.setLoopMode(LoopMode.off);
      await _player.setVolume(1.0);
      // A corrupt take throws here (PlayerException) instead of
      // failing silently later — that is the honest-failure path.
      await _player.setFilePath(path);
      if (generation != _toggleGeneration) {
        return VoiceNoteToggle.ignored;
      }
      _loadedPath = path;
      _play();
      return VoiceNoteToggle.started;
    } catch (e) {
      debugPrint('Voice note toggle failed for $path: $e');
      if (generation == _toggleGeneration) {
        _clearLoading();
        playing.value = false;
        currentPath.value = null;
        _loadedPath = null;
        positionSeconds.value = 0;
        durationSeconds.value = null;
      }
      return VoiceNoteToggle.failed;
    }
  }

  /// Starts playback without awaiting it: just_audio's play()
  /// future only completes when playback pauses/completes, so
  /// awaiting it would hang the tap handler for the whole note.
  /// Late errors are routed to [_onPlaybackError] instead of
  /// being swallowed.
  void _play() {
    unawaited(
      _player.play().catchError((Object e, StackTrace st) {
        _onPlaybackError(e, st);
      }),
    );
  }

  /// Stops playback (e.g. when leaving the Log page). Never throws.
  Future<void> stop() async {
    _toggleGeneration++;
    _clearLoading();
    try {
      await _player.stop();
    } catch (_) {
      // Already stopped.
    }
    playing.value = false;
    currentPath.value = null;
    _loadedPath = null;
    positionSeconds.value = 0;
    durationSeconds.value = null;
  }

  void dispose() {
    _live.remove(this);
    _stateSub.cancel();
    _errorSub.cancel();
    _positionSub.cancel();
    _durationSub.cancel();
    currentPath.dispose();
    playing.dispose();
    loading.dispose();
    loadingPath.dispose();
    positionSeconds.dispose();
    durationSeconds.dispose();
    unawaited(_player.dispose());
  }
}

/// Small helper: whole-second durations as `m:ss`.
String formatVoiceSeconds(int seconds) {
  final int s = math.max(0, seconds);
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
