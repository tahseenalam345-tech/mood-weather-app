import '../models/mood.dart';
import 'audio_service.dart';

/// One playable library entry (v1.2.0): a bundled MP3 plus its
/// remote fallback, with the display metadata the Audio Studio
/// sheet and the header pill show. Durations are ffprobe-verified
/// from the delivered files — never guessed.
///
/// v1.7.0 (APK shrink): the Tilawat + Calm Music MP3s are no
/// longer bundled — those entries are `streamFirst: true` and
/// play straight from their remote URL (verified live
/// 2026-12-12: HTTP 200, audio/mpeg, range requests supported).
/// The Mood Sounds ambient loops stay bundled and asset-first.
///
/// Remote fallbacks:
/// - Mixkit SFX / Music preview URLs (assets.mixkit.co) for the
///   ambient loops and calm instrumentals.
/// - Tilawat: the islamic.network **audio-surah** CDN
///   (cdn.islamic.network/quran/audio-surah/128/ar.alafasy/{N}.mp3)
///   — the plain `audio/128/...` pattern returns only a ~15–33 s
///   clip, so it must never be used for full surahs.
/// - The two LOCAL mixes (Pareshan wind + chimes, "Possible
///   Dreams" piano + rain) have no single remote URL: the fallback
///   is the main component's URL (wind #2658, piano #599) — a
///   fallback to the main component beats silence.
class LibraryTrack {
  const LibraryTrack({
    required this.id,
    required this.title,
    required this.tag,
    required this.durationLabel,
    required this.track,
    this.mood,
    this.surah,
    this.isMoodTrack = false,
  });

  /// Stable id, e.g. 'tilawat_ar_rahman', 'ocean_dusk'.
  final String id;

  /// Display title, e.g. 'Surah Ar-Rahman', 'Rain & Thunder'.
  final String title;

  /// Mood / recommendation line under the title, e.g.
  /// 'Alafasy · Recommended for Pur-Sukoon', 'Udaas'.
  final String tag;

  /// Verified duration, e.g. '11:19'.
  final String durationLabel;

  /// Asset + remote fallback.
  final AudioTrack track;

  /// The mood this entry belongs to (null for the bonus ocean loop).
  final Mood? mood;

  /// Surah number for Tilawat entries, null otherwise.
  final int? surah;

  /// True for the six mood loops and the six per-mood music tracks:
  /// the entry that follows the mood.
  final bool isMoodTrack;
}

/// The three v1.2.0 track libraries (ambient + Tilawat + calm music).
class AudioLibrary {
  AudioLibrary._();

  /// Reciter for every Tilawat entry.
  static const String tilawatReciter = 'Mishary Rashid Alafasy';

  // ------------------------------------------------------------------
  // MOOD SOUNDS — the ambient bed. The six mood loops are the same
  // files [AmbientSoundService.ambientTracks] plays; Ocean Dusk is
  // the bonus manual pick with no mood. Pareshan is the v4.13.6
  // #2658 wind + #2014 chimes local mix (the old #1177 file was a
  // silent sub-300 Hz drone on phone speakers).
  // ------------------------------------------------------------------
  static const List<LibraryTrack> ambientLibrary = <LibraryTrack>[
    LibraryTrack(
      id: 'khush_morning',
      title: 'Morning Birds',
      tag: 'Khush',
      durationLabel: '3:30',
      track: AudioTrack(
        assetPath: 'assets/audio/khush_morning.mp3',
        remoteUrl:
            'https://assets.mixkit.co/active_storage/sfx/2472/2472-preview.mp3',
      ),
      mood: Mood.khush,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'udaas_rain',
      title: 'Rain & Thunder',
      tag: 'Udaas',
      durationLabel: '0:53',
      track: AudioTrack(
        assetPath: 'assets/audio/udaas_rain.mp3',
        remoteUrl:
            'https://assets.mixkit.co/active_storage/sfx/2402/2402-preview.mp3',
      ),
      mood: Mood.udaas,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'ghussa_storm',
      title: 'Storm',
      tag: 'Ghussa',
      durationLabel: '1:40',
      track: AudioTrack(
        assetPath: 'assets/audio/ghussa_storm.mp3',
        remoteUrl:
            'https://assets.mixkit.co/active_storage/sfx/2404/2404-preview.mp3',
      ),
      mood: Mood.ghussa,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'thaka_night',
      title: 'Night Crickets',
      tag: 'Thaka Hua',
      durationLabel: '0:42',
      track: AudioTrack(
        assetPath: 'assets/audio/thaka_night.mp3',
        remoteUrl:
            'https://assets.mixkit.co/active_storage/sfx/1789/1789-preview.mp3',
      ),
      mood: Mood.thakaHua,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'pareshan_wind',
      title: 'Wind & Chimes',
      tag: 'Pareshan',
      durationLabel: '0:54',
      track: AudioTrack(
        assetPath: 'assets/audio/pareshan_wind.mp3',
        remoteUrl:
            'https://assets.mixkit.co/active_storage/sfx/2658/2658-preview.mp3',
      ),
      mood: Mood.pareshan,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'sukoon_breeze',
      title: 'Gentle Breeze',
      tag: 'Pur-Sukoon',
      durationLabel: '0:48',
      track: AudioTrack(
        assetPath: 'assets/audio/sukoon_breeze.mp3',
        remoteUrl:
            'https://assets.mixkit.co/active_storage/sfx/61/61-preview.mp3',
      ),
      mood: Mood.purSukoon,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'ocean_dusk',
      title: 'Ocean Dusk',
      tag: 'Bonus · No mood',
      durationLabel: '1:00',
      track: AudioTrack(
        assetPath: 'assets/audio/ocean_dusk.mp3',
        remoteUrl:
            'https://assets.mixkit.co/active_storage/sfx/1206/1206-preview.mp3',
      ),
    ),
  ];

  /// The mood loop for [mood] (never the ocean bonus).
  static LibraryTrack ambientForMood(Mood mood) =>
      ambientLibrary.firstWhere((LibraryTrack t) => t.mood == mood);

  // ------------------------------------------------------------------
  // TILAWAT — full surahs, Mishary Rashid Alafasy, 64 kbps, via the
  // islamic.network audio-surah CDN. Yaseen is the FULL 17:40
  // recitation, not an excerpt. The bonus Ayat al-Kursi (Short)
  // is the pre-existing tilawat.mp3 (everyayah 002255).
  // ------------------------------------------------------------------
  static const List<LibraryTrack> tilawatLibrary = <LibraryTrack>[
    LibraryTrack(
      id: 'tilawat_ar_rahman',
      title: 'Surah Ar-Rahman',
      tag: 'Alafasy · Recommended for Pur-Sukoon',
      durationLabel: '11:19',
      track: AudioTrack(
        assetPath: 'assets/audio/tilawat_ar_rahman.mp3',
        remoteUrl:
            'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/55.mp3',
        streamFirst: true,
      ),
      surah: 55,
    ),
    LibraryTrack(
      id: 'tilawat_ad_duha',
      title: 'Surah Ad-Duha',
      tag: 'Alafasy · Recommended for Udaas & Pareshan',
      durationLabel: '1:05',
      track: AudioTrack(
        assetPath: 'assets/audio/tilawat_ad_duha.mp3',
        remoteUrl:
            'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/93.mp3',
        streamFirst: true,
      ),
      surah: 93,
    ),
    LibraryTrack(
      id: 'tilawat_al_inshirah',
      title: 'Surah Al-Inshirah',
      tag: 'Alafasy · Recommended for Udaas & Pareshan',
      durationLabel: '0:43',
      track: AudioTrack(
        assetPath: 'assets/audio/tilawat_al_inshirah.mp3',
        remoteUrl:
            'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/94.mp3',
        streamFirst: true,
      ),
      surah: 94,
    ),
    LibraryTrack(
      id: 'tilawat_al_mulk',
      title: 'Surah Al-Mulk',
      tag: 'Alafasy · Recommended for Thaka Hua',
      durationLabel: '7:35',
      track: AudioTrack(
        assetPath: 'assets/audio/tilawat_al_mulk.mp3',
        remoteUrl:
            'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/67.mp3',
        streamFirst: true,
      ),
      surah: 67,
    ),
    LibraryTrack(
      id: 'tilawat_yaseen',
      title: 'Surah Yaseen',
      tag: 'Alafasy · Long recitation — peaceful reflection',
      durationLabel: '17:40',
      track: AudioTrack(
        assetPath: 'assets/audio/tilawat_yaseen.mp3',
        remoteUrl:
            'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/36.mp3',
        streamFirst: true,
      ),
      surah: 36,
    ),
    LibraryTrack(
      id: 'tilawat_al_fajr',
      title: 'Surah Al-Fajr',
      tag: 'Alafasy · Morning / calm',
      durationLabel: '3:33',
      track: AudioTrack(
        assetPath: 'assets/audio/tilawat_al_fajr.mp3',
        remoteUrl:
            'https://cdn.islamic.network/quran/audio-surah/128/ar.alafasy/89.mp3',
        streamFirst: true,
      ),
      surah: 89,
    ),
    LibraryTrack(
      id: 'tilawat_kursi',
      title: 'Ayat al-Kursi (Short)',
      tag: 'Alafasy · Short · Ayat al-Kursi',
      durationLabel: '0:52',
      track: AudioTrack(
        assetPath: 'assets/audio/tilawat.mp3',
        remoteUrl: 'https://everyayah.com/data/Alafasy_128kbps/002255.mp3',
        streamFirst: true,
      ),
      surah: 2,
    ),
  ];

  /// Top Tilawat pick for the active mood (Audio Studio banner).
  static LibraryTrack recommendedTilawatFor(Mood mood) {
    switch (mood) {
      case Mood.khush:
        return tilawatLibrary[5]; // Al-Fajr — morning / calm.
      case Mood.udaas:
        return tilawatLibrary[1]; // Ad-Duha.
      case Mood.ghussa:
        return tilawatLibrary[2]; // Al-Inshirah.
      case Mood.thakaHua:
        return tilawatLibrary[3]; // Al-Mulk.
      case Mood.pareshan:
        return tilawatLibrary[1]; // Ad-Duha.
      case Mood.purSukoon:
        return tilawatLibrary[0]; // Ar-Rahman.
    }
  }

  // ------------------------------------------------------------------
  // CALM MUSIC — the six per-mood tracks (same files
  // [AudioService.musicTracks] plays) plus six new full-length
  // Mixkit calm instrumentals. "Possible Dreams + Rain" is a local
  // mix (piano #599 + rain #2402 at 0.22 gain); its remote
  // fallback is the piano alone — a fallback to the main
  // component beats silence.
  // ------------------------------------------------------------------
  static const List<LibraryTrack> calmMusicLibrary = <LibraryTrack>[
    LibraryTrack(
      id: 'music_khush',
      title: 'Bright & Joyful',
      tag: 'Khush',
      durationLabel: '2:12',
      track: AudioTrack(
        assetPath: 'assets/audio/khush.mp3',
        remoteUrl:
            'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_bright_v1.mp3',
        streamFirst: true,
      ),
      mood: Mood.khush,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'music_udaas',
      title: 'Soft & Rainy',
      tag: 'Udaas',
      durationLabel: '2:52',
      track: AudioTrack(
        assetPath: 'assets/audio/udaas.mp3',
        remoteUrl:
            'https://archive.org/download/rain-sounds-gentle-rain-thunderstorms/gentle-rainfall-16960.mp3',
        streamFirst: true,
      ),
      mood: Mood.udaas,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'music_ghussa',
      title: 'Intense & Fiery',
      tag: 'Ghussa',
      durationLabel: '2:07',
      track: AudioTrack(
        assetPath: 'assets/audio/ghussa.mp3',
        remoteUrl:
            'https://archive.org/download/CubeDronebeginning/cube%20drone%20%28beginning%29.mp3',
        streamFirst: true,
      ),
      mood: Mood.ghussa,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'music_thaka',
      title: 'Quiet & Restful',
      tag: 'Thaka Hua',
      durationLabel: '2:55',
      track: AudioTrack(
        assetPath: 'assets/audio/thaka.mp3',
        remoteUrl:
            'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_calm_v3.mp3',
        streamFirst: true,
      ),
      mood: Mood.thakaHua,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'music_pareshan',
      title: 'Foggy & Uncertain',
      tag: 'Pareshan',
      durationLabel: '2:40',
      track: AudioTrack(
        assetPath: 'assets/audio/pareshan.mp3',
        remoteUrl:
            'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_warm_v1.mp3',
        streamFirst: true,
      ),
      mood: Mood.pareshan,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'music_sukoon',
      title: 'Calm & Peaceful',
      tag: 'Pur-Sukoon',
      durationLabel: '3:03',
      track: AudioTrack(
        assetPath: 'assets/audio/sukoon.mp3',
        remoteUrl:
            'https://archive.org/download/winaaa-bgm-cc0/winaaa_bgm_calm_v1.mp3',
        streamFirst: true,
      ),
      mood: Mood.purSukoon,
      isMoodTrack: true,
    ),
    LibraryTrack(
      id: 'calm_piano',
      title: 'Piano Reflections',
      tag: 'Pur-Sukoon · Khush',
      durationLabel: '3:19',
      track: AudioTrack(
        assetPath: 'assets/audio/calm_piano.mp3',
        remoteUrl: 'https://assets.mixkit.co/music/22/22.mp3',
        streamFirst: true,
      ),
    ),
    LibraryTrack(
      id: 'calm_rain_melody',
      title: 'Possible Dreams (Rain Mix)',
      tag: 'Udaas · Pur-Sukoon',
      durationLabel: '2:39',
      track: AudioTrack(
        assetPath: 'assets/audio/calm_rain_melody.mp3',
        remoteUrl: 'https://assets.mixkit.co/music/599/599.mp3',
        streamFirst: true,
      ),
    ),
    LibraryTrack(
      id: 'calm_flute',
      title: 'Indian Meditations',
      tag: 'Thaka Hua · Pur-Sukoon',
      durationLabel: '2:48',
      track: AudioTrack(
        assetPath: 'assets/audio/calm_flute.mp3',
        remoteUrl: 'https://assets.mixkit.co/music/21/21.mp3',
        streamFirst: true,
      ),
    ),
    LibraryTrack(
      id: 'calm_lofi',
      title: 'Lo-Fi 02',
      tag: 'Thaka Hua · Pareshan',
      durationLabel: '1:38',
      track: AudioTrack(
        assetPath: 'assets/audio/calm_lofi.mp3',
        remoteUrl: 'https://assets.mixkit.co/music/764/764.mp3',
        streamFirst: true,
      ),
    ),
    LibraryTrack(
      id: 'calm_guitar',
      title: 'Tears of Joy',
      tag: 'Khush · Pur-Sukoon',
      durationLabel: '2:20',
      track: AudioTrack(
        assetPath: 'assets/audio/calm_guitar.mp3',
        remoteUrl: 'https://assets.mixkit.co/music/839/839.mp3',
        streamFirst: true,
      ),
    ),
    LibraryTrack(
      id: 'calm_pad',
      title: 'Deep Meditation',
      tag: 'Pur-Sukoon · Thaka Hua',
      durationLabel: '2:27',
      track: AudioTrack(
        assetPath: 'assets/audio/calm_pad.mp3',
        remoteUrl: 'https://assets.mixkit.co/music/109/109.mp3',
        streamFirst: true,
      ),
    ),
  ];

  /// Finds a Tilawat / Calm Music entry by its bundled asset path
  /// (used to name whatever the music player is currently loaded
  /// with). Returns null for an unknown asset.
  static LibraryTrack? findMusicByAsset(String? assetPath) {
    if (assetPath == null) return null;
    for (final LibraryTrack entry in tilawatLibrary) {
      if (entry.track.assetPath == assetPath) return entry;
    }
    for (final LibraryTrack entry in calmMusicLibrary) {
      if (entry.track.assetPath == assetPath) return entry;
    }
    return null;
  }

  /// Finds a Mood Sounds entry by its bundled asset path.
  static LibraryTrack? findAmbientByAsset(String? assetPath) {
    if (assetPath == null) return null;
    for (final LibraryTrack entry in ambientLibrary) {
      if (entry.track.assetPath == assetPath) return entry;
    }
    return null;
  }
}
