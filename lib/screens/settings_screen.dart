import 'package:material_ui/material_ui.dart';

import '../services/user_profile_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/city_search_sheet.dart';
import '../widgets/glass_card.dart';

/// Settings page (v2).
///
/// Edit the name, change the city, choose Music or Tilawat for the
/// background audio, see the onboarding answers, and re-run onboarding.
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
  });

  final UserProfileService? profileService;
  final AudioChoice audioChoice;
  final ValueChanged<AudioChoice> onAudioChoice;
  final ValueChanged<CityResult> onCitySelected;
  final VoidCallback onUseMyLocation;
  final VoidCallback onUseDefault;
  final VoidCallback? onResetOnboarding;
  final WeatherService weatherService;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController =
        TextEditingController(text: widget.profileService?.name ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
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
                color: MoodTheme.ink,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            // Profile.
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionTitle('YOUR NAME'),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameController,
                    style: AppFonts.jakarta(color: MoodTheme.ink),
                    decoration: InputDecoration(
                      hintText: 'Your name',
                      hintStyle: AppFonts.jakarta(
                        color: MoodTheme.inkFaint,
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.25),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: MoodTheme.ink.withValues(alpha: 0.25),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: MoodTheme.ink.withValues(alpha: 0.25),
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
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _SectionTitle('YOUR CITY'),
                  const SizedBox(height: 6),
                  Text(
                    cityName.isEmpty
                        ? 'No city saved — the app uses your device '
                            'location, or Kharian as the default.'
                        : 'Current city: $cityName',
                    style: AppFonts.jakarta(
                      color: MoodTheme.inkSoft,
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
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Audio.
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionTitle('BACKGROUND AUDIO'),
                  const SizedBox(height: 6),
                  Text(
                    'Now playing: $audioLabel. Music follows your mood; '
                    'Tilawat plays recitation instead.',
                    style: AppFonts.jakarta(
                      color: MoodTheme.inkSoft,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTitle('ABOUT YOU (FROM ONBOARDING)'),
                    const SizedBox(height: 10),
                    if (profile.q1.isNotEmpty)
                      _AnswerRow(
                        question: 'How you usually feel',
                        answer: profile.q1,
                      ),
                    if (profile.q2.isNotEmpty)
                      _AnswerRow(
                        question: 'What helps you relax',
                        answer: profile.q2,
                      ),
                    if (profile.q3.isNotEmpty)
                      _AnswerRow(
                        question: 'When you need the app most',
                        answer: profile.q3,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionTitle('ONBOARDING'),
                  const SizedBox(height: 6),
                  Text(
                    'Run the first-launch setup again (name, questions, '
                    'city, music or Tilawat).',
                    style: AppFonts.jakarta(
                      color: MoodTheme.inkSoft,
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
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Mood Weather v3.0.0 — live weather by Open-Meteo.',
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: MoodTheme.inkFaint,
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
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppFonts.jakarta(
        color: MoodTheme.ink,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
        child: Text(
          label,
          style: AppFonts.jakarta(
            color: MoodTheme.ink,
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
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
              color: selected
                  ? const Color(0xFF7B61FF)
                  : MoodTheme.inkSoft,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppFonts.jakarta(
                color: selected
                    ? const Color(0xFF7B61FF)
                    : MoodTheme.inkSoft,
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
  const _AnswerRow({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question,
            style: AppFonts.jakarta(
              color: MoodTheme.inkFaint,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            answer,
            style: AppFonts.jakarta(
              color: MoodTheme.ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
