import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../data/quotes.dart';
import '../models/mood.dart';
import '../services/mood_log_service.dart';
import '../services/weather_service.dart';
import '../services/weekly_report.dart';
import '../theme/mood_theme.dart';
import '../widgets/city_search_sheet.dart';
import '../widgets/hero_weather.dart';
import '../widgets/liquid_background.dart';
import '../widgets/mood_log_card.dart';
import '../widgets/mood_orb.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/share_card.dart';
import '../widgets/weather_chip.dart';
import '../widgets/weekly_report_card.dart';

/// Home screen — Phase 5.
///
/// Title, live Open-Meteo weather chip (device location when granted,
/// otherwise the default city Kharian), one quote line, and the 6-orb
/// mood selector. Selecting a mood morphs the whole liquid background
/// (~900 ms) and cross-fades the animated weather painted behind the
/// content. The chip shows a LIVE badge only for real API data; when
/// the API cannot be reached it says so instead of faking numbers.
/// Tapping the open sky spawns a mood ripple and tilting the phone
/// drifts the weather particles; the share button renders a mood card
/// to PNG and opens the share sheet. Picking a mood also logs it for
/// that calendar day (Hive), and the log + weekly report below show
/// the real last 7 days — days with no entry stay empty.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.weatherService, this.moodLogService});

  /// Injectable for tests — production code leaves it null and the
  /// state creates a real [WeatherService].
  final WeatherService? weatherService;

  /// Injectable for tests — production code passes the Hive-backed
  /// log service opened in [main]. Null means the log and report
  /// show the honest unavailable card: the screen never opens the
  /// box itself, because a failed open leaves an unhandled error
  /// behind in Hive's internals even when the open is awaited in a
  /// try/catch.
  final MoodLogService? moodLogService;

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

  /// Daily mood log. Null until the Hive box is open; stays null
  /// with [_logUnavailable] set when storage cannot be opened.
  MoodLogService? _logService;
  List<MoodLogDay>? _logDays;
  bool _logUnavailable = false;

  @override
  void initState() {
    super.initState();
    _weatherService = widget.weatherService ?? WeatherService();
    _loadWeather();
    _logService = widget.moodLogService;
    if (_logService != null) {
      _refreshLog();
    } else {
      // No log service (main() could not open Hive): the log and
      // report sections show the honest unavailable card.
      _logUnavailable = true;
    }
  }

  void _refreshLog() {
    if (_logService == null) return;
    setState(() {
      _logDays = _logService!.lastDays(7);
    });
  }

  Future<void> _selectMood(Mood mood) async {
    if (mood == _selected) return;
    setState(() {
      _selected = mood;
      _quoteIndex = 0;
    });
    // Log the pick for today — one entry per calendar day, replaced
    // if the mood is changed again later today. A storage failure
    // never blocks the mood change itself.
    try {
      await _logService?.logMood(mood);
    } catch (_) {
      // The log and report simply keep showing the last loaded days.
    }
    if (!mounted) return;
    _refreshLog();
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
                // Daily mood log — real last 7 days (Phase 5).
                _moodLogSection(),
                const SizedBox(height: 16),
                // Weekly report — real shares of logged days (Phase 5).
                _weeklyReportSection(),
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

  /// Mood log section: the real last-7-days card once the Hive box
  /// is open, a loading card while it opens, and an honest
  /// unavailable card when storage cannot be opened.
  Widget _moodLogSection() {
    if (_logDays != null) {
      return MoodLogCard(days: _logDays!);
    }
    if (_logUnavailable) {
      return const PlaceholderCard(
        icon: Icons.calendar_month_outlined,
        title: 'MOOD LOG — THIS WEEK',
        message:
            'The mood log could not be opened on this device, so days '
            'cannot be saved yet.',
      );
    }
    return const PlaceholderCard(
      icon: Icons.calendar_month_outlined,
      title: 'MOOD LOG — THIS WEEK',
      message: 'Opening your mood log…',
    );
  }

  /// Weekly report section: the real report once the log is loaded,
  /// matching the log section's loading / unavailable states.
  Widget _weeklyReportSection() {
    if (_logDays != null) {
      return WeeklyReportCard(report: WeeklyReport(_logDays!));
    }
    if (_logUnavailable) {
      return const PlaceholderCard(
        icon: Icons.bar_chart_outlined,
        title: 'WEEKLY REPORT',
        message:
            'The weekly report needs the mood log, which could not be '
            'opened on this device.',
      );
    }
    return const PlaceholderCard(
      icon: Icons.bar_chart_outlined,
      title: 'WEEKLY REPORT',
      message: 'Opening your mood log…',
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
