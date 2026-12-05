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
        return 'Stormy & Intense';
      case Mood.thakaHua:
        return 'Quiet & Restful';
      case Mood.pareshan:
        return 'Foggy & Uncertain';
      case Mood.purSukoon:
        return 'Calm & Peaceful';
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
