import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/friends_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';

/// Round profile picture (v1.21.0): the uploaded photo when there
/// is one, otherwise an initial-letter avatar in the person's
/// current mood colour (or the screen accent when no mood is
/// shared). Used on the Friends tab header, the Profile page,
/// friends/search/request rows and notifications.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.profile,
    this.size = 46,
    this.fallbackMood,
    this.showOnlineDot = false,
  });

  final FriendProfile profile;
  final double size;

  /// Mood colour for the initial avatar when the profile itself
  /// has no shared mood (e.g. my own header uses the Home mood).
  final Mood? fallbackMood;

  final bool showOnlineDot;

  String get _initial {
    final String label = profile.displayLabel.trim();
    if (label.isEmpty) return '?';
    return label[0].toUpperCase();
  }

  Widget _initialAvatar() {
    final Mood? mood = profile.currentMood ?? fallbackMood;
    final MoodTheme? moodTheme = mood == null ? null : MoodTheme.byMood[mood];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.35),
          colors: moodTheme == null
              ? const <Color>[Color(0xFF8E7CC3), Color(0xFF5B4B8A)]
              : <Color>[moodTheme.orbGlow, moodTheme.orbBase],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: (moodTheme?.orbGlow ?? const Color(0xFF8E7CC3)).withValues(
              alpha: 0.45,
            ),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        _initial,
        style: AppFonts.jakarta(
          color: Colors.white,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? url = profile.avatarUrl;
    Widget avatar;
    if (url == null || url.isEmpty) {
      avatar = _initialAvatar();
    } else {
      avatar = ClipOval(
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _initialAvatar(),
          loadingBuilder: (context, child, progress) =>
              progress == null ? child : _initialAvatar(),
        ),
      );
    }
    if (!showOnlineDot || !profile.isOnline) return avatar;
    final double dot = size * 0.28;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: dot,
            height: dot,
            decoration: BoxDecoration(
              color: const Color(0xFF2ECC71),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}
