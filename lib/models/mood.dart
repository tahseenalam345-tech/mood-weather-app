import 'package:material_ui/material_ui.dart';

/// The six moods of the app. Each mood turns the whole screen into
/// its own weather.
enum Mood {
  khush,
  udaas,
  ghussa,
  thakaHua,
  pareshan,
  purSukoon;

  /// Stable id used for storage (Hive, Phase 5) and analytics.
  String get id => name;

  /// Roman Urdu label shown under the orb.
  String get labelRoman {
    switch (this) {
      case Mood.khush:
        return 'Khush';
      case Mood.udaas:
        return 'Udaas';
      case Mood.ghussa:
        return 'Ghussa';
      case Mood.thakaHua:
        return 'Thaka Hua';
      case Mood.pareshan:
        return 'Pareshan';
      case Mood.purSukoon:
        return 'Pur-Sukoon';
    }
  }

  /// English label for the feeling.
  String get labelEnglish {
    switch (this) {
      case Mood.khush:
        return 'Happy';
      case Mood.udaas:
        return 'Sad';
      case Mood.ghussa:
        return 'Angry';
      case Mood.thakaHua:
        return 'Tired';
      case Mood.pareshan:
        return 'Worried';
      case Mood.purSukoon:
        return 'Calm';
    }
  }

  /// The weather the mood turns the screen into.
  String get weather {
    switch (this) {
      case Mood.khush:
        return 'Sunny';
      case Mood.udaas:
        return 'Rainy';
      case Mood.ghussa:
        return 'Stormy';
      case Mood.thakaHua:
        return 'Night';
      case Mood.pareshan:
        return 'Foggy';
      case Mood.purSukoon:
        return 'Calm breeze';
    }
  }

  /// Short feeling line for the home "Feeling:" card (v2 mockup).
  String get feeling {
    switch (this) {
      case Mood.khush:
        return 'Bright & Joyful';
      case Mood.udaas:
        return 'Soft & Rainy';
      case Mood.ghussa:
        return 'Intense & Fiery';
      case Mood.thakaHua:
        return 'Quiet & Restful';
      case Mood.pareshan:
        return 'Foggy & Uncertain';
      case Mood.purSukoon:
        return 'Calm & Peaceful';
    }
  }

  /// Asset path for this mood's 3D liquid hero variation (v3.1).
  /// Each mood has its own tinted splash; the hero falls back to
  /// the original `hero_liquid_orb.webp` when a variation is missing
  /// (a fresh pull before the delivered files are placed).
  String get heroAsset {
    switch (this) {
      case Mood.khush:
        return 'assets/images/hero_khush.webp';
      case Mood.udaas:
        return 'assets/images/hero_udaas.webp';
      case Mood.ghussa:
        return 'assets/images/hero_ghussa.webp';
      case Mood.thakaHua:
        return 'assets/images/hero_thaka.webp';
      case Mood.pareshan:
        return 'assets/images/hero_pareshan.webp';
      case Mood.purSukoon:
        return 'assets/images/hero_sukoon.webp';
    }
  }

  /// Asset path for this mood's full-screen background artwork
  /// (the generated 9:16 painting behind the scene). Also the
  /// image Wallpaper Sync (v1.10.0) sets as the phone wallpaper.
  /// The WebP files are delivered by ZIP, not pushed to GitHub,
  /// so on a fresh pull this file may be missing — callers must
  /// fail gracefully (the scene's errorBuilder already does).
  String get backgroundAsset {
    switch (this) {
      case Mood.khush:
        return 'assets/images/bg_khush.webp';
      case Mood.udaas:
        return 'assets/images/bg_udaas.webp';
      case Mood.ghussa:
        return 'assets/images/bg_ghussa.webp';
      case Mood.thakaHua:
        return 'assets/images/bg_thaka.webp';
      case Mood.pareshan:
        return 'assets/images/bg_pareshan.webp';
      case Mood.purSukoon:
        return 'assets/images/bg_sukoon.webp';
    }
  }

  /// Icon drawn inside the liquid orb.
  IconData get icon {
    switch (this) {
      case Mood.khush:
        return Icons.wb_sunny;
      case Mood.udaas:
        return Icons.cloud;
      case Mood.ghussa:
        return Icons.thunderstorm;
      case Mood.thakaHua:
        return Icons.nightlight_round;
      case Mood.pareshan:
        return Icons.blur_on;
      case Mood.purSukoon:
        return Icons.eco;
    }
  }
}
