import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../data/pakistani_cities.dart';
import '../services/user_profile_service.dart';
import '../services/weather_service.dart';
import '../widgets/glass_card.dart';

/// First-launch onboarding (v2).
///
/// Welcome → name → 3 short personality questions → city (type it
/// or auto-detect) → Music or Tilawat → done. Answers are saved to
/// the Hive profile; after this screen the app never shows it again
/// unless the user re-runs onboarding from Settings.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.profileService,
    required this.weatherService,
    required this.onDone,
  });

  final UserProfileService profileService;
  final WeatherService weatherService;
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  static const int _lastStep = 6;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();

  String? _q1;
  String? _q2;
  String? _q3;
  CityResult? _city;
  bool _detectingLocation = false;
  String? _locationError;
  AudioChoice _audioChoice = AudioChoice.music;

  List<CityResult> _cityResults = <CityResult>[];
  bool _searchingCity = false;

  static const List<String> _q1Options = [
    'Mostly upbeat',
    'Mixed — it changes',
    'Often low',
    'It changes a lot',
  ];

  static const List<String> _q2Options = [
    'Music',
    'Quiet time',
    'A walk outside',
    'Talking to someone',
  ];

  static const List<String> _q3Options = [
    'Mornings',
    'Evenings',
    'When I feel stressed',
    'All day long',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  void _next() {
    if (_step < _lastStep) {
      setState(() => _step++);
    }
  }

  void _back() {
    if (_step > 0) {
      setState(() => _step--);
    }
  }

  bool get _canContinue {
    switch (_step) {
      case 1:
        return _nameController.text.trim().isNotEmpty;
      case 2:
        return _q1 != null;
      case 3:
        return _q2 != null;
      case 4:
        return _q3 != null;
      case 5:
        return _city != null;
      default:
        return true;
    }
  }

  Future<void> _searchCity(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() => _cityResults = <CityResult>[]);
      return;
    }
    setState(() => _searchingCity = true);
    try {
      final List<CityResult> results =
          await widget.weatherService.searchCities(trimmed);
      if (!mounted) return;
      setState(() {
        _cityResults = results;
        _searchingCity = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _searchingCity = false);
    }
  }

  Future<void> _detectLocation() async {
    setState(() {
      _detectingLocation = true;
      _locationError = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Location is turned off.');
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission was not granted.');
      }
      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );
      final KnownCity? near = nearestKnownCity(
        position.latitude,
        position.longitude,
      );
      final String name = near?.name ?? 'Your location';
      if (!mounted) return;
      setState(() {
        _city = CityResult(
          name: name,
          admin1: near?.admin1 ?? '',
          country: 'Pakistan',
          latitude: position.latitude,
          longitude: position.longitude,
        );
        _cityController.text = name;
        _detectingLocation = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _detectingLocation = false;
        _locationError =
            'Could not detect your city ($e). Type it below, or continue with Kharian.';
      });
    }
  }

  Future<void> _finish() async {
    final profile = widget.profileService;
    await profile.setName(_nameController.text.trim());
    await profile.setAnswers(
      q1: _q1 ?? '',
      q2: _q2 ?? '',
      q3: _q3 ?? '',
    );
    final CityResult city = _city ??
        const CityResult(
          name: WeatherService.kharianName,
          admin1: 'Punjab',
          country: 'Pakistan',
          latitude: WeatherService.kharianLatitude,
          longitude: WeatherService.kharianLongitude,
        );
    await profile.setCity(
      name: city.name,
      latitude: city.latitude,
      longitude: city.longitude,
    );
    await profile.setAudioChoice(_audioChoice);
    await profile.setOnboardingDone(true);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFB07A),
              Color(0xFFF78FB8),
              Color(0xFF7B61FF),
            ],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Step dots.
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (int i = 0; i <= _lastStep; i++)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _step ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _step
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: SingleChildScrollView(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      child: _stepContent(),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (_step > 0)
                      TextButton(
                        onPressed: _back,
                        child: const Text(
                          'Back',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    const Spacer(),
                    ElevatedButton(
                      onPressed: _canContinue
                          ? () {
                              if (_step == _lastStep) {
                                _finish();
                              } else {
                                _next();
                              }
                            }
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF7B61FF),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 28, vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: Text(
                        _step == _lastStep ? 'Start' : 'Next',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepContent() {
    switch (_step) {
      case 0:
        return _WelcomeStep(key: const ValueKey<int>(0));
      case 1:
        return _NameStep(
          key: const ValueKey<int>(1),
          controller: _nameController,
          onChanged: (_) => setState(() {}),
        );
      case 2:
        return _QuestionStep(
          key: const ValueKey<int>(2),
          question: 'How do you usually feel during the day?',
          options: _q1Options,
          selected: _q1,
          onSelected: (v) => setState(() => _q1 = v),
        );
      case 3:
        return _QuestionStep(
          key: const ValueKey<int>(3),
          question: 'What helps you relax?',
          options: _q2Options,
          selected: _q2,
          onSelected: (v) => setState(() => _q2 = v),
        );
      case 4:
        return _QuestionStep(
          key: const ValueKey<int>(4),
          question: 'When do you need this app most?',
          options: _q3Options,
          selected: _q3,
          onSelected: (v) => setState(() => _q3 = v),
        );
      case 5:
        return _CityStep(
          key: const ValueKey<int>(5),
          controller: _cityController,
          results: _cityResults,
          searching: _searchingCity,
          detecting: _detectingLocation,
          locationError: _locationError,
          selectedCity: _city,
          onQueryChanged: _searchCity,
          onDetect: _detectLocation,
          onSelected: (CityResult city) {
            setState(() {
              _city = city;
              _cityController.text = city.display;
              _cityResults = <CityResult>[];
            });
          },
        );
      case 6:
        return _AudioStep(
          key: const ValueKey<int>(6),
          selected: _audioChoice,
          onSelected: (v) => setState(() => _audioChoice = v),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _WelcomeStep extends StatelessWidget {
  const _WelcomeStep({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 32),
        Container(
          width: 150,
          height: 150,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.35, -0.4),
              radius: 0.95,
              colors: [
                Colors.white.withValues(alpha: 0.9),
                const Color(0xFFFFC46B).withValues(alpha: 0.7),
                const Color(0xFFFF8A3D).withValues(alpha: 0.5),
              ],
              stops: const [0.0, 0.45, 1.0],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.7),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.35),
                blurRadius: 30,
                spreadRadius: 4,
              ),
            ],
          ),
          child: const Icon(Icons.wb_sunny, color: Colors.white, size: 64),
        ),
        const SizedBox(height: 28),
        const Text(
          'Welcome to\nMood Weather',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 32,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Your mood becomes the weather on screen. '
          'A few quick questions and the app is yours.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(0xE6FFFFFF),
            fontSize: 16,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

class _NameStep extends StatelessWidget {
  const _NameStep({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        const Text(
          'What should we call you?',
          style: TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'The app greets you by name every time you open it.',
          style: TextStyle(
            color: Color(0xE6FFFFFF),
            fontSize: 15,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: controller,
          onChanged: onChanged,
          autofocus: true,
          style: const TextStyle(color: Colors.white, fontSize: 18),
          decoration: InputDecoration(
            hintText: 'Your name',
            hintStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
            ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.4),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.4),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Colors.white, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _QuestionStep extends StatelessWidget {
  const _QuestionStep({
    super.key,
    required this.question,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final String question;
  final List<String> options;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text(
          question,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 20),
        for (final option in options) ...[
          _OptionCard(
            label: option,
            selected: selected == option,
            onTap: () => onSelected(option),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: selected ? 0.95 : 0.4),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? const Color(0xFF7B61FF) : Colors.white,
            fontSize: 16,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _CityStep extends StatelessWidget {
  const _CityStep({
    super.key,
    required this.controller,
    required this.results,
    required this.searching,
    required this.detecting,
    required this.locationError,
    required this.selectedCity,
    required this.onQueryChanged,
    required this.onDetect,
    required this.onSelected,
  });

  final TextEditingController controller;
  final List<CityResult> results;
  final bool searching;
  final bool detecting;
  final String? locationError;
  final CityResult? selectedCity;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onDetect;
  final ValueChanged<CityResult> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        const Text(
          'Which city is home?',
          style: TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Type your city, or let the app detect it for live weather.',
          style: TextStyle(
            color: Color(0xE6FFFFFF),
            fontSize: 15,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: controller,
          onChanged: onQueryChanged,
          style: const TextStyle(color: Colors.white, fontSize: 18),
          decoration: InputDecoration(
            hintText: 'Type your city',
            hintStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
            ),
            prefixIcon: const Icon(Icons.search, color: Colors.white),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.4),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.4),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: Colors.white, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: detecting ? null : onDetect,
            icon: detecting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.my_location, color: Colors.white),
            label: Text(
              detecting ? 'Detecting…' : 'Detect my city',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(
                color: Colors.white.withValues(alpha: 0.5),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        if (locationError != null) ...[
          const SizedBox(height: 10),
          Text(
            locationError!,
            style: const TextStyle(
              color: Color(0xFFFFE0E0),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
        if (searching) ...[
          const SizedBox(height: 16),
          const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        ],
        if (results.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final city in results)
                  // Material (transparent) so the ListTile's ink
                  // paints on it instead of being hidden by the
                  // card's background colour.
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      title: Text(
                        city.display,
                        style: const TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        city.country,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      onTap: () => onSelected(city),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (selectedCity != null) ...[
          const SizedBox(height: 12),
          GlassCard(
            child: Row(
              children: [
                const Icon(Icons.check_circle,
                    color: Colors.white, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'City: ${selectedCity!.display}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AudioStep extends StatelessWidget {
  const _AudioStep({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final AudioChoice selected;
  final ValueChanged<AudioChoice> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        const Text(
          'Music or Tilawat?',
          style: TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Pick what plays in the background with each mood. '
          'You can change this anytime in Settings.',
          style: TextStyle(
            color: Color(0xE6FFFFFF),
            fontSize: 15,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 24),
        _AudioCard(
          label: 'Music',
          description: 'A different ambient track for every mood.',
          icon: Icons.music_note_outlined,
          selected: selected == AudioChoice.music,
          onTap: () => onSelected(AudioChoice.music),
        ),
        const SizedBox(height: 12),
        _AudioCard(
          label: 'Tilawat',
          description: 'Quran recitation playing softly in the background.',
          icon: Icons.menu_book_outlined,
          selected: selected == AudioChoice.tilawat,
          onTap: () => onSelected(AudioChoice.tilawat),
        ),
      ],
    );
  }
}

class _AudioCard extends StatelessWidget {
  const _AudioCard({
    required this.label,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Colors.white.withValues(alpha: selected ? 0.95 : 0.4),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: selected ? const Color(0xFF7B61FF) : Colors.white,
              size: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? const Color(0xFF7B61FF)
                          : Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(
                      color: selected
                          ? const Color(0xFF5A5A5A)
                          : const Color(0xE6FFFFFF),
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle, color: Color(0xFF7B61FF)),
          ],
        ),
      ),
    );
  }
}
