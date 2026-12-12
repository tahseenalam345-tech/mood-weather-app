import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/user_profile_service.dart';
import '../services/weather_api_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/weather_condition_icon.dart';
import '../widgets/scroll_activity.dart';

/// Maps a city's live weather to one of the app's six
/// atmospheric backgrounds (v4.14).
///
/// Clear / sunny / warm day → Khush; rain / drizzle /
/// thunderstorm → Udaas; extreme heat (>38 °C) or a severe storm
/// alert → Ghussa; clear night → Thaka Hua; fog / mist / haze /
/// smog / overcast (and snow, a grey-sky day) → Pareshan; partly
/// cloudy / mild pleasant breeze → Pur-Sukoon. The order matters:
/// heat and severe alerts win first, then rain and storms, then
/// night, then fog and overcast — so a rainy night is Udaas, not
/// Thaka Hua.
Mood weatherMoodFor(WeatherDetail detail) {
  if (detail.temperatureC > 38 || detail.severeStormAlert) {
    return Mood.ghussa;
  }
  switch (detail.condition) {
    case WeatherCondition.thunderstorm:
    case WeatherCondition.rain:
    case WeatherCondition.heavyRain:
    case WeatherCondition.drizzle:
      return Mood.udaas;
    case WeatherCondition.fog:
    case WeatherCondition.cloudy:
    case WeatherCondition.overcast:
    case WeatherCondition.snow:
      return Mood.pareshan;
    case WeatherCondition.clear:
      return detail.isDay ? Mood.khush : Mood.thakaHua;
    case WeatherCondition.partlyCloudy:
      return Mood.purSukoon;
  }
}

/// Weather tab (v4.14) — the 5th bottom-nav page.
///
/// A full live-weather page in frosted liquid glass: hero current
/// weather, Next 24 Hours, By Day (7–10 days), and a 2×3 metrics
/// grid, over its OWN atmospheric background. The background is
/// driven by [_weatherMoodMode] — local state on this screen only,
/// mapped from the selected city's live condition — and reported
/// to the shell through [onWeatherMoodChanged] so the shell can
/// paint that background (and theme the nav) while this tab is
/// active.
///
/// STRICT ISOLATION: this screen never writes the Home mood.
/// It touches no mood-log, audio, or ambient service — only
/// [WeatherApiService] (live weather) and [UserProfileService]
/// (the optional API key, saved cities, and this tab's last city
/// — stored under its own keys, never the onboarding city).
class WeatherScreen extends StatefulWidget {
  const WeatherScreen({
    super.key,
    required this.apiService,
    required this.profileService,
    this.onWeatherMoodChanged,
    this.onWeatherUpdated,
    this.temperatureUnit = TemperatureUnit.celsius,
    this.cityOverride,
  });

  final WeatherApiService apiService;

  /// Nullable like everywhere else in the shell: without a
  /// profile service the tab still works, it just cannot persist
  /// the API key, saved cities, or the last city.
  final UserProfileService? profileService;

  /// Temperature unit (v1.0.0 — Settings). All stored values are
  /// Celsius; this screen converts at display time only. The
  /// weather→mood mapping still uses the Celsius thresholds.
  final TemperatureUnit temperatureUnit;

  /// Live city override (v1.0.0 — Settings). The shell sets this
  /// when a city is picked anywhere (Home search, Settings
  /// default city); this tab reloads for it at once instead of
  /// waiting for the next launch.
  final ValueNotifier<CityResult?>? cityOverride;

  /// Fired whenever the mapped weather mood changes. The shell
  /// mirrors it for the whole-screen background + nav theme only
  /// while this tab is active, and (v4.14.3) switches the ambient
  /// soundscape to it while this tab is active; it NEVER writes
  /// the Home mood.
  final ValueChanged<Mood>? onWeatherMoodChanged;

  /// Fired after every successful live load (v1.11.0) with the
  /// city + temperature, so the shell can keep the home-screen
  /// widget's weather line fresh. Display-only: it never writes
  /// the Home mood or the Home weather snapshot.
  final void Function(String city, double temperatureC)? onWeatherUpdated;

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  static const CityResult _kharian = CityResult(
    name: WeatherService.kharianName,
    admin1: 'Punjab',
    country: 'Pakistan',
    latitude: WeatherService.kharianLatitude,
    longitude: WeatherService.kharianLongitude,
  );

  /// The weather-driven background mood — LOCAL to this screen.
  /// Defaults to Pur-Sukoon (soft and neutral) until the first
  /// live load maps the real condition.
  Mood _weatherMoodMode = Mood.purSukoon;

  CityResult _city = _kharian;
  WeatherDetail? _detail;
  bool _loading = true;
  String? _error;
  bool _usingGps = false;

  List<CityResult> _savedCities = <CityResult>[];

  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  List<CityResult> _suggestions = <CityResult>[];
  bool _searching = false;
  String? _searchError;

  @override
  void initState() {
    super.initState();
    _savedCities = widget.profileService?.weatherSavedCities ?? <CityResult>[];
    _city = widget.profileService?.weatherLastCity ?? _kharian;
    widget.cityOverride?.addListener(_onCityOverride);
    _load(_city);
  }

  @override
  void dispose() {
    widget.cityOverride?.removeListener(_onCityOverride);
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// A city was picked outside this tab (v1.0.0): reload for it.
  /// A null value, or the city this tab already shows, is
  /// ignored — so the shell's startup load never double-fetches.
  void _onCityOverride() {
    final CityResult? city = widget.cityOverride?.value;
    if (city == null || !mounted) return;
    // The pick was already saved to recents by Settings / the
    // first-run setup sheet (v1.12.0): refresh the chips too,
    // even when it is the city already showing.
    final List<CityResult> saved =
        widget.profileService?.weatherSavedCities ?? <CityResult>[];
    if (saved.isNotEmpty) {
      setState(() => _savedCities = saved);
    }
    if (city.name == _city.name &&
        city.latitude == _city.latitude &&
        city.longitude == _city.longitude) {
      return;
    }
    _load(city);
  }

  /// Applies a newly mapped mood: local state first, then the
  /// shell mirror (background + nav theme). Never touches the
  /// Home mood.
  void _applyMood(Mood mood) {
    if (mood == _weatherMoodMode) return;
    setState(() => _weatherMoodMode = mood);
    widget.onWeatherMoodChanged?.call(mood);
  }

  Future<void> _load(CityResult city) async {
    if (!mounted) return;
    setState(() {
      _city = city;
      _loading = true;
      _error = null;
    });
    try {
      final WeatherDetail detail = await widget.apiService.fetchWeather(city);
      if (!mounted) return;
      await widget.profileService?.setWeatherLastCity(city);
      setState(() {
        _detail = detail;
        _loading = false;
      });
      _applyMood(weatherMoodFor(detail));
      widget.onWeatherUpdated?.call(detail.cityName, detail.temperatureC);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is WeatherException
            ? e.message
            : 'Could not load the weather.';
      });
    }
  }

  Future<void> _refresh() => _load(_city);

  Future<void> _selectCity(CityResult city) async {
    _searchController.clear();
    setState(() {
      _query = '';
      _suggestions = <CityResult>[];
      _usingGps = false;
    });
    final List<CityResult> updated = <CityResult>[
      city,
      ..._savedCities.where(
        (CityResult c) =>
            !(c.name == city.name &&
                c.latitude == city.latitude &&
                c.longitude == city.longitude),
      ),
    ].take(6).toList();
    setState(() => _savedCities = updated);
    await widget.profileService?.addWeatherSavedCity(city);
    await _load(city);
  }

  Future<void> _useCurrentLocation() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final WeatherDetail detail = await widget.apiService
          .fetchWeatherForCurrentPosition();
      if (!mounted) return;
      final CityResult city = CityResult(
        name: detail.cityName,
        admin1: '',
        country: detail.country,
        latitude: detail.latitude,
        longitude: detail.longitude,
      );
      await widget.profileService?.setWeatherLastCity(city);
      setState(() {
        _city = city;
        _detail = detail;
        _loading = false;
        _usingGps = true;
      });
      _applyMood(weatherMoodFor(detail));
      widget.onWeatherUpdated?.call(detail.cityName, detail.temperatureC);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location is unavailable — showing Kharian.'),
        ),
      );
      await _load(_kharian);
    }
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    setState(() {
      _query = query.trim();
      _suggestions = <CityResult>[];
      _searchError = null;
      _searching = _query.isNotEmpty;
    });
    if (_query.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final List<CityResult> results = await widget.apiService.searchCities(
          _query,
        );
        if (!mounted) return;
        setState(() {
          _suggestions = results;
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _suggestions = <CityResult>[];
          _searching = false;
          _searchError = 'Search failed — check your connection.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // The screen themes itself from its OWN weather mood — never
    // from the Home mood — so the glass and text always match the
    // background behind them.
    final MoodTheme theme = MoodTheme.byMood[_weatherMoodMode]!;
    final Color ink = theme.textPrimary;
    // v1.12.1 — the source line sits direct on artwork:
    // secondary, not faint.
    final Color inkSoft = theme.textSecondary;

    return SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: _refresh,
        // v1.12.1 — white spinner on a dark disc: readable on
        // every scene (the accent spinner vanished on light ones).
        color: Colors.white,
        backgroundColor: const Color(0xFF1B1F32),
        child: SingleChildScrollView(
          physics: kLightScrollPhysics,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Weather',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jakarta(
                  color: theme.headerTextColor,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  // v1.12.1 — ivory title over the bright light
                  // scenes gets a strong shadow; dark scenes keep
                  // the subtle one.
                  shadows: theme.isDarkScene
                      ? _textShadow(theme)
                      : const <Shadow>[
                          Shadow(
                            color: Color(0x73000000),
                            blurRadius: 12,
                            offset: Offset(0, 1),
                          ),
                        ],
                ),
              ),
              const SizedBox(height: 14),
              _searchBar(theme),
              const SizedBox(height: 10),
              if (_query.isNotEmpty) ...[
                _suggestionsCard(theme),
                const SizedBox(height: 10),
              ],
              _cityChips(theme),
              const SizedBox(height: 16),
              if (_detail == null && _loading)
                _loadingCard(theme)
              else if (_detail == null && _error != null)
                _errorCard(theme)
              else if (_detail != null) ...[
                _heroCard(_detail!, theme).animate().fadeIn(duration: 400.ms),
                const SizedBox(height: 14),
                _hourlyCard(_detail!, theme),
                const SizedBox(height: 14),
                _dailyCard(_detail!, theme),
                const SizedBox(height: 14),
                _metricsGrid(_detail!, theme),
                const SizedBox(height: 16),
                Text(
                  _detail!.source == WeatherDataSource.weatherApi
                      ? 'Live · WeatherAPI.com'
                      : 'Live · Open-Meteo',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: inkSoft,
                    fontSize: 11,
                    shadows: _textShadow(theme),
                  ),
                ),
              ],
              if (_loading && _detail != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ink,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Dark-scene drop shadow (same rule as Home): crisp text over
  /// the dark storm / night / volcano scenes, plain text on the
  /// light ones.
  List<Shadow>? _textShadow(MoodTheme theme) => theme.isDarkScene
      ? const <Shadow>[
          Shadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 1)),
        ]
      : null;

  // ------------------------------------------------------------------
  // Search + saved cities
  // ------------------------------------------------------------------

  Widget _searchBar(MoodTheme theme) {
    final Color ink = theme.textPrimary;
    // v1.12.1 — hint + icons at secondary strength, not faint.
    final Color inkSoft = theme.textSecondary;
    return GlassCard(
      frosted: false,
      theme: theme,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      borderRadius: 20,
      child: TextField(
        controller: _searchController,
        onChanged: _onQueryChanged,
        textInputAction: TextInputAction.search,
        style: AppFonts.jakarta(color: ink, fontSize: 15),
        cursorColor: ink,
        decoration: InputDecoration(
          hintText: 'Search any city…',
          hintStyle: AppFonts.jakarta(color: inkSoft, fontSize: 15),
          prefixIcon: Icon(Icons.search, color: inkSoft, size: 22),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: Icon(Icons.clear, color: inkSoft, size: 20),
                  onPressed: () {
                    _searchController.clear();
                    _onQueryChanged('');
                  },
                ),
          border: InputBorder.none,
        ),
      ),
    );
  }

  Widget _suggestionsCard(MoodTheme theme) {
    final Color ink = theme.textPrimary;
    final Color inkSoft = theme.textSecondary;
    if (_searching) {
      return GlassCard(
        frosted: false,
        theme: theme,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: ink),
            ),
          ),
        ),
      );
    }
    if (_searchError != null) {
      return GlassCard(
        frosted: false,
        theme: theme,
        child: Text(
          _searchError!,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.jakarta(color: inkSoft, fontSize: 14),
        ),
      );
    }
    if (_suggestions.isEmpty) {
      return GlassCard(
        frosted: false,
        theme: theme,
        child: Text(
          'No city found for "$_query".',
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.jakarta(color: inkSoft, fontSize: 14),
        ),
      );
    }
    return GlassCard(
      frosted: false,
      theme: theme,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 240),
        child: ListView.builder(
          physics: kLightScrollPhysics,
          shrinkWrap: true,
          itemCount: _suggestions.length,
          itemBuilder: (context, index) {
            final CityResult city = _suggestions[index];
            return InkWell(
              onTap: () => _selectCity(city),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 10,
                ),
                child: Row(
                  children: [
                    Icon(Icons.place_outlined, color: inkSoft, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        city.display,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.jakarta(
                          color: ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        city.country,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.jakarta(color: inkSoft, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _cityChips(MoodTheme theme) {
    // Horizontal list needs a bounded height; derive it from
    // the (clamped) text scale instead of fixing 38 px, so
    // chip labels grow instead of clipping.
    final double textScale = MediaQuery.textScalerOf(context).scale(1);
    return SizedBox(
      height: 22 + 16 * textScale,
      child: ListView(
        physics: kLightScrollPhysics,
        scrollDirection: Axis.horizontal,
        children: [
          _chip(
            theme: theme,
            label: 'My location',
            icon: Icons.my_location,
            selected: _usingGps,
            onTap: _useCurrentLocation,
          ),
          for (final CityResult city in _savedCities)
            _chip(
              theme: theme,
              label: city.name,
              icon: Icons.place_outlined,
              selected:
                  !_usingGps &&
                  city.name == _city.name &&
                  city.latitude == _city.latitude &&
                  city.longitude == _city.longitude,
              onTap: () => _selectCity(city),
            ),
        ],
      ),
    );
  }

  Widget _chip({
    required MoodTheme theme,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final Color ink = theme.textPrimary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            // v1.12.1 — opaque deepened accent under the white
            // label (raw accent at 0.85 failed contrast).
            color: selected ? theme.filledAccent : theme.cardFill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? theme.filledAccent : theme.cardBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: selected ? Colors.white : ink),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: selected ? Colors.white : ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // Hero current weather
  // ------------------------------------------------------------------

  Widget _heroCard(WeatherDetail d, MoodTheme theme) {
    final Color ink = theme.textPrimary;
    final Color inkSoft = theme.textSecondary;
    // v1.14.0: condition artwork shrinks on compact phones so
    // the city / temperature column never gets squeezed into
    // one-letter wrapping beside a fixed 104 px icon.
    final double iconSize = ((MediaQuery.sizeOf(context).width - 79) * 0.36)
        .clamp(72.0, 104.0);
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.cityName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.jakarta(
                        color: ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        shadows: _textShadow(theme),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      d.country.isEmpty
                          ? _formatLocalTime(d.localTime)
                          : '${d.country} · ${_formatLocalTime(d.localTime)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.jakarta(
                        color: inkSoft,
                        fontSize: 13,
                        shadows: _textShadow(theme),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              widget.temperatureUnit.format(d.temperatureC),
                              maxLines: 1,
                              softWrap: false,
                              style: AppFonts.jakarta(
                                color: ink,
                                fontSize: 56,
                                fontWeight: FontWeight.w800,
                                height: 1.0,
                                shadows: _textShadow(theme),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d.conditionLabel,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.jakarta(
                                    color: ink,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    shadows: _textShadow(theme),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Feels like ${widget.temperatureUnit.format(d.feelsLikeC)}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.jakarta(
                                    color: inkSoft,
                                    fontSize: 13,
                                    shadows: _textShadow(theme),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'H: ${widget.temperatureUnit.format(d.tempMaxC)}  •  '
                                  'L: ${widget.temperatureUnit.format(d.tempMinC)}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.jakarta(
                                    color: inkSoft,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    shadows: _textShadow(theme),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Premium 3D metallic condition icon (v4.14.2) —
              // falls back to the flat condition icon when the PNG
              // is not placed yet (fresh pull).
              WeatherConditionIcon(
                condition: d.condition,
                isDay: d.isDay,
                size: iconSize,
                color: ink,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // Hourly forecast
  // ------------------------------------------------------------------

  Widget _hourlyCard(WeatherDetail d, MoodTheme theme) {
    final Color ink = theme.textPrimary;
    return GlassCard(
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'NEXT 24 HOURS',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(
              color: ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              shadows: _textShadow(theme),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            // Horizontal strip height follows the clamped text
            // scale (116 px at 1.0) instead of clipping card
            // text at larger settings.
            height: 86 + 30 * MediaQuery.textScalerOf(context).scale(1),
            child: ListView(
              physics: kLightScrollPhysics,
              scrollDirection: Axis.horizontal,
              // v4.14.3 — hourly cards plus a Sunrise / Sunset card
              // inserted at its matching hour slot (see
              // [_hourlyStripItems]); same 62-wide layout and 30px
              // icon as the hourly cards, so the 116px strip height
              // from the v4.14.1 overflow fix still fits.
              children: _hourlyStripItems(d, theme),
            ),
          ),
        ],
      ),
    );
  }

  /// Next 24 Hours strip contents (v4.14.3): the hourly cards in
  /// order, plus a Sunrise / Sunset card inserted at its matching
  /// hour slot, in chronological order among them.
  ///
  /// An event is shown ONLY when it falls inside the displayed
  /// 24h window (after the first hourly slot, before the last
  /// slot + 1h). Sunrise/sunset come from today's forecast, so a
  /// sunrise that already passed — or a sunset after the window
  /// ends — is simply omitted, never shown with a wrong time.
  List<Widget> _hourlyStripItems(WeatherDetail d, MoodTheme theme) {
    final List<_StripSlot> slots = _hourlySlots(d);
    final List<Widget> items = <Widget>[];
    int hourIndex = 0;
    for (final _StripSlot slot in slots) {
      if (slot.isSunrise != null) {
        items.add(_sunEventCard(slot.time, slot.isSunrise!, theme));
      } else {
        items.add(_hourCard(slot.hour!, hourIndex, theme));
        hourIndex++;
      }
    }
    return items;
  }

  /// Merges the hourly cards with the sunrise/sunset events that
  /// fall inside the displayed window, in chronological order.
  List<_StripSlot> _hourlySlots(WeatherDetail d) {
    final List<HourlyWeather> hours = d.hourly;
    final List<_StripSlot> slots = hours.map(_StripSlot.hour).toList();
    if (hours.isEmpty) return slots;
    final DateTime windowStart = hours.first.time;
    final DateTime windowEnd = hours.last.time.add(const Duration(hours: 1));
    final List<_StripSlot> events = <_StripSlot>[
      if (d.sunrise != null) _StripSlot.sun(d.sunrise!, true),
      if (d.sunset != null) _StripSlot.sun(d.sunset!, false),
    ];
    for (final _StripSlot event in events) {
      // Outside the window: omit, never show a wrong time.
      if (!event.time.isAfter(windowStart) || !event.time.isBefore(windowEnd)) {
        continue;
      }
      int at = slots.indexWhere((_StripSlot s) => s.time.isAfter(event.time));
      if (at < 0) at = slots.length;
      slots.insert(at, event);
    }
    return slots;
  }

  /// One hourly card (unchanged from v4.14.1 — extracted so the
  /// strip can interleave sun-event cards). Index 0 is the "Now"
  /// card and gets the accent tint.
  Widget _hourCard(HourlyWeather h, int index, MoodTheme theme) {
    final Color ink = theme.textPrimary;
    final Color inkSoft = theme.textSecondary;
    return Container(
      width: 62,
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        // v1.12.1 — dark scenes: deepened accent at 0.38 so the
        // white text keeps contrast; light scenes keep the tint.
        color: index == 0
            ? (theme.isDarkScene
                  ? theme.filledAccent.withValues(alpha: 0.38)
                  : theme.accent.withValues(alpha: 0.25))
            : theme.cardFill.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: index == 0 ? theme.accent : theme.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            index == 0 ? 'Now' : _formatHour(h.time),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(
              color: ink,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              shadows: _textShadow(theme),
            ),
          ),
          const SizedBox(height: 6),
          WeatherConditionIcon(
            condition: h.condition,
            isDay: h.isDay,
            size: 30,
            color: ink,
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              h.precipProbability > 0 ? '${h.precipProbability}%' : '—',
              maxLines: 1,
              softWrap: false,
              style: AppFonts.jakarta(
                // v1.12.1 — light blue only on dark scenes.
                color: theme.isDarkScene
                    ? const Color(0xFF7FB8FF)
                    : const Color(0xFF1663B8),
                fontSize: 11,
                fontWeight: FontWeight.w600,
                shadows: _textShadow(theme),
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.temperatureUnit.format(h.temperatureC),
              maxLines: 1,
              softWrap: false,
              style: AppFonts.jakarta(
                color: inkSoft,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                shadows: _textShadow(theme),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Sunrise / Sunset card (v4.14.3) — same 62-wide layout and
  /// 30px icon as the hourly cards, so the 116px strip height
  /// still fits: hour label, sun PNG, "Sunrise"/"Sunset", and the
  /// exact time (e.g. "6:52 AM"). Accent tint + border mark it as
  /// an event, like the "Now" card.
  Widget _sunEventCard(DateTime time, bool isSunrise, MoodTheme theme) {
    final Color ink = theme.textPrimary;
    final Color inkSoft = theme.textSecondary;
    return Container(
      width: 62,
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        // v1.12.1 — same Now-card rule for the sun-event card.
        color: theme.isDarkScene
            ? theme.filledAccent.withValues(alpha: 0.38)
            : theme.accent.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.accent),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _formatHour(time),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(
              color: ink,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              shadows: _textShadow(theme),
            ),
          ),
          const SizedBox(height: 6),
          _SunEventIcon(isSunrise: isSunrise, size: 30, color: ink),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              isSunrise ? 'Sunrise' : 'Sunset',
              maxLines: 1,
              softWrap: false,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                shadows: _textShadow(theme),
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _formatHHMM(time),
              maxLines: 1,
              softWrap: false,
              style: AppFonts.jakarta(
                color: inkSoft,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                shadows: _textShadow(theme),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // Daily forecast
  // ------------------------------------------------------------------

  Widget _dailyCard(WeatherDetail d, MoodTheme theme) {
    final Color ink = theme.textPrimary;
    final Color inkSoft = theme.textSecondary;
    final List<DailyWeather> days = d.daily;
    double weekMin = days.isEmpty
        ? 0
        : days.map((DailyWeather x) => x.tempMinC).reduce(math.min);
    double weekMax = days.isEmpty
        ? 1
        : days.map((DailyWeather x) => x.tempMaxC).reduce(math.max);
    if ((weekMax - weekMin).abs() < 1) weekMax = weekMin + 1;

    return GlassCard(
      frosted: false,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'BY DAY',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(
              color: ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              shadows: _textShadow(theme),
            ),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < days.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  SizedBox(
                    width: 52,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _dayLabel(days[i].date, d.localTime),
                        maxLines: 1,
                        softWrap: false,
                        style: AppFonts.jakarta(
                          color: ink,
                          fontSize: 14,
                          fontWeight: i == 0
                              ? FontWeight.w800
                              : FontWeight.w600,
                          shadows: _textShadow(theme),
                        ),
                      ),
                    ),
                  ),
                  WeatherConditionIcon(
                    condition: days[i].condition,
                    isDay: true,
                    size: 30,
                    color: ink,
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 38,
                    child: days[i].precipProbability > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              // v1.12.1 — scene-aware blue pill.
                              color: theme.isDarkScene
                                  ? const Color(0xFF3B82F6)
                                        .withValues(alpha: 0.25)
                                  : const Color(0xFF1663B8)
                                        .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${days[i].precipProbability}%',
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: AppFonts.jakarta(
                                  color: theme.isDarkScene
                                      ? const Color(0xFF9CC8FF)
                                      : const Color(0xFF1663B8),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          )
                        : Text(
                            '—',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            softWrap: false,
                            style: AppFonts.jakarta(
                              color: inkSoft,
                              fontSize: 12,
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 30,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        widget.temperatureUnit.format(days[i].tempMinC),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        softWrap: false,
                        style: AppFonts.jakarta(
                          color: inkSoft,
                          fontSize: 14,
                          shadows: _textShadow(theme),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TempRangeBar(
                      min: days[i].tempMinC,
                      max: days[i].tempMaxC,
                      weekMin: weekMin,
                      weekMax: weekMax,
                      theme: theme,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 30,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        widget.temperatureUnit.format(days[i].tempMaxC),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        softWrap: false,
                        style: AppFonts.jakarta(
                          color: ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          shadows: _textShadow(theme),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (i != days.length - 1)
              Divider(
                height: 1,
                // v1.12.1 — scene-aware ink (cardBorder at 0.4 was
                // near-invisible on both scene types).
                color: theme.isDarkScene
                    ? Colors.white.withValues(alpha: 0.35)
                    : theme.textPrimary.withValues(alpha: 0.35),
              ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // Metrics grid
  // ------------------------------------------------------------------

  Widget _metricsGrid(WeatherDetail d, MoodTheme theme) {
    // v1.14.0: intrinsic-height two-column rows instead of an
    // aspect-ratio grid. Each row is as tall as its tallest
    // tile's real content, so UV bar / wind lines / sun-arc
    // times can never overflow vertically on narrow phones or
    // at larger text scales.
    final List<Widget> tiles = <Widget>[
      _metricTile(
        theme: theme,
        icon: Icons.wb_sunny_outlined,
        label: 'UV INDEX',
        value: d.uvIndex == null ? '—' : d.uvIndex!.toStringAsFixed(0),
        sub: d.uvIndex == null ? 'Not reported' : _uvLevel(d.uvIndex!),
        footer: d.uvIndex == null
            ? null
            : _LevelBar(
                value: d.uvIndex! / 11,
                gradient: const LinearGradient(
                  colors: <Color>[
                    Color(0xFF4CAF50),
                    Color(0xFFFFC107),
                    Color(0xFFFF5722),
                    Color(0xFF9C27B0),
                  ],
                ),
              ),
      ),
      _metricTile(
        theme: theme,
        icon: Icons.air_outlined,
        label: 'WIND',
        value: '${d.windKmh.round()} km/h',
        sub:
            '${d.windCompass} · Gusts '
            '${d.windGustKmh == null ? '—' : '${d.windGustKmh!.round()} km/h'}',
        // v4.14.1: the "blowing toward …" compass footer is gone —
        // it duplicated the ENE direction above and overflowed the
        // tile by 14px (plus a horizontal strip on the right edge).
      ),
      _metricTile(
        theme: theme,
        icon: Icons.water_drop_outlined,
        label: 'HUMIDITY',
        value: '${d.humidity}%',
        sub: d.dewPointC == null
            ? 'Dew point —'
            : 'Dew point ${widget.temperatureUnit.format(d.dewPointC!)}',
      ),
      _metricTile(
        theme: theme,
        icon: Icons.visibility_outlined,
        // v4.14.1: was 'VISIBILITY · PRESSURE' — truncated to
        // 'VISIBILITY · PR…' on narrow phones. Pressure + AQI live
        // in the sub-line below, where they fit.
        label: 'VISIBILITY',
        value: d.visibilityKm == null
            ? '—'
            : '${d.visibilityKm!.toStringAsFixed(0)} km',
        // v4.14.1: dropped the trailing AQI word label ('Unhealthy'
        // was cut mid-word to 'Unh…'); the number alone fits cleanly.
        sub:
            '${d.pressureHpa.round()} hPa'
            '${d.usAqi == null ? '' : '  ·  AQI ${d.usAqi}'}',
      ),
      _metricTile(
        theme: theme,
        icon: Icons.wb_twilight_outlined,
        label: 'SUNRISE & SUNSET',
        value: '',
        sub: '',
        footer: _SunArc(
          sunrise: d.sunrise,
          sunset: d.sunset,
          now: d.localTime,
          theme: theme,
        ),
      ),
      _metricTile(
        theme: theme,
        icon: Icons.umbrella_outlined,
        label: 'PRECIPITATION',
        value: '${d.precipMm.toStringAsFixed(1)} mm',
        // v4.14.1: was 'Today · Cloud cover 33%' — the trailing '%'
        // was cut off on narrow phones; 'Clouds' fits whole.
        sub: 'Today · Clouds ${d.cloudCoverPct}%',
      ),
    ];
    return Column(
      children: [
        for (int i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[i]),
                const SizedBox(width: 12),
                Expanded(
                  child: i + 1 < tiles.length
                      ? tiles[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _metricTile({
    required MoodTheme theme,
    required IconData icon,
    required String label,
    required String value,
    required String sub,
    Widget? footer,
  }) {
    final Color ink = theme.textPrimary;
    final Color inkSoft = theme.textSecondary;
    return GlassCard(
      frosted: false,
      theme: theme,
      // v4.14.1: 12 (was 14) — frees 4px of vertical room so the UV
      // level bar and sun-arc times fit inside the tile.
      padding: const EdgeInsets.all(12),
      borderRadius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: inkSoft, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: inkSoft,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    // v4.14.1: 0.6 (was 0.8) — 'SUNRISE & SUNSET' fits
                    // whole on a 360dp phone instead of ellipsizing.
                    letterSpacing: 0.6,
                    shadows: _textShadow(theme),
                  ),
                ),
              ),
            ],
          ),
          if (value.isNotEmpty) ...[
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                softWrap: false,
                style: AppFonts.jakarta(
                  color: ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  shadows: _textShadow(theme),
                ),
              ),
            ),
          ],
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.jakarta(
                color: inkSoft,
                fontSize: 12,
                shadows: _textShadow(theme),
              ),
            ),
          ],
          if (footer != null) ...[
            // v4.14.1: 6 (was 8) — part of the UV-tile overflow fix.
            const SizedBox(height: 6),
            footer,
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // Loading / error states
  // ------------------------------------------------------------------

  Widget _loadingCard(MoodTheme theme) {
    final Color ink = theme.textSecondary;
    return GlassCard(
      frosted: false,
      theme: theme,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                // v1.12.1 — deepened accent on light scenes.
                color: theme.isDarkScene ? theme.accent : theme.filledAccent,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Loading live weather for ${_city.name}…',
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.jakarta(color: ink, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorCard(MoodTheme theme) {
    final Color ink = theme.textPrimary;
    final Color inkSoft = theme.textSecondary;
    return GlassCard(
      frosted: false,
      theme: theme,
      child: Column(
        children: [
          Icon(Icons.cloud_off_outlined, color: inkSoft, size: 40),
          const SizedBox(height: 12),
          Text(
            'Weather is unavailable',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(
              color: ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _error ?? 'Check your connection and try again.',
            textAlign: TextAlign.center,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(color: inkSoft, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: () => _load(_city),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                // v1.12.1 — deepened accent under the white label.
                color: theme.filledAccent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Try again',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jakarta(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // Formatting helpers (city-local times, never device time)
  // ------------------------------------------------------------------

  static const List<String> _weekdays = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _formatHour(DateTime t) {
    final int h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  /// Exact clock time with minutes (v4.14.3 — the sunrise/sunset
  /// cards show e.g. "6:52 AM").
  String _formatHHMM(DateTime t) {
    final int h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final String m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  String _formatLocalTime(DateTime t) {
    final String day = _weekdays[t.weekday - 1];
    final String month = _months[t.month - 1];
    final int h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final String m = t.minute.toString().padLeft(2, '0');
    final String ampm = t.hour < 12 ? 'AM' : 'PM';
    return '$day, ${t.day} $month · $h:$m $ampm';
  }

  String _dayLabel(DateTime date, DateTime localNow) {
    if (date.year == localNow.year &&
        date.month == localNow.month &&
        date.day == localNow.day) {
      return 'Today';
    }
    return _weekdays[date.weekday - 1];
  }

  String _uvLevel(double uv) {
    if (uv < 3) return 'Low';
    if (uv < 6) return 'Moderate';
    if (uv < 8) return 'High';
    if (uv < 11) return 'Very high';
    return 'Extreme';
  }
}

/// One slot in the Next 24 Hours strip (v4.14.3): an hourly card
/// ([isSunrise] null) or a sunrise / sunset card.
class _StripSlot {
  // Not const: `h.time` is not a constant expression.
  _StripSlot.hour(HourlyWeather h) : hour = h, time = h.time, isSunrise = null;

  _StripSlot.sun(this.time, this.isSunrise) : hour = null;

  final HourlyWeather? hour;
  final DateTime time;

  /// Null = hourly card, true = sunrise, false = sunset.
  final bool? isSunrise;
}

/// Sunrise / sunset SVG (v4.14.4, assets/icons/ sunrise.svg +
/// sunset.svg — official Meteocons) with the same never-crash
/// fallback as [WeatherConditionIcon]: a flat Material icon while
/// the SVG loads, so a fresh pull without the SVGs still runs.
class _SunEventIcon extends StatelessWidget {
  const _SunEventIcon({
    required this.isSunrise,
    required this.size,
    required this.color,
  });

  final bool isSunrise;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: SvgPicture.asset(
        isSunrise ? 'assets/icons/sunrise.svg' : 'assets/icons/sunset.svg',
        width: size,
        height: size,
        fit: BoxFit.contain,
        placeholderBuilder: (context) => Icon(
          isSunrise ? Icons.wb_twilight_outlined : Icons.nights_stay_outlined,
          color: color,
          size: size,
        ),
        errorBuilder: (context, _, _) => Icon(
          isSunrise ? Icons.wb_twilight_outlined : Icons.nights_stay_outlined,
          color: color,
          size: size,
        ),
      ),
    );
  }
}

/// Gradient temperature-range bar for one forecast day: the
/// whole week's min→max span is the track, and the day's own
/// min→max is the coloured segment inside it.
class _TempRangeBar extends StatelessWidget {
  const _TempRangeBar({
    required this.min,
    required this.max,
    required this.weekMin,
    required this.weekMax,
    this.theme,
  });

  final double min;
  final double max;
  final double weekMin;
  final double weekMax;

  /// Scene theme (v1.12.1) — track ink follows the scene.
  final MoodTheme? theme;

  @override
  Widget build(BuildContext context) {
    final double span = (weekMax - weekMin).abs() < 0.01
        ? 1
        : weekMax - weekMin;
    final double left = ((min - weekMin) / span).clamp(0.0, 1.0);
    final double width = ((max - min) / span).clamp(0.06, 1.0 - left);
    return LayoutBuilder(
      builder: (context, constraints) {
        final double w = constraints.maxWidth;
        return Container(
          height: 6,
          decoration: BoxDecoration(
            // v1.12.1 — white track vanished on light glass.
            color: theme == null
                ? Colors.white.withValues(alpha: 0.25)
                : (theme!.isDarkScene
                      ? Colors.white.withValues(alpha: 0.35)
                      : theme!.textPrimary.withValues(alpha: 0.35)),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Stack(
            children: [
              Positioned(
                left: left * w,
                width: width * w,
                top: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: <Color>[
                        Color(0xFF60A5FA),
                        Color(0xFF34D399),
                        Color(0xFFFBBF24),
                        Color(0xFFF97316),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Thin level bar with a marker (UV index tile).
class _LevelBar extends StatelessWidget {
  const _LevelBar({required this.value, required this.gradient});

  /// 0..1 position of the marker.
  final double value;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final double v = value.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final double w = constraints.maxWidth;
        return SizedBox(
          // v4.14.1: 6 (was 8) — part of the UV-tile overflow fix.
          height: 6,
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  gradient: gradient,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Positioned(
                left: (v * w - 2).clamp(0.0, w - 4),
                top: 0,
                child: Container(
                  width: 4,
                  height: 6,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(color: Color(0x66000000), blurRadius: 2),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Sunrise → sunset arc with a sun dot at the current progress.
class _SunArc extends StatelessWidget {
  const _SunArc({
    required this.sunrise,
    required this.sunset,
    required this.now,
    required this.theme,
  });

  final DateTime? sunrise;
  final DateTime? sunset;
  final DateTime now;
  final MoodTheme theme;

  @override
  Widget build(BuildContext context) {
    double? progress;
    if (sunrise != null && sunset != null) {
      final int total = sunset!.difference(sunrise!).inMinutes;
      if (total > 0) {
        progress = (now.difference(sunrise!).inMinutes / total).clamp(0.0, 1.0);
      }
    }
    final Color ink = theme.textPrimary;
    final Color inkSoft = theme.textSecondary;
    return Column(
      children: [
        SizedBox(
          // v4.14.1: 34 (was 44) — the arc + both times overflowed the
          // tile by 5.8px; 10px shorter arc fixes it with margin.
          height: 34,
          width: double.infinity,
          child: CustomPaint(
            painter: _SunArcPainter(
              progress: progress,
              // v1.12.1 — scene-aware track ink + darker gold
              // ring around the sun dot on light scenes.
              color: theme.isDarkScene ? Colors.white : ink,
              lightScene: !theme.isDarkScene,
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  sunrise == null ? '—' : _hhmm(sunrise!),
                  maxLines: 1,
                  softWrap: false,
                  style: AppFonts.jakarta(color: inkSoft, fontSize: 11),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  sunset == null ? '—' : _hhmm(sunset!),
                  maxLines: 1,
                  softWrap: false,
                  style: AppFonts.jakarta(color: inkSoft, fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _hhmm(DateTime t) {
    final int h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final String m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }
}

class _SunArcPainter extends CustomPainter {
  _SunArcPainter({
    required this.progress,
    required this.color,
    this.lightScene = false,
  });

  /// 0..1 along the arc, or null when the sun times are unknown
  /// (arc only, no dot).
  final double? progress;
  final Color color;

  /// Light scene (v1.12.1): the gold dot gets a darker ring so
  /// it survives bright glass.
  final bool lightScene;

  /// Pre-allocated (v1.9.1): no Paint() allocation in paint().
  final Paint _trackPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
  final Paint _glowPaint = Paint()
    ..color = const Color(0xFFFFC46B).withValues(alpha: 0.35);
  final Paint _dotPaint = Paint()..color = const Color(0xFFFFC46B);
  final Paint _dotRingPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = const Color(0xFF8A5A00);

  @override
  void paint(Canvas canvas, Size size) {
    final double r = math.min(size.width / 2 - 6, size.height - 6);
    final Offset center = Offset(size.width / 2, size.height - 2);
    _trackPaint.color = color.withValues(alpha: 0.35);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      math.pi,
      math.pi,
      false,
      _trackPaint,
    );
    if (progress != null) {
      final double theta = math.pi * (1 - progress!);
      final Offset pos =
          center + Offset(math.cos(theta) * r, -math.sin(theta) * r);
      canvas.drawCircle(pos, 9, _glowPaint);
      canvas.drawCircle(pos, 4.5, _dotPaint);
      if (lightScene) canvas.drawCircle(pos, 4.5, _dotRingPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SunArcPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.lightScene != lightScene;
}
