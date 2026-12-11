import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import 'user_profile_service.dart';

/// One audio track: a bundled asset plus the stable public URL the
/// same file was downloaded from. When the asset is missing (a fresh
/// clone — binary MP3s cannot be pushed to GitHub via the API), the
/// service streams the remote URL instead, so the app never crashes
/// and music still plays.
class AudioTrack {
  const AudioTrack({required this.assetPath, required this.remoteUrl});

  /// e.g. 'assets/audio/khush.mp3'.
  final String assetPath;

  /// Stable public direct-download URL for the same file.
  final String remoteUrl;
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
  AudioService({AudioPlayer? player}) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  /// Local asset + remote fallback per mood (CC0 ambient, Internet
  /// Archive) and for Tilawat (Alafasy, Ayat al-Kursi, everyayah.com).
  static const Map<Mood, AudioTrack> musicTracks = {
    Mood.khush: AudioTrack(
      assetPath: 'assets/audio/khush.mp3',
      remoteUrl:
          'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_bright_v1.mp3',
    ),
    Mood.udaas: AudioTrack(
      assetPath: 'assets/audio/udaas.mp3',
      remoteUrl:
          'https://archive.org/download/rain-sounds-gentle-rain-thunderstorms/gentle-rainfall-16960.mp3',
    ),
    Mood.ghussa: AudioTrack(
      assetPath: 'assets/audio/ghussa.mp3',
      remoteUrl:
          'https://archive.org/download/CubeDronebeginning/cube%20drone%20%28beginning%29.mp3',
    ),
    Mood.thakaHua: AudioTrack(
      assetPath: 'assets/audio/thaka.mp3',
      remoteUrl:
          'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_calm_v3.mp3',
    ),
    Mood.pareshan: AudioTrack(
      assetPath: 'assets/audio/pareshan.mp3',
      remoteUrl:
          'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_warm_v1.mp3',
    ),
    Mood.purSukoon: AudioTrack(
      assetPath: 'assets/audio/sukoon.mp3',
      remoteUrl:
          'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_calm_v1.mp3',
    ),
  };

  static const AudioTrack tilawatTrack = AudioTrack(
    assetPath: 'assets/audio/tilawat.mp3',
    remoteUrl: 'https://everyayah.com/data/Alafasy_128kbps/002255.mp3',
  );

  AudioChoice _choice = AudioChoice.music;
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

  /// Whether audio is currently playing. Listened to by the AppBar
  /// play/pause button.
  final ValueNotifier<bool> playing = ValueNotifier<bool>(false);

  /// The track currently loaded (null until the first play).
  AudioTrack? get currentTrack => _current;

  AudioChoice get choice => _choice;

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
    await _load(wanted, autoplay: playing.value);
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
    await _load(trackFor(_mood!), autoplay: playing.value);
  }

  /// Plays one explicit track from the Audio Studio sheet
  /// (v1.2.0): a Tilawat recitation or a calm instrumental. The
  /// track becomes the specific track, so mood changes no longer
  /// switch it. When the same track is already loaded but paused,
  /// playback resumes in place — the position is kept, which
  /// matters for a 17-minute Yaseen.
  Future<void> playTrack(AudioTrack track) async {
    _started = true;
    _specificTrack = track;
    if (_current == track) {
      if (playing.value) return;
      await _resumeCurrent();
      return;
    }
    await _load(track, autoplay: true);
  }

  /// Starts playback (loads the current mood's track first, or
  /// resumes the explicitly picked track when one is set). Safe to
  /// call repeatedly — a second call while playing is a no-op.
  /// v1.2.0: when the wanted track is already loaded but paused,
  /// playback resumes in place instead of reloading from the top.
  Future<void> play() async {
    _started = true;
    final AudioTrack track = _specificTrack ??
        (_mood != null ? trackFor(_mood!) : musicTracks[Mood.khush]!);
    if (_current == track) {
      if (playing.value) return;
      await _resumeCurrent();
      return;
    }
    await _load(track, autoplay: true);
  }

  /// Pauses playback (keeps the track loaded).
  Future<void> pause() async {
    try {
      await _player.pause();
    } catch (_) {
      // Audio is best-effort; a pause failure just means silence.
    }
    playing.value = false;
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
  Future<void> _resumeCurrent() async {
    try {
      await _player.play();
      playing.value = true;
    } catch (_) {
      playing.value = false;
    }
  }

  /// Loads [track], asset first, remote URL on failure, then plays
  /// when [autoplay] is true. Any failure leaves [playing] false.
  Future<void> _load(AudioTrack track, {required bool autoplay}) async {
    _current = track;
    try {
      await _player.setLoopMode(LoopMode.all);
      await _player.setVolume(0.5);
    } catch (_) {
      // Loop/volume are best-effort.
    }
    bool loaded = false;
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
    if (!loaded) {
      playing.value = false;
      return;
    }
    if (autoplay) {
      try {
        await _player.play();
        playing.value = true;
      } catch (_) {
        playing.value = false;
      }
    }
  }

  Future<void> dispose() async {
    playing.dispose();
    try {
      await _player.dispose();
    } catch (_) {
      // Best-effort.
    }
  }
}
