import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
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
///   [AudioPlayer.onPlayerStateChanged] stream (the v1.3.1
///   discipline) — no hand-flipped `playing` boolean anywhere, so
///   the card's play/pause icon can never lie about the player.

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

  /// Starts a take for [entryId]. Returns [VoiceNoteStart.denied]
  /// when the mic permission is off — the caller shows a plain
  /// message and nothing crashes. Never throws.
  Future<VoiceNoteStart> start(String entryId) async {
    if (recording.value) return VoiceNoteStart.started;
    try {
      final bool allowed = await _recorder.hasPermission();
      if (!allowed) return VoiceNoteStart.denied;
      final String path = await VoiceNoteStorage.pathForEntry(entryId);
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      _path = path;
      _startedAt = DateTime.now();
      final DateTime startedAt = _startedAt!;
      recording.value = true;
      elapsed.value = Duration.zero;
      level.value = 0;
      _tickTimer = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) {
          elapsed.value = DateTime.now().difference(startedAt);
        },
      );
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
    } catch (_) {
      await _cleanupTimers();
      recording.value = false;
      return VoiceNoteStart.error;
    }
  }

  /// Stops the take and returns where it landed + how long it ran.
  /// Returns null when nothing was recording. Never throws.
  Future<VoiceNoteResult?> stop() async {
    if (!recording.value) return null;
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
      return VoiceNoteResult(path: path, seconds: seconds);
    } catch (_) {
      return null;
    }
  }

  /// Discards the take in progress (and its file). Never throws.
  Future<void> cancel() async {
    if (!recording.value) return;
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

/// Plays voice notes back from timeline cards (v1.6.0).
///
/// ONE player for the whole Log page: tapping a second card stops
/// the first note, so two notes never talk over each other.
///
/// Playback state is driven EXCLUSIVELY by
/// [AudioPlayer.onPlayerStateChanged] (the v1.3.1 discipline):
/// [playing] is true exactly while the player reports
/// [PlayerState.playing], and [currentPath] clears when the note
/// finishes or stops — nothing here flips state by hand.
class VoiceNotePlayer {
  VoiceNotePlayer() : _player = AudioPlayer() {
    _stateSub = _player.onPlayerStateChanged.listen(_onPlayerState);
    _completeSub = _player.onPlayerComplete.listen((_) {
      // The note ended: not playing any more, and no card shows
      // a pause icon for a finished note.
      playing.value = false;
      currentPath.value = null;
    });
  }

  final AudioPlayer _player;
  late final StreamSubscription<PlayerState> _stateSub;
  late final StreamSubscription<void> _completeSub;

  /// Path of the note currently loaded, or null when idle.
  final ValueNotifier<String?> currentPath = ValueNotifier<String?>(null);

  /// True exactly while the player reports `playing`.
  final ValueNotifier<bool> playing = ValueNotifier<bool>(false);

  void _onPlayerState(PlayerState state) {
    if (state == PlayerState.playing) {
      playing.value = true;
    } else if (state == PlayerState.paused ||
        state == PlayerState.stopped ||
        state == PlayerState.completed ||
        state == PlayerState.disposed) {
      playing.value = false;
      if (state == PlayerState.completed ||
          state == PlayerState.stopped) {
        currentPath.value = null;
      }
    }
  }

  /// Play / pause for the note at [path]. Tapping the playing
  /// note pauses it; tapping a paused note resumes it; tapping a
  /// different note switches to it. Returns false when the file
  /// is gone or playback failed — the card then says so plainly.
  Future<bool> toggle(String path) async {
    try {
      if (currentPath.value == path && playing.value) {
        await _player.pause();
        return true;
      }
      if (currentPath.value == path && !playing.value) {
        await _player.resume();
        return true;
      }
      if (!await VoiceNoteStorage.exists(path)) return false;
      currentPath.value = path;
      await _player.play(DeviceFileSource(path));
      return true;
    } catch (_) {
      playing.value = false;
      currentPath.value = null;
      return false;
    }
  }

  /// Stops playback (e.g. when leaving the Log page). Never throws.
  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {
      // Already stopped.
    }
    playing.value = false;
    currentPath.value = null;
  }

  void dispose() {
    _stateSub.cancel();
    _completeSub.cancel();
    currentPath.dispose();
    playing.dispose();
    unawaited(_player.dispose());
  }
}

/// Small helper: whole-second durations as `m:ss`.
String formatVoiceSeconds(int seconds) {
  final int s = math.max(0, seconds);
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
