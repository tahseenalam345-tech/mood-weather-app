import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../data/pakistani_cities.dart';
import '../services/user_profile_service.dart';
import '../services/weather_service.dart';
import '../widgets/glass_card.dart';

/// First-launch onboarding (v3 redesign — 3D liquid-glass, deep
/// twilight-obsidian theme matching the upgraded Login screen).
///
/// Flow: 3 intro slides in a PageView, THEN the setup form as the
/// final step — never the other way round:
///
///   1. "Track Your Inner Weather" — the animated 3D glossy liquid orb.
///   2. "Live Atmospheric Worlds & Soundscapes" — weather scenes,
///      nature audio & Tilawat.
///   3. "Discover Your Mood & Weather Patterns" — smart insights &
///      journal.
///   4. Setup form — welcome/name + 3 personality questions + city
///      + Music or Tilawat, all on one scrollable page (as before).
///
/// DATA COLLECTION IS UNCHANGED: the setup form keeps every field
/// from the old single page (name — the ONLY required field — three
/// personality questions, city, Music/Tilawat choice) and [_finish]
/// saves exactly what it always saved (Hive profile + Supabase
/// profiles via [UserProfileService], name required, rest optional,
/// Kharian/Music defaults). Only the presentation changed.
///
/// The login-first gate stays untouched (see main.dart).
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

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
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

  // Intro flow state: pages 0–2 are the intro slides, page 3 is
  // the setup form.
  final PageController _pageController = PageController();
  int _page = 0;
  static const int _setupPage = 3;

  /// Slow float for the hero orb and a gentle drift on the
  /// background orbs — one controller, reversed loop (same pattern
  /// as the login screen).
  late final AnimationController _floatController;
  late final Animation<double> _float;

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
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat(reverse: true);
    _float = CurvedAnimation(parent: _floatController, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _pageController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  /// Start unlocks once the app has a name to greet the user by.
  /// Everything else is optional — see [_finish] for the defaults.
  bool get _canStart => _nameController.text.trim().isNotEmpty;

  bool get _isSetupPage => _page == _setupPage;

  void _goToPage(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  /// "Skip" jumps straight to the setup form — onboarding itself
  /// is never skipped, because the name is required to start.
  void _skipToSetup() => _goToPage(_setupPage);

  void _onPrimaryPressed() {
    if (_isSetupPage) {
      if (_canStart) _finish();
    } else {
      _goToPage(_page + 1);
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
      final List<CityResult> results = await widget.weatherService.searchCities(
        trimmed,
      );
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
        _locationError = 'Could not detect your city. Type it below, or continue with Kharian.';
      });
    }
  }

  Future<void> _finish() async {
    final profile = widget.profileService;
    await profile.setName(_nameController.text.trim());
    await profile.setAnswers(q1: _q1 ?? '', q2: _q2 ?? '', q3: _q3 ?? '');
    final CityResult city =
        _city ??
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

  /// One softly blurred floating 3D liquid orb in the background —
  /// same pattern as the login screen, violet/indigo tints.
  Widget _backgroundOrb({
    required double top,
    required double left,
    required double size,
    required List<Color> colors,
    required double drift,
  }) {
    return Positioned(
      top: top,
      left: left,
      child: AnimatedBuilder(
        animation: _float,
        builder: (BuildContext context, Widget? child) {
          return Transform.translate(
            offset: Offset(0, drift * _float.value),
            child: child,
          );
        },
        // v1.9.1 perf: boundary so the sigma-42 blur
        // rasterizes once; the float transform composites it.
        child: RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 42, sigmaY: 42),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: colors),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIndicators() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List<Widget>.generate(_setupPage + 1, (int index) {
        final bool active = index == _page;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          width: active ? 28 : 8,
          height: 8,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: active
                ? const LinearGradient(
                    colors: <Color>[Color(0xFFB79CFF), Color(0xFF7B61FF)],
                  )
                : null,
            color: active ? null : Colors.white.withValues(alpha: 0.25),
            boxShadow: active
                ? <BoxShadow>[
                    BoxShadow(
                      color: const Color(0xFF7B61FF).withValues(alpha: 0.55),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0D18),
      body: Stack(
        children: [
          // Deep twilight-obsidian → liquid violet-indigo mesh.
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color(0xFF0B0D18),
                  Color(0xFF1B1734),
                  Color(0xFF2D2352),
                ],
                stops: <double>[0.0, 0.5, 1.0],
              ),
            ),
          ),
          // Soft specular sheen from the top.
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.0, -0.75),
                radius: 1.1,
                colors: <Color>[
                  Colors.white.withValues(alpha: 0.10),
                  Colors.white.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          _backgroundOrb(
            top: -70,
            left: -70,
            size: 240,
            colors: <Color>[
              const Color(0xFF6C5CE7).withValues(alpha: 0.55),
              const Color(0xFF6C5CE7).withValues(alpha: 0.0),
            ],
            drift: 10,
          ),
          _backgroundOrb(
            top: 320,
            left: 260,
            size: 260,
            colors: <Color>[
              const Color(0xFF7B61FF).withValues(alpha: 0.45),
              const Color(0xFF7B61FF).withValues(alpha: 0.0),
            ],
            drift: -12,
          ),
          _backgroundOrb(
            top: 620,
            left: -90,
            size: 220,
            colors: <Color>[
              const Color(0xFFA29BFE).withValues(alpha: 0.35),
              const Color(0xFFA29BFE).withValues(alpha: 0.0),
            ],
            drift: 8,
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Subtle "Skip" top-right (intro slides only —
                  // it jumps to the setup form, never past it).
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _isSetupPage
                          ? const SizedBox.shrink()
                          : TextButton(
                              onPressed: _skipToSetup,
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white.withValues(
                                  alpha: 0.88,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                              ),
                              child: const Text(
                                'Skip',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      onPageChanged: (int index) =>
                          setState(() => _page = index),
                      children: <Widget>[
                        _IntroSlide(
                          eyebrow: 'Welcome to Mood Weather',
                          title: 'Track Your Inner Weather',
                          body:
                              'Pick how you feel — Khush, Udaas, Ghussa, '
                              'Thaka Hua, Pareshan or Pur-Sukoon — and the '
                              'whole screen becomes that mood’s weather.',
                          illustration: _LiquidOrbVisual(float: _float),
                        ),
                        _IntroSlide(
                          eyebrow: 'Live Weather · Sound',
                          title: 'Live Atmospheric Worlds & Soundscapes',
                          body:
                              'Real weather for your city, living skies for '
                              'every mood, and calming nature audio — or '
                              'soft Tilawat — playing in the background.',
                          illustration: const _WorldsVisual(),
                        ),
                        _IntroSlide(
                          eyebrow: 'Insights · Journal',
                          title: 'Discover Your Mood & Weather Patterns',
                          body:
                              'Log each day in seconds and watch your '
                              'patterns unfold — weekly insights and a '
                              'journal that shows how your weather changes.',
                          illustration: const _PatternsVisual(),
                        ),
                        _SetupPage(
                          nameController: _nameController,
                          cityController: _cityController,
                          q1: _q1,
                          q2: _q2,
                          q3: _q3,
                          q1Options: _q1Options,
                          q2Options: _q2Options,
                          q3Options: _q3Options,
                          cityResults: _cityResults,
                          searchingCity: _searchingCity,
                          detectingLocation: _detectingLocation,
                          locationError: _locationError,
                          selectedCity: _city,
                          audioChoice: _audioChoice,
                          onNameChanged: (_) => setState(() {}),
                          onQ1Selected: (v) => setState(() => _q1 = v),
                          onQ2Selected: (v) => setState(() => _q2 = v),
                          onQ3Selected: (v) => setState(() => _q3 = v),
                          onCityQueryChanged: _searchCity,
                          onDetectLocation: _detectLocation,
                          onCitySelected: (CityResult city) {
                            setState(() {
                              _city = city;
                              _cityController.text = city.display;
                              _cityResults = <CityResult>[];
                            });
                          },
                          onAudioSelected: (v) =>
                              setState(() => _audioChoice = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildIndicators(),
                  const SizedBox(height: 20),
                  _PillButton(
                    label: _isSetupPage ? 'Get Started' : 'Next',
                    enabled: _isSetupPage ? _canStart : true,
                    onPressed: _onPrimaryPressed,
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Borderless frosted-glass card for the intro slides: BackdropFilter
/// blur 22 over a white 0.08 fill, no border — the liquid-glass
/// panel the slides sit in.
class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          width: double.infinity,
          color: Colors.white.withValues(alpha: 0.08),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
          child: child,
        ),
      ),
    );
  }
}

class _IntroSlide extends StatelessWidget {
  const _IntroSlide({
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.illustration,
  });

  final String eyebrow;
  final String title;
  final String body;
  final Widget illustration;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Text(
            eyebrow.toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: const Color(0xFFC8B6FF).withValues(alpha: 0.9),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 2.5,
            ),
          ),
          const SizedBox(height: 20),
          _GlassPanel(
            child: Column(
              children: [
                illustration,
                const SizedBox(height: 28),
                Text(
                  title,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  body,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 15.5,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Slide 1: the animated 3D glossy liquid orb — the real orb PNG
/// from the home screen, floating gently with a violet glow. Falls
/// back to a pure gradient orb when the PNG is not in the repo yet.
class _LiquidOrbVisual extends StatelessWidget {
  const _LiquidOrbVisual({required this.float});

  final Animation<double> float;

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.sizeOf(context);
    final double size = (math.min(screenSize.width, screenSize.height) * 0.42)
        .clamp(128.0, 168.0)
        .toDouble();
    return AnimatedBuilder(
      animation: float,
      builder: (BuildContext context, Widget? child) {
        return Transform.translate(
          offset: Offset(0, -10 * float.value),
          child: child,
        );
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF7B61FF).withValues(alpha: 0.45),
              blurRadius: 42,
              spreadRadius: 8,
            ),
          ],
        ),
        child: ClipOval(
          child: Image.asset(
            'assets/images/hero_liquid_orb.webp',
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
            cacheHeight: (size * MediaQuery.devicePixelRatioOf(context))
                .round(),
            filterQuality: FilterQuality.medium,
            errorBuilder:
                (BuildContext context, Object error, StackTrace? stack) {
                  return Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        center: Alignment(-0.3, -0.35),
                        colors: <Color>[
                          Color(0xFFFFFFFF),
                          Color(0xFFFFD9EC),
                          Color(0xFFB79CFF),
                        ],
                      ),
                    ),
                    child: const Icon(
                      Icons.wb_sunny,
                      color: Colors.white,
                      size: 64,
                    ),
                  );
                },
          ),
        ),
      ),
    );
  }
}

/// Slide 2: the mood worlds — the real 3D orb PNGs for Khush, Udaas
/// and Ghussa, the middle one raised, with small glass chips for
/// live weather, nature audio and Tilawat underneath.
class _WorldsVisual extends StatelessWidget {
  const _WorldsVisual();

  Widget _miniOrb(
    BuildContext context,
    String asset, {
    bool raised = false,
    required double size,
  }) {
    return Container(
      margin: EdgeInsets.only(top: raised ? 0 : 18),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF7B61FF).withValues(alpha: 0.35),
            blurRadius: 22,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          asset,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          filterQuality: FilterQuality.medium,
          errorBuilder:
              (BuildContext context, Object error, StackTrace? stack) {
                return Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[Color(0xFFB79CFF), Color(0xFF7B61FF)],
                    ),
                  ),
                );
              },
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFFC8B6FF), size: 16),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double orbSize = ((constraints.maxWidth - 28) / 3)
            .clamp(56.0, 78.0)
            .toDouble();
        return Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _miniOrb(
                  context,
                  'assets/images/orb_khush.webp',
                  size: orbSize,
                ),
                const SizedBox(width: 14),
                _miniOrb(
                  context,
                  'assets/images/orb_udaas.webp',
                  raised: true,
                  size: orbSize,
                ),
                const SizedBox(width: 14),
                _miniOrb(
                  context,
                  'assets/images/orb_ghussa.webp',
                  size: orbSize,
                ),
              ],
            ),
            const SizedBox(height: 22),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip(Icons.cloud_outlined, 'Live weather'),
                _chip(Icons.music_note_outlined, 'Nature audio'),
                _chip(Icons.menu_book_outlined, 'Tilawat'),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Slide 3: smart insights & journal — a pure-widget preview: a
/// 7-day mood bar strip and a journal entry row, no new assets.
class _PatternsVisual extends StatelessWidget {
  const _PatternsVisual();

  static const List<double> _weekBars = <double>[
    0.55,
    0.8,
    0.45,
    0.95,
    0.65,
    1.0,
    0.75,
  ];
  static const List<String> _weekDays = <String>[
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.insights_outlined,
                    color: Color(0xFFC8B6FF),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This week · Mostly Khush',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List<Widget>.generate(_weekBars.length, (int i) {
                  return Column(
                    children: [
                      Container(
                        width: 22,
                        height: 64 * _weekBars[i],
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(11),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: <Color>[
                              Color(0xFFB79CFF),
                              Color(0xFF7B61FF),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _weekDays[i],
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.edit_note_outlined,
                color: Color(0xFFC8B6FF),
                size: 22,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  '“Sunny after the rain — today felt lighter.”',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontStyle: FontStyle.italic,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The setup form as the final step — EVERY field from the old
/// single page, unchanged: name (required), the 3 personality
/// questions, city, Music/Tilawat. Only the header is new.
class _SetupPage extends StatelessWidget {
  const _SetupPage({
    required this.nameController,
    required this.cityController,
    required this.q1,
    required this.q2,
    required this.q3,
    required this.q1Options,
    required this.q2Options,
    required this.q3Options,
    required this.cityResults,
    required this.searchingCity,
    required this.detectingLocation,
    required this.locationError,
    required this.selectedCity,
    required this.audioChoice,
    required this.onNameChanged,
    required this.onQ1Selected,
    required this.onQ2Selected,
    required this.onQ3Selected,
    required this.onCityQueryChanged,
    required this.onDetectLocation,
    required this.onCitySelected,
    required this.onAudioSelected,
  });

  final TextEditingController nameController;
  final TextEditingController cityController;
  final String? q1;
  final String? q2;
  final String? q3;
  final List<String> q1Options;
  final List<String> q2Options;
  final List<String> q3Options;
  final List<CityResult> cityResults;
  final bool searchingCity;
  final bool detectingLocation;
  final String? locationError;
  final CityResult? selectedCity;
  final AudioChoice audioChoice;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onQ1Selected;
  final ValueChanged<String> onQ2Selected;
  final ValueChanged<String> onQ3Selected;
  final ValueChanged<String> onCityQueryChanged;
  final VoidCallback onDetectLocation;
  final ValueChanged<CityResult> onCitySelected;
  final ValueChanged<AudioChoice> onAudioSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(
        bottom: 16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          const Text(
            'Let’s set you up',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 27,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'A few quick answers and the app is yours.',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 15,
              height: 1.5,
            ),
          ),
          _NameStep(controller: nameController, onChanged: onNameChanged),
          _QuestionStep(
            question: 'How do you usually feel during the day?',
            options: q1Options,
            selected: q1,
            onSelected: onQ1Selected,
          ),
          _QuestionStep(
            question: 'What helps you relax?',
            options: q2Options,
            selected: q2,
            onSelected: onQ2Selected,
          ),
          _QuestionStep(
            question: 'When do you need this app most?',
            options: q3Options,
            selected: q3,
            onSelected: onQ3Selected,
          ),
          _CityStep(
            controller: cityController,
            results: cityResults,
            searching: searchingCity,
            detecting: detectingLocation,
            locationError: locationError,
            selectedCity: selectedCity,
            onQueryChanged: onCityQueryChanged,
            onDetect: onDetectLocation,
            onSelected: onCitySelected,
          ),
          _AudioStep(selected: audioChoice, onSelected: onAudioSelected),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Prominent tactile luminous pill button — violet gradient, soft
/// glow, gentle press-scale. Disabled (final step, no name yet)
/// falls back to a dim glass pill.
class _PillButton extends StatefulWidget {
  const _PillButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  State<_PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<_PillButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.enabled;
    return AnimatedScale(
      scale: _pressed && enabled ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: enabled
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      // v1.12.1 — deepened under the white label.
                      Color(0xFF8B74F2),
                      Color(0xFF6A4FE0),
                      Color(0xFF6C5CE7),
                    ],
                  )
                : null,
            color: enabled ? null : Colors.white.withValues(alpha: 0.12),
            boxShadow: enabled
                ? <BoxShadow>[
                    BoxShadow(
                      color: const Color(0xFF7B61FF).withValues(alpha: 0.5),
                      blurRadius: 24,
                      spreadRadius: 2,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : null,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onHighlightChanged: (bool value) =>
                setState(() => _pressed = value),
            onTap: enabled ? widget.onPressed : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                child: Center(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: enabled
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.7),
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NameStep extends StatelessWidget {
  const _NameStep({required this.controller, required this.onChanged});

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
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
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
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: controller,
          onChanged: onChanged,
          // No autofocus: the keyboard would pop over the form
          // header before the user has seen the page.
          autofocus: false,
          cursorColor: Colors.white,
          style: const TextStyle(color: Colors.white, fontSize: 18),
          decoration: InputDecoration(
            hintText: 'Your name',
            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.82)),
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
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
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
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? const Color(0xFF5E43D6) : Colors.white,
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
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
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
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: controller,
          onChanged: onQueryChanged,
          cursorColor: Colors.white,
          style: const TextStyle(color: Colors.white, fontSize: 18),
          decoration: InputDecoration(
            hintText: 'Type your city',
            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.82)),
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.65)),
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
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFFFE0E0),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
        if (searching) ...[
          const SizedBox(height: 16),
          const Center(child: CircularProgressIndicator(color: Colors.white)),
        ],
        if (results.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassCard(
            frosted: false,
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
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        city.country,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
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
            frosted: false,
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'City: ${selectedCity!.display}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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
  const _AudioStep({required this.selected, required this.onSelected});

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
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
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
          'You can play any track anytime from Audio Studio.',
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 15, height: 1.4),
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
              color: selected ? const Color(0xFF5E43D6) : Colors.white,
              size: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? const Color(0xFF5E43D6) : Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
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
              const Icon(Icons.check_circle, color: Color(0xFF5E43D6)),
          ],
        ),
      ),
    );
  }
}
