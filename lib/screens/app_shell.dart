import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/mood_quotes.dart';
import '../models/mood.dart';
import '../services/auth_service.dart';
import '../services/cloud_mood_log_service.dart';
import '../services/mood_log_service.dart';
import '../services/user_profile_service.dart';
import '../services/weather_api_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/city_search_sheet.dart';
import '../widgets/glass_card.dart';
import '../widgets/live_atmosphere_background.dart';
import '../widgets/scroll_activity.dart';
import 'auth_screen.dart';
import 'home_screen.dart';
import 'log_screen.dart';
import 'weather_screen.dart';

/// App shell (v2) — the real app frame.
///
/// Owns all shared state (selected mood, live weather + forecast,
/// mood log, user profile, audio) and renders the top app bar
/// ("Mood Weather" + music play/pause + settings) and the bottom
/// navigation (Home, Weather, Log, Report, Settings). Each tab is
/// its own page; the liquid background morphs with the mood across
/// all of them. The home page is the mockup-faithful screen; Log
/// and Report are the full Phase 5 views; Settings edits the
/// profile; Weather (v4.14) is the live-weather page.
///
/// v3.1: the bottom nav's selected item is tinted with the active
/// mood's accent colour, so the navigation visibly belongs to the
/// current mood.
///
/// v4.14: the Weather tab has its OWN mood ([_weatherMood]) mapped
/// from the selected city's live condition. It is mirrored only
/// into the background + nav chrome while tab 1 is active — the
/// Home mood ([_selected]) is never written by the Weather tab.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.weatherService,
    this.moodLogService,
    this.profileService,
    this.authService,
    this.cloudLogService,
  });

  /// Injectable for tests — production leaves it null and the state
  /// creates a real [WeatherService].
  final WeatherService? weatherService;

  /// Injectable for tests — production passes the Hive-backed log
  /// service opened in [main]. Null means the log/report show the
  /// honest unavailable state.
  final MoodLogService? moodLogService;

  /// Injectable for tests — production passes the Hive-backed
  /// profile service opened in [main].
  final UserProfileService? profileService;

  /// Injectable for tests — production passes the [AuthService]
  /// built in [main]. Null in older tests: the shell runs in guest
  /// mode and the Settings account card reports sign-in as
  /// unavailable.
  final AuthService? authService;

  /// Injectable for tests — production passes the cloud log service
  /// built in [main]. Null means mood logs stay local only.
  final CloudMoodLogService? cloudLogService;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  Mood _selected = Mood.khush;

  /// v1.3.0 — the quote is picked at random: a fresh random quote
  /// on every app open (the field initialiser draws from the
  /// default Khush list) and on every mood tap (see [_selectMood]).
  /// [_nextQuote] always draws a different index, so the same
  /// quote is never shown twice in a row.
  final Random _random = Random();
  int _quoteIndex = Random().nextInt(moodQuotes[Mood.khush]!.length);
  int _tab = 0;

  /// The Weather tab's OWN background mood (v4.14), mapped from
  /// the selected city's live condition by WeatherScreen. It is
  /// mirrored ONLY into the background + nav chrome while tab 1
  /// is active, and (v4.14.3) into the ambient soundscape while
  /// tab 1 is active. It is a separate field on purpose: the
  /// Weather tab must NEVER write [_selected], so switching
  /// cities or weather conditions can never change the Home mood.
  Mood _weatherMood = Mood.purSukoon;

  /// Live-weather client for the Weather tab (v4.14): keyed
  /// provider with automatic Open-Meteo fallback. Created once
  /// here so the tab keeps its own service instance.
  late final WeatherApiService _weatherApiService;

  late final WeatherService _weatherService;
  WeatherSnapshot? _snapshot;
  bool _loadingWeather = true;
  bool _weatherError = false;

  /// City picked from the search sheet, or null for the device-location
  /// flow (which itself falls back to Kharian).
  CityResult? _selectedCity;

  /// Live city override for the Weather tab (v1.0.0 — Settings):
  /// set whenever a city is picked anywhere, so the Weather tab
  /// reloads for it at once instead of waiting for next launch.
  final ValueNotifier<CityResult?> _weatherCityOverride =
      ValueNotifier<CityResult?>(null);

  /// 7-day forecast for the current city. Null until loaded; stays
  /// null when the forecast cannot be fetched (the strip hides).
  List<ForecastDay>? _forecast;

  /// Daily mood log. Null until the Hive box is open; stays null
  /// with [_logUnavailable] set when storage cannot be opened.
  MoodLogService? _logService;
  List<MoodLogDay>? _logDays;
  bool _logUnavailable = false;

  /// Temperature unit (v1.0.0 — Settings). Owned by the shell so
  /// the Weather tab and the Home weather pill convert together
  /// the moment the Settings toggle moves.
  TemperatureUnit _tempUnit = TemperatureUnit.celsius;

  /// v1.11.0 — Log tab key, so a daily-reminder notification tap
  /// can open the entry sheet directly.
  final GlobalKey<LogScreenState> _logKey = GlobalKey<LogScreenState>();

  /// v1.9.0 — hold-to-admire: true while the user press-and-
  /// holds the eye button. The AppBar (with the audio pill),
  /// the bottom nav and Home's foreground (except the centre
  /// orb) fade out over 250 ms; releasing restores everything.
  bool _admire = false;

  /// v1.9.0 — hold-to-admire hint pill: fades in after 10 s on
  /// Home (once per session, never during the tour), fades out
  /// after 4 s or the moment the user tries the hold. Once the
  /// hold has been used successfully the profile flag stops it
  /// for good, across sessions.
  bool _hintVisible = false;
  bool _hintShownThisSession = false;
  Timer? _hintTimer;
  Timer? _hintHideTimer;

  /// Auth state subscription (v4.6). Rebuilds the shell (and the
  /// Settings account card) on sign-in / sign-out, pulls the cloud
  /// log down on sign-in, and opens the "set a new password" screen
  /// when a password-reset link is opened.
  StreamSubscription<AuthStateEvent>? _authSubscription;

  /// Which auth form is shown as a full-screen overlay, or null
  /// when none is open. Set from Settings ("Sign in / Create
  /// account") or by a password-recovery deep link.
  AuthMode? _authOverlayMode;

  @override
  void initState() {
    super.initState();
    _authSubscription = widget.authService?.authStateChanges.listen(
      _handleAuthEvent,
    );

    _weatherService = widget.weatherService ?? WeatherService();
    _weatherApiService = WeatherApiService(
      profileService: widget.profileService,
    );
    _tempUnit = TemperatureUnit.celsius;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeScheduleHint();
    });
    // Onboarding city wins when one was saved; otherwise the
    // device-location flow (which itself falls back to Kharian).
    final String profileCity = widget.profileService?.cityName ?? '';
    if (profileCity.isNotEmpty &&
        widget.profileService?.cityLatitude != null &&
        widget.profileService?.cityLongitude != null) {
      _loadProfileCity();
    } else {
      _loadWeather();
    }
    _logService = widget.moodLogService;
    if (_logService != null) {
      _refreshLog();
    } else {
      _logUnavailable = true;
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _hintTimer?.cancel();
    _hintHideTimer?.cancel();
    // _setupTimer?.cancel();
    _weatherCityOverride.dispose();
    // _wallpaperSync.dispose();
    super.dispose();
  }

  /// Reacts to auth state changes (v4.6).
  void _handleAuthEvent(AuthStateEvent event) {
    if (!mounted) return;
    switch (event) {
      case AuthStateEvent.signedIn:
        // Pull the user's cloud mood history into the local log
        // (only fills days with no local entry), then refresh.
        _syncCloudLogDown();
        setState(() {});
      case AuthStateEvent.signedOut:
        setState(() {});
      case AuthStateEvent.passwordRecovery:
        // A reset link was opened: a recovery session is active.
        // Show the "set a new password" screen over everything.
        setState(() => _authOverlayMode = AuthMode.setNewPassword);
    }
  }

  /// Fire-and-forget cloud pull after sign-in. A failure is
  /// silent — the local log is the source of truth and the next
  /// sign-in retries it.
  Future<void> _syncCloudLogDown() async {
    final AuthService? auth = widget.authService;
    final CloudMoodLogService? cloud = widget.cloudLogService;
    final MoodLogService? local = _logService;
    final String? userId = auth?.currentUser?.id;
    if (auth == null || cloud == null || local == null || userId == null) {
      return;
    }
    try {
      await cloud.syncDown(local, userId);
    } catch (_) {
      // Local log stays as it is.
    }
    if (!mounted) return;
    _refreshLog();
  }

  /// Fire-and-forget cloud save after a mood pick. A failure never
  /// blocks the mood change or the local log.
  Future<void> _saveMoodToCloud(Mood mood) async {
    final AuthService? auth = widget.authService;
    final CloudMoodLogService? cloud = widget.cloudLogService;
    final String? userId = auth?.currentUser?.id;
    if (auth == null || cloud == null || userId == null) return;
    try {
      await cloud.saveMood(userId: userId, mood: mood);
    } catch (_) {
      // The local log already has it; the next pick retries.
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

    // v1.5.0 — one medium pulse per mood-orb tap: this is the
    // single guarded place (after the same-mood guard), so it
    // fires exactly once per real mood change.
    unawaited(HapticFeedback.mediumImpact());

    // v1.8.0 — the Venom shader takeover is GONE (his order: it
    // stuttered badly, worst on the first Khush → Udaas switch).
    // The mood change itself is instant state; the SCENE blends
    // smoothly underneath via LiveAtmosphereBackground's built-in
    // 600 ms easeInOut crossfade + mesh colour morph, in step
    // with the 600 ms ambient audio crossfade. No screen
    // capture, no shader compile on tap, no sudden change.
    setState(() {
      _selected = mood;
      // v1.3.0 — fresh random quote for the new mood (never the
      // same first quote twice in a row across taps).
      _quoteIndex = _random.nextInt(moodQuotes[mood]!.length);
    });

    // Log the pick for today — v1.1: one auto entry per calendar
    // day (id `auto-yyyy-MM-dd`), with the exact timestamp and the
    // live weather snapshot when one is live. A later tap the same
    // day updates that auto entry (mood + timestamp + fresh
    // weather) and keeps any intensity / tags / note the user
    // added by editing it. A storage failure never blocks the
    // mood change itself.
    try {
      await _logService?.logAutoMood(mood, snapshot: _snapshot);
    } catch (_) {
      // The log and report simply keep showing the last loaded days.
    }
    // Signed in: the same pick also goes to the cloud (v4.6).
    // Fire-and-forget — a cloud failure never blocks anything.
    unawaited(_saveMoodToCloud(mood));
    if (!mounted) return;
    _refreshLog();
  }

  /// Tab-aware ambient bed (v4.14.3) — the shell owns the ONE
  /// ambient player, so the tabs never fight over it:
  /// - On the Weather tab (1) the bed follows the city's live
  ///   weather mood ([_weatherMood]): rain + thunder for Udaas,
  ///   birds for a clear Khush day, crickets for a clear Thaka
  ///   night, wind for foggy Pareshan, storm for Ghussa heat /
  ///   severe weather, breeze for partly-cloudy Pur-Sukoon.
  ///   The rain loop + the lightning-synced thunder clap come
  ///   free: the Udaas scene already fires [playThunder] on each
  ///   bolt (see [LiveAtmosphereBackground.onLightningStrike]).
  /// - On every other tab it follows the Home mood ([_selected]),
  ///   so leaving the Weather tab restores the Home ambient.
  /// Mute is honoured inside the service: [setMood] is a no-op
  /// while muted (it still records the mood, so unmuting plays
  /// the active tab's loop). The music / Tilawat player is
  /// untouched.
  /// Bottom-nav tap (v4.14.3): switching tabs re-points the
  /// ambient bed at the new tab's mood.
  void _selectTab(int index) {
    if (index == _tab) return;
    // v1.5.0 — one light pulse per tab switch.
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _tab = index;
      // v1.9.0 — admire mode is Home-only; never carry a hidden
      // UI into another tab.
      _admire = false;
      if (index != 0) _hintVisible = false;
    });
    // v1.9.0 — the hint pill counts 10 s ON Home: leaving
    // cancels the countdown, returning restarts it (until it
    // has shown once this session or the hold was used).
    if (index == 0) {
      _maybeScheduleHint();
    } else {
      _hintTimer?.cancel();
    }
  }

  // ---------------------------------------------------------------
  // v1.9.0 — hold-to-admire + hint pill (basic: hold anywhere).
  // ---------------------------------------------------------------

  /// Press-and-hold on Home started: fade every
  /// foreground element out (AppBar + bottom nav
  /// here, Home's own UI in HomeScreen) leaving the scene and
  /// the centre orb. A successful hold also retires the hint
  /// pill for good.
  void _onAdmireStart() {
    if (_admire) return;
    unawaited(HapticFeedback.lightImpact());
    _hintTimer?.cancel();
    _hintHideTimer?.cancel();
    final UserProfileService? profile = widget.profileService;
    if (profile != null && !profile.holdHintDone) {
      unawaited(profile.setHoldHintDone());
    }
    if (mounted) {
      setState(() {
        _admire = true;
        _hintVisible = false;
      });
    }
  }

  /// Finger released (or the gesture was cancelled): all UI
  /// fades back in over 250 ms.
  void _onAdmireEnd() {
    if (!_admire) return;
    if (mounted) setState(() => _admire = false);
    // _scheduleFirstRunSetup(delay: const Duration(milliseconds: 350));
  }

  /// Starts the 10-second hint countdown when every condition
  /// holds: on Home, no tour running, setup resolved, hint not
  /// yet shown this session, and the hold never used before
  /// (persisted).
  void _maybeScheduleHint() {
    final UserProfileService? profile = widget.profileService;
    if (profile == null ||
        profile.holdHintDone ||
        _hintShownThisSession ||
        _tab != 0 ||
        _admire) {
      // hint gate above (was also `_tourStep != null ||
      // !_setupResolvedThisSession || _setupSheetOpen`).
      return;
    }
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted || _tab != 0 || _admire || _hintShownThisSession) {
        return;
      }
      _hintShownThisSession = true;
      setState(() => _hintVisible = true);
      _hintHideTimer?.cancel();
      _hintHideTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _hintVisible = false);
      });
    });
  }

  /// v1.3.0 — tap the quote card: draw a random quote that is
  /// never the one showing now (no immediate repeats).
  void _nextQuote() {
    // v1.5.0 — one light pulse per quote tap.
    unawaited(HapticFeedback.lightImpact());
    final quotes = moodQuotes[_selected]!;
    int next = _quoteIndex;
    while (quotes.length > 1 && next == _quoteIndex) {
      next = _random.nextInt(quotes.length);
    }
    setState(() {
      _quoteIndex = next;
    });
  }

  /// Device-location flow: live city when location is granted, else
  /// the default city Kharian. Never shows fake live data. The
  /// forecast loads separately — a forecast failure hides the strip
  /// only and never wipes out the live snapshot.
  Future<void> _loadWeather() async {
    setState(() {
      _selectedCity = null;
      _loadingWeather = true;
      _weatherError = false;
    });
    try {
      final WeatherSnapshot snapshot = await _weatherService.currentWeather();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loadingWeather = false;
      });
      // //       // v1.6.0 — fresh sky: store it + re-compose the reminder.
      // //       unawaited(_onLiveWeather(snapshot));
      await _loadForecastCurrent();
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
    // v1.0.0 — the Weather tab follows this pick at once.
    _weatherCityOverride.value = city;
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
      // v1.6.0 — fresh sky: store it + re-compose the reminder.
      // unawaited(_onLiveWeather(snapshot));
      await _loadForecastFor(city.latitude, city.longitude);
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

  /// Loads the 7-day forecast for the device position / default
  /// city. A failure only leaves [_forecast] null (the strip hides).
  Future<void> _loadForecastCurrent() async {
    try {
      final List<ForecastDay> forecast = await _weatherService
          .forecastForCurrent();
      if (!mounted) return;
      setState(() => _forecast = forecast);
    } catch (_) {
      // Forecast is a nice-to-have; the strip hides.
    }
  }

  /// Loads the 7-day forecast for explicit coordinates. A failure
  /// only leaves [_forecast] null (the strip hides).
  Future<void> _loadForecastFor(double latitude, double longitude) async {
    try {
      final List<ForecastDay> forecast = await _weatherService.dailyForecast(
        latitude,
        longitude,
      );
      if (!mounted) return;
      setState(() => _forecast = forecast);
    } catch (_) {
      // Forecast is a nice-to-have; the strip hides.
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

  /// Loads weather + forecast for the profile's onboarding city (or
  /// the device location when no city was saved). Used once at start
  /// when a profile city exists.
  Future<void> _loadProfileCity() async {
    final profile = widget.profileService;
    final String cityName = profile?.cityName ?? '';
    final double? lat = profile?.cityLatitude;
    final double? lng = profile?.cityLongitude;
    if (cityName.isEmpty || lat == null || lng == null) {
      await _loadWeather();
      return;
    }
    await _loadWeatherForCity(
      CityResult(
        name: cityName,
        admin1: '',
        country: 'Pakistan',
        latitude: lat,
        longitude: lng,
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

  /// Opens the live preview sheet for the mood card (v1.4.0):
  /// the user sees the exact card, then taps Share Image or
  /// Save to Gallery. The card shows the ACTIVE quote and the
  /// live weather pill only for a real live snapshot.
  void _openCitySearch() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CitySearchSheet(
        service: _weatherService,
        onCitySelected: (CityResult city) => _loadWeatherForCity(city),
        onUseMyLocation: _loadWeather,
        onUseDefault: _loadDefaultCity,
      ),
    );
  }

  /// Sign out (v1.16.0): the Settings page is commented out, so
  /// sign-out lives on the app-bar corner icon. Same flow as the
  /// old Settings sign-out: confirmation dialog, then sign out
  /// to guest in-app — the login gate is NOT re-shown. The icon
  /// is only shown when signed in with an account (hidden for
  /// guests); the shell rebuilds on the signedOut auth event, so
  /// the icon disappears by itself.
  Future<void> _confirmSignOut() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1B1F32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          'Sign out?',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.jakarta(
            color: const Color(0xFFF5F7FA),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Your moods stay saved on this device. Cloud sync pauses '
          'until you sign in again.',
          style: AppFonts.jakarta(
            color: const Color(0xFF9AA3B8),
            fontSize: 14,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(
              'Cancel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Color(0xFF9AA3B8)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Sign out',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Color(0xFFFF8A80)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.authService?.signOut();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Signed out — you are browsing as a guest.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = MoodTheme.byMood[_selected]!;
    final MoodQuote quote = moodQuotes[_selected]![_quoteIndex];
    // Basic version: greeting WITHOUT the user's name.
    final String greeting = UserProfileService.greetingFor(DateTime.now(), '');

    // v1.0.0 — the Settings tab (4) is visually independent: it
    // paints its OWN calm twilight-slate background and never the
    // mood / weather scene. The chrome (nav + app bar) follows
    // the deep Thaka Hua theme there, so white text stays crisp
    // over the dark Settings background. The AppBar stays
    // home-themed: it sits over the home background on every tab
    // except Weather, and on Weather it sits over the weather
    // background — the header text colour works on both because
    // it adapts per scene (dark ink on light scenes, luminous
    // white on dark ones).
    final MoodTheme chromeTheme = _tab == 1
        ? MoodTheme.byMood[_weatherMood]!
        : theme;
    final MoodTheme appBarTheme = theme;

    // The scaffold is built once, then wrapped: the mood/weather
    // atmosphere everywhere except Settings, a plain dark base
    // under Settings (the screen paints its own gradient on top,
    // and its top colour matches this base so the seam is
    // invisible under the transparent app bar).
    final Widget scaffold = Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      // v1.9.0 — hold-to-admire fades the whole header
      // (title, mute, settings, audio pill) out over
      // 250 ms and stops it taking touches while hidden.
      // PreferredSize keeps the exact AppBar height
      // (toolbar + 54 px pill bar on Home/Weather), so
      // layout never shifts.
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(kToolbarHeight),
        child: IgnorePointer(
          ignoring: _admire,
          child: AnimatedOpacity(
            opacity: _admire ? 0.0 : 1.0,
            duration: const Duration(milliseconds: 250),
            child: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              centerTitle: true,
              title: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Mood Weather',
                  maxLines: 1,
                  softWrap: false,
                  style: AppFonts.jakarta(
                    color: appBarTheme.headerTextColor,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    // v4.9 — a subtle drop shadow keeps the header
                    // crisp over the richer Khush dawn sky (and
                    // the dark-topped Udaas / Thaka / Ghussa
                    // scenes); on the light scenes it is
                    // invisible under the dark ink.
                    shadows: const <Shadow>[
                      Shadow(
                        color: Color(0x40000000),
                        blurRadius: 6,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                // v1.16.0 — sign-out corner icon (same slot/style as
                // the old Settings gear); hidden for guests.
                if (widget.authService?.isSignedIn ?? false)
                  IconButton(
                    icon: Icon(
                      Icons.logout,
                      color: appBarTheme.headerTextColor,
                    ),
                    tooltip: 'Sign out',
                    onPressed: _confirmSignOut,
                  ),
              ],
              // v1.2.0 — the header audio pill (live equalizer,
              // track name, play/pause, Sounds & Tilawat button)
              // sits under the title row on the Home and Weather
              // tabs only. It replaces the old standalone music
              // button; the mute toggle + settings icon stay.
            ),
          ),
        ),
      ),
      // v1.8.0 perf: TickerMode pauses every animation
      // ticker on hidden tabs (orb floats, eq bars,
      // chart/skeleton animations) — only the visible
      // tab burns GPU/CPU. State is preserved exactly
      // as IndexedStack already kept it.
      body: IndexedStack(
        index: _tab,
        children:
            <Widget>[
              HomeScreen(
                selected: _selected,
                theme: theme,
                greeting: greeting,
                quote: quote,
                snapshot: _snapshot,
                loadingWeather: _loadingWeather,
                weatherError: _weatherError,
                forecast: _forecast,
                logDays: _logDays,
                logUnavailable: _logUnavailable,
                onSelectMood: _selectMood,
                onNextQuote: _nextQuote,
                onReloadWeather: _reloadWeather,
                onOpenCitySearch: _openCitySearch,
                temperatureUnit: _tempUnit,
                // v1.9.0 — hold-to-admire (basic: hold anywhere).
                admireMode: _admire,
                onAdmireStart: _onAdmireStart,
                onAdmireEnd: _onAdmireEnd,
              ),
              // v4.14 — Weather tab. Its OWN mood mirror lives
              // in [_weatherMood]; the callback only ever
              // writes that field, never [_selected] (the
              // Home mood). The screen paints its own
              // theme from the same mood, so glass and text
              // always match the background behind them.
              WeatherScreen(
                apiService: _weatherApiService,
                profileService: widget.profileService,
                temperatureUnit: _tempUnit,
                cityOverride: _weatherCityOverride,
                onWeatherMoodChanged: (Mood mood) {
                  if (mounted) setState(() => _weatherMood = mood);
                },
              ),
              LogScreen(
                // v1.11.0 — reminder tap opens the entry sheet.
                key: _logKey,
                logService: _logService,
                logUnavailable: _logUnavailable,
                accent: theme.accent,
                theme: theme,
                temperatureUnit: _tempUnit,
                snapshot: _snapshot,
                onLogChanged: (Mood? loggedMood) {
                  _refreshLog();
                  //                   _syncHomeWidget(moodOverride: loggedMood);
                },
                // v1.10.3 — duck the ambient bed under voice-note
                // playback, restore it after (like Music/Tilawat).
              ),
            ].asMap().entries.map((entry) {
              return TickerMode(enabled: _tab == entry.key, child: entry.value);
            }).toList(),
      ),
      // v1.9.0 — hold-to-admire fades the nav out with
      // the rest of the foreground; the key is the tour
      // steps 3–4 spotlight measurement (five equal
      // item fifths of this bar's rect).
      bottomNavigationBar: IgnorePointer(
        ignoring: _admire,
        child: AnimatedOpacity(
          opacity: _admire ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 250),
          child: _BottomNav(
            // key: _tourNavKey,
            currentIndex: _tab,
            onTap: _selectTab,
            accent: chromeTheme.accent,
            theme: chromeTheme,
          ),
        ),
      ),
    );

    // v1.13.0: publish scroll activity so ambient/orb/EQ
    // animations pause the instant scrolling starts.
    return ScrollActivityListener(
      child: Stack(
        children: [
          // v1.8.0 — no Venom overlay and no capture boundary: the
          // scene crossfades inside LiveAtmosphereBackground
          // (600 ms easeInOut) when the mood changes.
          LiveAtmosphereBackground(
            mood: _tab == 1 ? _weatherMood : _selected,
            theme: chromeTheme,
            // v4.12 — the thunder clap fires at the exact
            // moment an Udaas lightning flash starts, so
            // the thunder lands in perfect sync with the
            // bolt.
            child: scaffold,
          ),
          // v1.9.0 — hold-to-admire hint pill: fades in after
          // 10 s on Home (once per session, never during the
          // tour, never again once the hold has been used),
          // fades out after 4 s or when the hold starts. Purely
          // decorative — it never takes touches.
          if (_tab == 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 84,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _hintVisible && !_admire ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 400),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      // v1.11.1 — transparent Material: sibling of
                      // the Scaffold in this Stack, so the pill
                      // Text needs a Material ancestor or debug
                      // builds underline it yellow (same fix as
                      // the tour tooltip).
                      child: Material(
                        type: MaterialType.transparency,
                        child: GlassCard(
                          frosted: false,
                          accent: theme.accent,
                          theme: theme,
                          borderRadius: 999,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9,
                          ),
                          child: Text(
                            '✨ Press & hold to view full atmosphere',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.jakarta(
                              color: theme.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // Auth overlay (v4.6): sign in / sign up / forgot password,
          // or "set a new password" after a reset link is opened.
          // Covers the whole screen, including the app bar and nav.
          if (_authOverlayMode != null && widget.authService != null)
            Positioned.fill(
              child: AuthScreen(
                authService: widget.authService!,
                initialMode: _authOverlayMode!,
                onClose: () {
                  setState(() => _authOverlayMode = null);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.currentIndex,
    required this.onTap,
    required this.accent,
    required this.theme,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Active mood's accent colour (v3.1) — selected item tint.
  final Color accent;

  /// Active mood's theme (v4) — bar glass + unselected labels.
  final MoodTheme theme;

  @override
  Widget build(BuildContext context) {
    // v1.13.0 faux glass: boosted translucent gradient instead
    // of a live backdrop blur over the animated scene.
    final Color navBase = theme.navFill;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            navBase.withValues(alpha: (navBase.a + 0.16).clamp(0.0, 0.94)),
            navBase.withValues(alpha: (navBase.a + 0.08).clamp(0.0, 0.94)),
          ],
        ),
        border: Border(
          top: BorderSide(
            // v4.4 — the nav's own border: Thaka Hua gets the
            // 1px crisp white 0.22 specular border over the
            // obsidian sky; the light scenes match the card
            // border (white 0.75), so nothing changes there.
            color: theme.navBorder,
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        bottom: true,
        minimum: const EdgeInsets.only(bottom: 4),
        // v1.14.0: custom equal-fifth row (same gradient,
        // border, icons, colours and 10.5 pt labels) so every
        // label can use Flexible + FittedBox(scaleDown) and can
        // never cut off or wrap on a 320 px phone. Equal
        // Expanded fifths keep the tour spotlight measurement
        // identical to the old BottomNavigationBar.
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              children: [
                for (final (
                      int index,
                      IconData icon,
                      IconData activeIcon,
                      String label,
                    )
                    in const <(int, IconData, IconData, String)>[
                      (0, Icons.home_outlined, Icons.home, 'Home'),
                      (1, Icons.cloud_outlined, Icons.cloud, 'Weather'),
                      (
                        2,
                        Icons.calendar_month_outlined,
                        Icons.calendar_month,
                        'Log & Report',
                      ),
                      // (4, Icons.settings_outlined, Icons.settings, 'Settings'),
                    ])
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: index == currentIndex,
                      label: label,
                      child: InkWell(
                        onTap: () => onTap(index),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 6,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                index == currentIndex ? activeIcon : icon,
                                color: index == currentIndex
                                    ? accent
                                    : theme.textPrimary.withValues(alpha: 0.78),
                                size: 24,
                              ),
                              const SizedBox(height: 2),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: AppFonts.jakarta(
                                          color: index == currentIndex
                                              ? accent
                                              : theme.textPrimary.withValues(
                                                  alpha: 0.78,
                                                ),
                                          fontSize: 10.5,
                                          fontWeight: index == currentIndex
                                              ? FontWeight.w700
                                              : FontWeight.w400,
                                        ),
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
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
