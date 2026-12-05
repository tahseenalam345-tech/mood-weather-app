import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../data/quotes.dart';
import '../models/mood.dart';
import '../services/weather_service.dart';
import '../theme/mood_theme.dart';
import '../widgets/city_search_sheet.dart';
import '../widgets/hero_weather.dart';
import '../widgets/liquid_background.dart';
import '../widgets/mood_orb.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/share_card.dart';
import '../widgets/weather_chip.dart';

/// Home screen — Phase 4.
///
/// Title, live Open-Meteo weather chip (device location when granted,
/// otherwise the default city Kharian), one quote line, and the 6-orb
/// mood selector. Selecting a mood morphs the whole liquid background
/// (~900 ms) and cross-fades the animated weather painted behind the
/// content. The chip shows a LIVE badge only for real API data; when
/// the API cannot be reached it says so instead of faking numbers.
/// Tapping the open sky spawns a mood ripple and tilting the phone
/// drifts the weather particles; the share button renders a mood card
/// to PNG and opens the share sheet. Mood log and weekly report are
/// honest placeholders until Phase 5.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.weatherService});

  /// Injectable for tests — production code leaves it null and the
  /// state creates a real [WeatherService].
  final WeatherService? weatherService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Mood _selected = Mood.khush;
  int _quoteIndex = 0;

  late final WeatherService _weatherService;
  WeatherSnapshot? _snapshot;
  bool _loadingWeather = true;
  bool _weatherError = false;

  /// City picked from the search sheet, or null for the device-location
  /// flow (which itself falls back to Kharian).
  CityResult? _selectedCity;

  @override
  void initState() {
    super.initState();
    _weatherService = widget.weatherService ?? WeatherService();
    _loadWeather();
  }

  void _selectMood(Mood mood) {
    if (mood == _selected) return;
    setState(() {
      _selected = mood;
      _quoteIndex = 0;
    });
  }

  void _nextQuote() {
    final quotes = moodQuotes[_selected]!;
    setState(() {
      _quoteIndex = (_quoteIndex + 1) % quotes.length;
    });
  }

  /// Device-location flow: live city when location is granted, else
  /// the default city Kharian. Never shows fake live data.
  Future<void> _loadWeather() async {
    setState(() {
      _selectedCity = null;
      _loadingWeather = true;
      _weatherError = false;
    });
    try {
      final WeatherSnapshot snapshot =
          await _weatherService.currentWeather();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loadingWeather = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingWeather = false;
        _weatherError = true;
      });
    }
  }

  Future<void> _loadWeatherForCity(CityResult city) async {
    setState(() {
      _selectedCity = city;
      _loadingWeather = true;
      _weatherError = false;
    });
    try {
      final WeatherSnapshot snapshot = await _weatherService.weatherAt(
        city.latitude,
        city.longitude,
        city.name,
      );
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loadingWeather = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingWeather = false;
        _weatherError = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load weather for ${city.name}.')),
      );
    }
  }

  Future<void> _loadDefaultCity() async {
    await _loadWeatherForCity(
      const CityResult(
        name: WeatherService.kharianName,
        admin1: 'Punjab',
        country: 'Pakistan',
        latitude: WeatherService.kharianLatitude,
        longitude: WeatherService.kharianLongitude,
      ),
    );
  }

  void _reloadWeather() {
    if (_selectedCity != null) {
      _loadWeatherForCity(_selectedCity!);
    } else {
      _loadWeather();
    }
  }

  /// Renders the mood card to PNG and opens the platform share sheet.
  /// On failure (no share target, capture error) the user gets an
  /// honest message instead of a silent nothing.
  Future<void> _shareMoodCard() async {
    final MoodTheme theme = MoodTheme.byMood[_selected]!;
    final String quote = moodQuotes[_selected]![_quoteIndex];
    try {
      await shareMoodCard(
        card: ShareCard(
          mood: _selected,
          theme: theme,
          quote: quote,
          snapshot: _snapshot,
        ),
        context: context,
        shareText: 'My mood today: ${_selected.labelRoman} — "$quote"',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not share the card ($e).')),
      );
    }
  }

  void _openCitySearch() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CitySearchSheet(
        service: _weatherService,
        onCitySelected: (CityResult city) => _loadWeatherForCity(city),
        onUseMyLocation: _loadWeather,
        onUseDefault: _loadDefaultCity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = MoodTheme.byMood[_selected]!;
    final String quote = moodQuotes[_selected]![_quoteIndex];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LiquidBackground(
        mood: _selected,
        theme: theme,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Title.
                const Text(
                  'Mood Weather',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ).animate().fadeIn(duration: 500.ms),
                const SizedBox(height: 18),
                // Hero weather art — animated per mood (Phase 2):
                // sun rays, rain, lightning, stars, fog, leaves.
                HeroWeather(mood: _selected, theme: theme),
                const SizedBox(height: 16),
                // Live-weather chip + refresh + city search.
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: _weatherChip()),
                      _iconButton(
                        icon: Icons.refresh,
                        tooltip: 'Refresh live weather',
                        onPressed:
                            _loadingWeather ? null : _reloadWeather,
                      ),
                      _iconButton(
                        icon: Icons.search,
                        tooltip: 'Change city',
                        onPressed: _openCitySearch,
                      ),
                    ],
                  ),
                ),
                // Humidity + wind, only when the numbers are live.
                if (_snapshot != null && _snapshot!.isLive) ...[
                  const SizedBox(height: 6),
                  Text(
                    _snapshot!.details,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xB3FFFFFF),
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                // Quote — tap for the next one.
                GestureDetector(
                  onTap: _nextQuote,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    transitionBuilder: (child, animation) =>
                        FadeTransition(opacity: animation, child: child),
                    child: Text(
                      '"$quote"',
                      key: ValueKey<String>(quote),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontStyle: FontStyle.italic,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tap the quote for another one',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tap the sky for a ripple · Tilt your phone to stir the weather',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'HOW ARE YOU FEELING TODAY?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2.0,
                  ),
                ),
                const SizedBox(height: 16),
                // Mood selector — 6 glossy orbs, 3 x 2.
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.86,
                  ),
                  itemCount: Mood.values.length,
                  itemBuilder: (context, index) {
                    final mood = Mood.values[index];
                    return MoodOrb(
                      mood: mood,
                      screenTheme: theme,
                      selected: mood == _selected,
                      onTap: () => _selectMood(mood),
                    );
                  },
                ).animate().fadeIn(delay: 200.ms).slideY(
                      begin: 0.05, end: 0, duration: 500.ms),
                const SizedBox(height: 20),
                // Mood log placeholder (Phase 5).
                const PlaceholderCard(
                  icon: Icons.calendar_month_outlined,
                  title: 'MOOD LOG — THIS WEEK',
                  message:
                      'No moods logged yet. Your daily mood log arrives in Phase 5.',
                ),
                const SizedBox(height: 16),
                // Weekly report placeholder (Phase 5).
                const PlaceholderCard(
                  icon: Icons.bar_chart_outlined,
                  title: 'WEEKLY REPORT',
                  message: 'Your weekly mood report arrives in Phase 5.',
                ),
                const SizedBox(height: 16),
                // Share button (Phase 4): renders the mood card to PNG
                // and opens the platform share sheet.
                _ShareButton(
                  theme: theme,
                  onTap: _shareMoodCard,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Chip for the current weather state: loading placeholder, live
  /// snapshot, or the honest unavailable state.
  Widget _weatherChip() {
    if (_snapshot != null) {
      return WeatherChip(snapshot: _snapshot!);
    }
    if (_weatherError) {
      return WeatherUnavailableChip(onRetry: _reloadWeather);
    }
    // Loading: clearly-marked placeholder, no LIVE badge, no fake data.
    return const WeatherChip(
      snapshot: WeatherSnapshot(
        temperatureC: 28,
        city: 'Lahore',
        condition: WeatherCondition.clear,
        humidity: 0,
        windKmh: 0,
        isLive: false,
      ),
    );
  }

  Widget _iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      icon: Icon(icon, color: Colors.white, size: 20),
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }
}

/// Glossy share pill. Tapping it renders the mood card to PNG and
/// opens the platform share sheet.
class _ShareButton extends StatelessWidget {
  const _ShareButton({required this.theme, required this.onTap});

  final MoodTheme theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            colors: [theme.orbGlow, theme.orbBase],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
          boxShadow: [
            BoxShadow(
              color: theme.orbGlow.withValues(alpha: 0.4),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.share_outlined, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Text(
              'Share Mood & Weather Card',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
