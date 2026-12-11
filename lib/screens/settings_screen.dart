import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../services/user_profile_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/city_search_sheet.dart';
import '../widgets/glass_card.dart';
import 'auth_screen.dart';

/// Settings page (v2).
///
/// Edit the name, change the city, choose Music or Tilawat for the
/// background audio, see the onboarding answers, and re-run onboarding.
///
/// v4: pass [theme] (the active mood's [MoodTheme]) and the text +
/// glass adapt to the background — white on the dark scenes, dark
/// charcoal ink on the light ones. Without a theme the text stays
/// the v3 dark ink.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.profileService,
    required this.audioChoice,
    required this.onAudioChoice,
    required this.onCitySelected,
    required this.onUseMyLocation,
    required this.onUseDefault,
    required this.onResetOnboarding,
    required this.weatherService,
    this.theme,
    this.authService,
    this.onOpenAuth,
  });

  final UserProfileService? profileService;
  final AudioChoice audioChoice;
  final ValueChanged<AudioChoice> onAudioChoice;
  final ValueChanged<CityResult> onCitySelected;
  final VoidCallback onUseMyLocation;
  final VoidCallback onUseDefault;
  final VoidCallback? onResetOnboarding;
  final WeatherService weatherService;

  /// Active mood's theme (v4) — drives the adaptive text + glass.
  final MoodTheme? theme;

  /// Auth service (v4.6). Null in older tests: the account card
  /// reports sign-in as unavailable.
  final AuthService? authService;

  /// Opens the auth screen overlay (v4.6) in the given mode.
  final ValueChanged<AuthMode>? onOpenAuth;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _nameController;

  /// Weather API key field (v4.14). Pre-filled from Hive when a
  /// key was saved before; empty when none is set (Open-Meteo
  /// fallback then serves the Weather tab). Obscured by default —
  /// the key is a secret, and it lives only in local Hive storage,
  /// never in the repo.
  late final TextEditingController _apiKeyController;
  bool _showApiKey = false;

  @override
  void initState() {
    super.initState();
    _nameController =
        TextEditingController(text: widget.profileService?.name ?? '');
    _apiKeyController = TextEditingController(
        text: widget.profileService?.weatherApiKey ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final String name = _nameController.text.trim();
    await widget.profileService?.setName(name);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(name.isEmpty
            ? 'Name cleared.'
            : 'Saved — hello, $name.'),
      ),
    );
    setState(() {});
  }

  /// Saves (or clears) the optional WeatherAPI.com key (v4.14).
  /// Stored in Hive only — never in the repo. An empty field
  /// clears the key and the Weather tab goes back to the free
  /// Open-Meteo fallback.
  Future<void> _saveApiKey() async {
    final String key = _apiKeyController.text.trim();
    // Empty string clears the key (the getter returns '' when
    // none is saved, and the service treats '' as "no key").
    await widget.profileService?.setWeatherApiKey(key);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(key.isEmpty
            ? 'Weather API key cleared — using Open-Meteo.'
            : 'Weather API key saved on this device.'),
      ),
    );
    setState(() {});
  }

  Future<void> _signOut() async {
    await widget.authService?.signOut();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Signed out.')),
    );
    setState(() {});
  }

  void _openCitySearch() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CitySearchSheet(
        service: widget.weatherService,
        onCitySelected: (CityResult city) async {
          await widget.profileService?.setCity(
            name: city.name,
            latitude: city.latitude,
            longitude: city.longitude,
          );
          widget.onCitySelected(city);
          if (mounted) setState(() {});
        },
        onUseMyLocation: widget.onUseMyLocation,
        onUseDefault: widget.onUseDefault,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final UserProfileService? profile = widget.profileService;
    final String cityName = profile?.cityName ?? '';
    final String audioLabel = widget.audioChoice.label;
    final MoodTheme? theme = widget.theme;
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
    final Color inkFaint = theme?.textFaint ?? MoodTheme.inkFaint;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Settings',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            // Profile.
            GlassCard(
              theme: theme,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionTitle('YOUR NAME', theme: theme),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameController,
                    style: AppFonts.jakarta(color: ink),
                    decoration: InputDecoration(
                      hintText: 'Your name',
                      hintStyle: AppFonts.jakarta(
                        color: inkFaint,
                      ),
                      filled: true,
                      fillColor: theme != null && theme.isDarkScene
                          ? Colors.white.withValues(alpha: 0.15)
                          : Colors.white.withValues(alpha: 0.25),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: ink.withValues(alpha: 0.25),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: ink.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _GlassButton(
                      label: 'Save name',
                      onTap: _saveName,
                      theme: theme,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionTitle('YOUR CITY', theme: theme),
                  const SizedBox(height: 6),
                  Text(
                    cityName.isEmpty
                        ? 'No city saved — the app uses your device '
                            'location, or Kharian as the default.'
                        : 'Current city: $cityName',
                    style: AppFonts.jakarta(
                      color: inkSoft,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _GlassButton(
                      label: 'Change city',
                      onTap: _openCitySearch,
                      theme: theme,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Weather API key (v4.14) — optional. The Weather tab
            // works 100% live without a key (free Open-Meteo
            // fallback). Paste a WeatherAPI.com key here to use
            // that provider instead; it is stored in Hive on this
            // device only, never in the repo.
            GlassCard(
              theme: theme,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionTitle('WEATHER API', theme: theme),
                  const SizedBox(height: 6),
                  Text(
                    'Optional — the Weather tab already works '
                    'live with free Open-Meteo. Paste a '
                    'WeatherAPI.com key to switch providers; '
                    'leave it empty to keep Open-Meteo.',
                    style: AppFonts.jakarta(
                      color: inkSoft,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _apiKeyController,
                    obscureText: !_showApiKey,
                    enableSuggestions: false,
                    autocorrect: false,
                    style: AppFonts.jakarta(color: ink),
                    decoration: InputDecoration(
                      hintText: 'WeatherAPI.com key (optional)',
                      hintStyle: AppFonts.jakarta(
                        color: inkFaint,
                      ),
                      filled: true,
                      fillColor: theme != null && theme.isDarkScene
                          ? Colors.white.withValues(alpha: 0.15)
                          : Colors.white.withValues(alpha: 0.25),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: ink.withValues(alpha: 0.25),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: ink.withValues(alpha: 0.25),
                        ),
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _showApiKey
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: inkFaint,
                        ),
                        onPressed: () => setState(
                            () => _showApiKey = !_showApiKey),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _GlassButton(
                      label: 'Save API key',
                      onTap: _saveApiKey,
                      theme: theme,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Account (v4.6 — Supabase Auth).
            GlassCard(
              theme: theme,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionTitle('ACCOUNT', theme: theme),
                  const SizedBox(height: 6),
                  Builder(
                    builder: (context) {
                      final AuthService? auth = widget.authService;
                      final AppUser? user = auth?.currentUser;
                      if (auth == null || !auth.isAvailable) {
                        return Text(
                          'Sign-in is unavailable right now. Check '
                          'your connection and restart the app — '
                          'your moods stay saved on this device.',
                          style: AppFonts.jakarta(
                            color: inkSoft,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        );
                      }
                      if (user != null) {
                        return Text(
                          'Signed in as ${user.displayLabel}\n${user.email}',
                          style: AppFonts.jakarta(
                            color: ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.5,
                          ),
                        );
                      }
                      return Text(
                        'You are browsing as a guest — your moods '
                        'are saved on this device only. Sign in to '
                        'save them in the cloud and see them on any '
                        'device.',
                        style: AppFonts.jakarta(
                          color: inkSoft,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Builder(
                      builder: (context) {
                        final AuthService? auth = widget.authService;
                        final bool signedIn = auth?.isSignedIn ?? false;
                        if (signedIn) {
                          return _GlassButton(
                            label: 'Sign out',
                            onTap: _signOut,
                            theme: theme,
                          );
                        }
                        return _GlassButton(
                          label: 'Sign in / Create account',
                          onTap: () => widget.onOpenAuth
                              ?.call(AuthMode.signIn),
                          theme: theme,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Audio.
            GlassCard(
              theme: theme,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionTitle('BACKGROUND AUDIO', theme: theme),
                  const SizedBox(height: 6),
                  Text(
                    'Now playing: $audioLabel. Music follows your mood; '
                    'Tilawat plays recitation instead.',
                    style: AppFonts.jakarta(
                      color: inkSoft,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _ChoiceChip(
                          label: 'Music',
                          icon: Icons.music_note_outlined,
                          selected:
                              widget.audioChoice == AudioChoice.music,
                          onTap: () =>
                              widget.onAudioChoice(AudioChoice.music),
                          theme: theme,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ChoiceChip(
                          label: 'Tilawat',
                          icon: Icons.menu_book_outlined,
                          selected:
                              widget.audioChoice == AudioChoice.tilawat,
                          onTap: () =>
                              widget.onAudioChoice(AudioChoice.tilawat),
                          theme: theme,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Onboarding answers.
            if (profile != null &&
                (profile.q1.isNotEmpty ||
                    profile.q2.isNotEmpty ||
                    profile.q3.isNotEmpty))
              GlassCard(
                theme: theme,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionTitle('ABOUT YOU (FROM ONBOARDING)',
                        theme: theme),
                    const SizedBox(height: 10),
                    if (profile.q1.isNotEmpty)
                      _AnswerRow(
                        question: 'How you usually feel',
                        answer: profile.q1,
                        theme: theme,
                      ),
                    if (profile.q2.isNotEmpty)
                      _AnswerRow(
                        question: 'What helps you relax',
                        answer: profile.q2,
                        theme: theme,
                      ),
                    if (profile.q3.isNotEmpty)
                      _AnswerRow(
                        question: 'When you need the app most',
                        answer: profile.q3,
                        theme: theme,
                      ),
                  ],
                ),
              ),
            if (profile != null &&
                (profile.q1.isNotEmpty ||
                    profile.q2.isNotEmpty ||
                    profile.q3.isNotEmpty))
              const SizedBox(height: 16),
            // Reset onboarding.
            GlassCard(
              theme: theme,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionTitle('ONBOARDING', theme: theme),
                  const SizedBox(height: 6),
                  Text(
                    'Run the first-launch setup again (name, questions, '
                    'city, music or Tilawat).',
                    style: AppFonts.jakarta(
                      color: inkSoft,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _GlassButton(
                      label: 'Re-run onboarding',
                      onTap: () {
                        widget.onResetOnboarding?.call();
                      },
                      theme: theme,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Mood Weather v4.14.0 — live weather by Open-Meteo '
              '(WeatherAPI.com optional).',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: inkFaint,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.theme});

  final String text;

  /// Active mood's theme (v4) — drives the adaptive text.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppFonts.jakarta(
        color: theme?.textPrimary ?? MoodTheme.ink,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.label,
    required this.onTap,
    this.theme,
  });

  final String label;
  final VoidCallback onTap;

  /// Active mood's theme (v4) — drives the adaptive text + fill.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: theme?.isDarkScene == true
              ? Colors.white.withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
        child: Text(
          label,
          style: AppFonts.jakarta(
            color: ink,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.theme,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  /// Active mood's theme (v4) — drives the adaptive unselected
  /// text. The selected chip stays an opaque white chip with the
  /// purple label, which reads on every scene.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: selected ? 0.9 : 0.6),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: selected ? const Color(0xFF7B61FF) : inkSoft,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppFonts.jakarta(
                color: selected ? const Color(0xFF7B61FF) : inkSoft,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnswerRow extends StatelessWidget {
  const _AnswerRow({
    required this.question,
    required this.answer,
    this.theme,
  });

  final String question;
  final String answer;

  /// Active mood's theme (v4) — drives the adaptive text.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final Color inkFaint = theme?.textFaint ?? MoodTheme.inkFaint;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question,
            style: AppFonts.jakarta(
              color: inkFaint,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            answer,
            style: AppFonts.jakarta(
              color: ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
