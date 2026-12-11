import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/mood_quotes.dart';
import '../models/mood.dart';
import '../services/ambient_sound_service.dart';
import '../services/audio_coordinator.dart';
import '../services/audio_library.dart';
import '../services/audio_service.dart';
import '../services/auth_service.dart';
import '../services/cloud_mood_log_service.dart';
import '../services/mood_log_service.dart';
import '../services/reminder_service.dart';
import '../services/user_profile_service.dart';
import '../services/weather_api_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/audio_pill.dart';
import '../widgets/audio_studio_sheet.dart';
import '../widgets/city_search_sheet.dart';
import '../widgets/live_atmosphere_background.dart';
import '../widgets/share_card.dart';
import '../widgets/share_preview_sheet.dart';
import '../widgets/venom_transition_overlay.dart';
import 'auth_screen.dart';
import 'home_screen.dart';
import 'log_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';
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
    this.audioService,
    this.ambientSoundService,
    this.authService,
    this.cloudLogService,
    this.onResetOnboarding,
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

  /// Injectable for tests — production creates a real [AudioService].
  final AudioService? audioService;

  /// Injectable for tests — production creates a real
  /// [AmbientSoundService].
  final AmbientSoundService? ambientSoundService;

  /// Injectable for tests — production passes the [AuthService]
  /// built in [main]. Null in older tests: the shell runs in guest
  /// mode and the Settings account card reports sign-in as
  /// unavailable.
  final AuthService? authService;

  /// Injectable for tests — production passes the cloud log service
  /// built in [main]. Null means mood logs stay local only.
  final CloudMoodLogService? cloudLogService;

  /// Called when the user resets onboarding from Settings; the root
  /// shows the onboarding flow again.
  final VoidCallback? onResetOnboarding;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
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

  late final AudioService _audioService;

  /// Temperature unit (v1.0.0 — Settings). Owned by the shell so
  /// the Weather tab and the Home weather pill convert together
  /// the moment the Settings toggle moves.
  TemperatureUnit _tempUnit = TemperatureUnit.celsius;

  /// Ambient nature soundscapes (v4.10) — a second player,
  /// separate from the music, following the mood with a 600 ms
  /// cross-fade and its own persisted mute state.
  late final AmbientSoundService _ambientService;

  /// The ONE audio coordinator (v1.2.0): owns the interplay
  /// between the ambient bed and the Music/Tilawat player — strict
  /// manual-only music, fade-pause/resume of the bed under music,
  /// pill-pause stickiness, and the lifecycle stop-all /
  /// ambient-only resume. The shell, pill and sheet all talk to
  /// this; nobody drives the two players directly anymore.
  late final AudioCoordinator _coordinator;

  /// Venom liquid takeover transition state (v5).
  final GlobalKey _sceneCaptureKey = GlobalKey();
  late final AnimationController _venomController;
  late final CurvedAnimation _venomAnimation;
  ui.FragmentProgram? _venomProgram;
  ui.Image? _previousScene;
  Offset _venomOrigin = const Offset(0.5, 0.6);
  bool _venomActive = false;
  int _captureToken = 0;

  /// v1.5.0 — guided 4-7-8 breathing mode: the centre orb runs
  /// the breathing scale cycle (see [LiquidOrbHero]). Lives here
  /// because HomeScreen is stateless, like [_venomActive].
  /// Never auto-starts music/Tilawat and never touches the
  /// ambient bed.
  bool _breathing = false;

  /// Auto-exit timer for the Rescue card's "1-Min Breathing"
  /// (see [_startRescueBreathing]): ~1 minute, then breathing
  /// mode exits on its own. Null for a manual Breathe-pill
  /// launch, which runs open-ended until the user exits.
  Timer? _breathingTimer;

  /// v1.5.0 — moods whose Rescue card was dismissed this
  /// session (X or swipe): the card never reappears for that
  /// mood until the next app launch.
  final Set<Mood> _rescueDismissed = <Mood>{};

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
    _venomController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _venomAnimation = CurvedAnimation(
      parent: _venomController,
      curve: Curves.easeInOutCubic,
    );
    _venomController.addStatusListener(_handleVenomStatus);
    _initVenomShader();

    _authSubscription =
        widget.authService?.authStateChanges.listen(_handleAuthEvent);

    _weatherService = widget.weatherService ?? WeatherService();
    _weatherApiService = WeatherApiService(
      profileService: widget.profileService,
    );
    _audioService = widget.audioService ?? AudioService();
    _audioService.setChoice(
        widget.profileService?.audioChoice ?? AudioChoice.music);
    // Ambient soundscapes (v4.10): a second player, separate from
    // the music. It follows the mood from the first frame and
    // auto-starts once the app is open (unless muted — the mute
    // state persists in the user profile).
    _ambientService = widget.ambientSoundService ??
        AmbientSoundService(
          muted: widget.profileService?.ambientMuted ?? false,
          volume: widget.profileService?.ambientVolume ??
              AmbientSoundService.targetVolume,
        );
    _tempUnit =
        widget.profileService?.temperatureUnit ?? TemperatureUnit.celsius;
    _coordinator = AudioCoordinator(
      ambient: _ambientService,
      music: _audioService,
    );
    unawaited(_coordinator.setMood(_selected));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_coordinator.start());
    });
    WidgetsBinding.instance.addObserver(this);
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
    // v1.6.0 — weather-aware reminder: re-compose the daily
    // notification from the latest known weather on every launch
    // (it re-composes again below once fresh weather loads).
    unawaited(_rescheduleReminder());
  }

  Future<void> _initVenomShader() async {
    final ui.FragmentProgram? program =
        await VenomTransitionOverlay.loadProgram();
    if (!mounted) return;
    setState(() => _venomProgram = program);
  }

  void _handleVenomStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      if (!mounted) return;
      final ui.Image? doneImage = _previousScene;
      setState(() {
        _venomActive = false;
        _previousScene = null;
      });
      doneImage?.dispose();
    }
  }

  Offset _normalizeOrigin(Offset? globalTap) {
    if (globalTap == null) return const Offset(0.5, 0.6);
    final RenderObject? ro = _sceneCaptureKey.currentContext?.findRenderObject();
    if (ro is RenderBox &&
        ro.hasSize &&
        ro.size.width > 0 &&
        ro.size.height > 0) {
      final Offset local = ro.globalToLocal(globalTap);
      return Offset(
        (local.dx / ro.size.width).clamp(0.0, 1.0),
        (local.dy / ro.size.height).clamp(0.0, 1.0),
      );
    }
    return const Offset(0.5, 0.6);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _breathingTimer?.cancel();
    _weatherCityOverride.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _venomController.removeStatusListener(_handleVenomStatus);
    _venomAnimation.dispose();
    _venomController.dispose();
    _previousScene?.dispose();
    _previousScene = null;
    _coordinator.dispose();
    _audioService.dispose();
    _ambientService.dispose();
    super.dispose();
  }

  /// Lifecycle stop-all (v1.2.0): backgrounding stops ALL audio
  /// at once — ambient AND Music/Tilawat (the music player was the
  /// old gap: it kept playing after minimise). Returning restores
  /// ONLY the ambient (when unmuted and not pill-paused) —
  /// Music/Tilawat never auto-resumes.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        unawaited(_coordinator.pauseAllForBackground());
      case AppLifecycleState.resumed:
        unawaited(_coordinator.resumeAfterBackground());
    }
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

  Future<ui.Image?> _captureOldScreen(int token) async {
    final RenderObject? ro = _sceneCaptureKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.hasSize || ro.size.isEmpty) {
      return null;
    }
    final double dpr =
        (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0).clamp(1.0, 2.0);
    final bool isTestBinding = WidgetsBinding.instance.runtimeType
        .toString()
        .contains('TestWidgetsFlutterBinding');
    if (isTestBinding) {
      if (!ro.debugNeedsPaint) {
        try {
          return ro.toImageSync(pixelRatio: dpr);
        } catch (_) {
          return null;
        }
      }
      return null;
    }

    try {
      if (ro.debugNeedsPaint) {
        await SchedulerBinding.instance.endOfFrame;
        if (!mounted || token != _captureToken) return null;
      }
      if (!ro.debugNeedsPaint) {
        final ui.Image snapshot = await ro.toImage(pixelRatio: dpr);
        if (!mounted || token != _captureToken) {
          snapshot.dispose();
          return null;
        }
        return snapshot;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> _selectMood(Mood mood, [Offset? globalTap]) async {
    if (mood == _selected) return;

    // v1.5.0 — one medium pulse per mood-orb tap: this is the
    // single guarded place (after the same-mood guard), so it
    // fires exactly once per real mood change — and it is also
    // the Venom transition trigger.
    unawaited(HapticFeedback.mediumImpact());

    final int token = ++_captureToken;
    final Offset origin = _normalizeOrigin(globalTap);
    final ui.Image? captured = await _captureOldScreen(token);
    if (!mounted || token != _captureToken) return;

    final ui.Image? staleSnapshot = _previousScene;

    _venomController.stop();
    setState(() {
      _selected = mood;
      // v1.3.0 — fresh random quote for the new mood (never the
      // same first quote twice in a row across taps).
      _quoteIndex = _random.nextInt(moodQuotes[mood]!.length);
      _venomOrigin = origin;
      _previousScene = captured;
      _venomActive = true;
    });
    staleSnapshot?.dispose();
    _venomController.forward(from: 0.0);

    // Follow the mood with audio (v1.2.0 — via the coordinator):
    // the ambient bed cross-fades to the new loop (a no-op when
    // muted or pill-paused), and the music switches track only
    // when it is mood-following (an explicit Audio Studio pick
    // stays across mood changes).
    await _coordinator.setMood(mood);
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
  void _applyAmbientForTab() {
    unawaited(_coordinator.setTabMood(
        _tab == 1 ? _weatherMood : _selected));
  }

  /// Bottom-nav tap (v4.14.3): switching tabs re-points the
  /// ambient bed at the new tab's mood.
  void _selectTab(int index) {
    if (index == _tab) return;
    // v1.5.0 — one light pulse per tab switch.
    unawaited(HapticFeedback.lightImpact());
    setState(() => _tab = index);
    _applyAmbientForTab();
  }

  /// v1.5.0 — guided 4-7-8 breathing mode.
  ///
  /// Manual launch (Breathe pill / orb long-press) runs
  /// open-ended; the Rescue card's "1-Min Breathing" passes
  /// [oneMinute] and auto-exits after ~60 s (≈ 3 cycles).
  /// Breathing never starts music/Tilawat and never touches the
  /// ambient bed — it is a widget-level orb scale only.
  void _startBreathing({bool oneMinute = false}) {
    _breathingTimer?.cancel();
    _breathingTimer = null;
    if (oneMinute) {
      _breathingTimer = Timer(const Duration(seconds: 60), () {
        if (mounted && _breathing) _exitBreathing();
      });
    }
    if (!_breathing && mounted) setState(() => _breathing = true);
  }

  void _exitBreathing() {
    _breathingTimer?.cancel();
    _breathingTimer = null;
    if (_breathing && mounted) setState(() => _breathing = false);
  }

  void _toggleBreathing() {
    if (_breathing) {
      _exitBreathing();
    } else {
      _startBreathing();
    }
  }

  /// v1.5.0 — Mood Rescue card: "1-Min Breathing".
  void _startRescueBreathing() {
    unawaited(HapticFeedback.lightImpact());
    _startBreathing(oneMinute: true);
  }

  /// v1.5.0 — Mood Rescue card: "Play Recommended Tilawat".
  /// The mood-matched recitation via the coordinator's normal
  /// manual-play path — ducking + pill state stay correct, and
  /// it is still an explicit user tap, so the manual-only audio
  /// rule holds.
  void _playRescueTilawat() {
    unawaited(HapticFeedback.lightImpact());
    unawaited(_coordinator.playLibraryTrack(
      AudioLibrary.recommendedTilawatFor(_selected),
      AudioSource.tilawat,
    ));
  }

  /// v1.5.0 — Rescue card dismissed (X or swipe): never
  /// reappears for this mood in the same session.
  void _dismissRescue() {
    if (mounted) setState(() => _rescueDismissed.add(_selected));
  }

  /// v1.5.0 — the Rescue card shows only for the three heavy
  /// moods, and only until dismissed once this session.
  bool get _showRescueCard =>
      (_selected == Mood.udaas ||
          _selected == Mood.ghussa ||
          _selected == Mood.pareshan) &&
      !_rescueDismissed.contains(_selected);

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

  /// v1.6.0 — weather-aware daily reminder: re-schedules the
  /// daily notification from the latest known weather (stored in
  /// the profile), when the reminder is on. A scheduled
  /// notification cannot fetch live weather when it fires, so the
  /// copy tracks the latest known sky instead. Best-effort and
  /// never throws.
  Future<void> _rescheduleReminder() async {
    final UserProfileService? profile = widget.profileService;
    if (profile == null || !profile.reminderEnabled) return;
    final (int, int) t = profile.reminderTime;
    await ReminderService.scheduleDaily(
      TimeOfDay(hour: t.$1, minute: t.$2),
      snapshot: profile.lastReminderWeather,
    );
  }

  /// v1.6.0 — called with every fresh live snapshot: stores it
  /// as the reminder's latest known weather and re-composes the
  /// daily notification from it.
  Future<void> _onLiveWeather(WeatherSnapshot snapshot) async {
    final UserProfileService? profile = widget.profileService;
    if (profile == null) return;
    await profile.setLastReminderWeather(snapshot);
    await _rescheduleReminder();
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
      final WeatherSnapshot snapshot =
          await _weatherService.currentWeather();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loadingWeather = false;
      });
      // v1.6.0 — fresh sky: store it + re-compose the reminder.
      unawaited(_onLiveWeather(snapshot));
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
      unawaited(_onLiveWeather(snapshot));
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
      final List<ForecastDay> forecast =
          await _weatherService.forecastForCurrent();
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
      final List<ForecastDay> forecast =
          await _weatherService.dailyForecast(latitude, longitude);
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
  Future<void> _shareMoodCard() async {
    // v1.5.0 — one light pulse per button press.
    unawaited(HapticFeedback.lightImpact());
    final MoodTheme theme = MoodTheme.byMood[_selected]!;
    final MoodQuote quote = moodQuotes[_selected]![_quoteIndex];
    final WeatherSnapshot? live =
        (_snapshot != null && _snapshot!.isLive) ? _snapshot : null;
    final String city = _snapshot?.city ??
        widget.profileService?.cityName ??
        WeatherService.kharianName;
    await showShareCardPreview(
      context: context,
      card: ShareCard(
        mood: _selected,
        theme: theme,
        quote: quote,
        snapshot: _snapshot,
        cityName: city,
        weatherLine: live == null
            ? null
            : '${_tempUnit.format(live.temperatureC)} • '
                '${live.condition.label}',
      ),
      cardSize: const Size(kShareCardWidth, kShareCardHeight),
      fileName: 'mood-weather-${_selected.id}.png',
      shareText: 'My mood today: ${_selected.labelRoman} — "${quote.text}"',
      subject: 'Mood Weather',
      accent: theme.accent,
      theme: theme,
    );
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

  Future<void> _setAudioChoice(AudioChoice choice) async {
    await widget.profileService?.setAudioChoice(choice);
    await _audioService.setChoice(choice);
    // v1.2.0: the choice flip clears any explicit Audio Studio
    // pick — the coordinator re-names the pill for the new default.
    _coordinator.onAudioChoiceChanged();
    if (mounted) setState(() {});
  }

  /// Opens the Audio Studio sheet (v1.2.0): Mood Sounds | Tilawat |
  /// Calm Music, with the live "Recommended for Current Mood"
  /// banner. The sheet listens to the coordinator, so it always
  /// reflects the true playback state.
  void _openAudioStudio(MoodTheme theme) {
    // v1.5.0 — one light pulse per button press.
    unawaited(HapticFeedback.lightImpact());
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AudioStudioSheet(
        coordinator: _coordinator,
        theme: theme,
      ),
    );
  }

  /// Flips the ambient-soundscape mute (v4.10) and persists it.
  /// The AppBar button rebuilds itself from the service's
  /// [ValueNotifier], so no setState is needed here.
  Future<void> _toggleAmbientMuted() async {
    final bool muted = !_ambientService.isMuted;
    await widget.profileService?.setAmbientMuted(muted);
    await _ambientService.setMuted(muted);
  }

  /// Temperature unit picked in Settings (v1.0.0): persist it and
  /// rebuild so the Weather tab + Home pill convert together.
  Future<void> _onTempUnitChanged(TemperatureUnit unit) async {
    await widget.profileService?.setTemperatureUnit(unit);
    if (mounted) setState(() => _tempUnit = unit);
  }

  /// Ambient volume picked in Settings (v1.0.0): persist it and
  /// apply it to the live ambient player.
  Future<void> _onAmbientVolumeChanged(double volume) async {
    await widget.profileService?.setAmbientVolume(volume);
    await _ambientService.setVolume(volume);
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = MoodTheme.byMood[_selected]!;
    final MoodQuote quote = moodQuotes[_selected]![_quoteIndex];
    final String greeting =
        widget.profileService?.greeting() ?? 'Good day';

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
    final bool settingsTab = _tab == 4;
    final MoodTheme settingsChrome = MoodTheme.byMood[Mood.thakaHua]!;
    final MoodTheme chromeTheme = _tab == 1
        ? MoodTheme.byMood[_weatherMood]!
        : settingsTab
            ? settingsChrome
            : theme;
    final MoodTheme appBarTheme = settingsTab ? settingsChrome : theme;

    // The scaffold is built once, then wrapped: the mood/weather
    // atmosphere everywhere except Settings, a plain dark base
    // under Settings (the screen paints its own gradient on top,
    // and its top colour matches this base so the seam is
    // invisible under the transparent app bar).
    final Widget scaffold = Scaffold(
              backgroundColor: Colors.transparent,
              extendBody: true,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                centerTitle: true,
                title: Text(
                  'Mood Weather',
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
                actions: [
                  _AmbientMuteButton(
                    ambientService: _ambientService,
                    theme: appBarTheme,
                    onToggle: _toggleAmbientMuted,
                  ),
                  IconButton(
                    icon: Icon(Icons.settings_outlined,
                        color: appBarTheme.headerTextColor),
                    tooltip: 'Settings',
                    // v1.5.0 — routed through _selectTab (was a
                    // direct setState) so the tab-switch haptic
                    // fires here too.
                    onPressed: () => _selectTab(4),
                  ),
                ],
                // v1.2.0 — the header audio pill (live equalizer,
                // track name, play/pause, Sounds & Tilawat button)
                // sits under the title row on the Home and Weather
                // tabs only. It replaces the old standalone music
                // button; the mute toggle + settings icon stay.
                bottom: (_tab == 0 || _tab == 1)
                    ? AudioPillBar(
                        coordinator: _coordinator,
                        theme: appBarTheme,
                        onOpenStudio: () =>
                            _openAudioStudio(appBarTheme),
                      )
                    : null,
              ),
              body: IndexedStack(
                index: _tab,
                children: [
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
                    onShare: _shareMoodCard,
                    temperatureUnit: _tempUnit,
                    // v1.5.0 — breathing mode + Mood Rescue card.
                    breathingMode: _breathing,
                    onToggleBreathing: _toggleBreathing,
                    onLongPressOrb: () => _startBreathing(),
                    showRescueCard: _showRescueCard,
                    rescueTilawatTitle:
                        AudioLibrary.recommendedTilawatFor(_selected)
                            .title,
                    onRescueBreathe: _startRescueBreathing,
                    onRescueTilawat: _playRescueTilawat,
                    onDismissRescue: _dismissRescue,
                  ),
                  // v4.14 — Weather tab. Its OWN mood mirror lives
                  // in [_weatherMood]; the callback only ever
                  // writes that field, never [_selected] (the
                  // Home mood). The screen paints its own
                  // theme from the same mood, so glass and text
                  // always match the background behind them.
                  // v4.14.3 — while this tab is active the same
                  // mood also drives the ambient bed (see
                  // [_applyAmbientForTab]); leaving the tab
                  // restores the Home mood's ambient.
                  WeatherScreen(
                    apiService: _weatherApiService,
                    profileService: widget.profileService,
                    temperatureUnit: _tempUnit,
                    cityOverride: _weatherCityOverride,
                    onWeatherMoodChanged: (Mood mood) {
                      if (mounted) setState(() => _weatherMood = mood);
                      if (_tab == 1) _applyAmbientForTab();
                    },
                  ),
                  LogScreen(
                    logService: _logService,
                    logUnavailable: _logUnavailable,
                    accent: theme.accent,
                    theme: theme,
                    temperatureUnit: _tempUnit,
                    snapshot: _snapshot,
                    onLogChanged: _refreshLog,
                  ),
                  ReportScreen(
                    logService: _logService,
                    logDays: _logDays,
                    logUnavailable: _logUnavailable,
                    accent: theme.accent,
                    theme: theme,
                    // v1.4.0 — the share card's date & city pill.
                    cityName: _snapshot?.city ??
                        widget.profileService?.cityName ??
                        WeatherService.kharianName,
                  ),
                  SettingsScreen(
                    profileService: widget.profileService,
                    audioChoice: _audioService.choice,
                    onAudioChoice: _setAudioChoice,
                    onCitySelected: _loadWeatherForCity,
                    onUseMyLocation: _loadWeather,
                    onUseDefault: _loadDefaultCity,
                    onResetOnboarding: widget.onResetOnboarding,
                    weatherService: _weatherService,
                    theme: theme,
                    authService: widget.authService,
                    onOpenAuth: (AuthMode mode) =>
                        setState(() => _authOverlayMode = mode),
                    ambientService: _ambientService,
                    onToggleAmbientMuted: _toggleAmbientMuted,
                    onAmbientVolumeChanged: _onAmbientVolumeChanged,
                    temperatureUnit: _tempUnit,
                    onTempUnitChanged: _onTempUnitChanged,
                    moodLogService: _logService,
                  ),
                ],
              ),
              bottomNavigationBar: _BottomNav(
                currentIndex: _tab,
                onTap: _selectTab,
                accent: chromeTheme.accent,
                theme: chromeTheme,
              ),
            );

    return Stack(
      children: [
        RepaintBoundary(
          key: _sceneCaptureKey,
          child: settingsTab
              ? Container(
                  color: const Color(0xFF11131F),
                  child: scaffold,
                )
              : LiveAtmosphereBackground(
                  mood: _tab == 1 ? _weatherMood : _selected,
                  theme: chromeTheme,
                  // v4.12 — the thunder clap fires at the exact
                  // moment an Udaas lightning flash starts, so
                  // the thunder lands in perfect sync with the
                  // bolt.
                  onLightningStrike: () =>
                      unawaited(_ambientService.playThunder()),
                  child: scaffold,
                ),
        ),
        if (_venomActive)
          Positioned.fill(
            child: IgnorePointer(
              child: VenomTransitionOverlay(
                progress: _venomAnimation,
                origin: _venomOrigin,
                moodColor: theme.orbBase,
                oldScreen: _previousScene,
                program: _venomProgram,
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
              onClose: () => setState(() => _authOverlayMode = null),
            ),
          ),
      ],
    );
  }
}

/// Ambient-sound mute/unmute toggle in the app bar (v4.10).
/// Sits next to the settings icon; the icon follows the ambient
/// service's persisted mute state.
class _AmbientMuteButton extends StatelessWidget {
  const _AmbientMuteButton({
    required this.ambientService,
    required this.theme,
    required this.onToggle,
  });

  final AmbientSoundService ambientService;

  /// Active mood's theme (v4) — the icon follows the adaptive text.
  final MoodTheme theme;

  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ambientService.mutedNotifier,
      builder: (context, muted, _) {
        return IconButton(
          icon: Icon(
            muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
            color: theme.headerTextColor,
          ),
          tooltip: muted ? 'Unmute ambient sounds' : 'Mute ambient sounds',
          onPressed: onToggle,
        );
      },
    );
  }
}

/// Glassy bottom navigation: Home, Weather, Log, Report,
/// Settings (v4.14 — five items).
///
/// v3.1: the selected item is tinted with the active mood's accent
/// colour, so the navigation visibly belongs to the current mood.
///
/// v4: the bar's glass and the unselected labels follow the
/// theme — dark-tinted glass + white labels on the dark background
/// scenes, light glass + dark ink on the light ones.
///
/// v4.2: the bar sits inside a [SafeArea] (bottom) so the labels
/// (Log, Report, Settings) are never cut off by the system
/// gesture area at the bottom of the screen.
///
/// v4.3: the bar is SOLID frosted glass — a BackdropFilter blur
/// plus the theme's 0.60-opaque nav fill — so the Ghussa flames
/// and rising embers read as a warm glow *behind* the bar, never
/// a wash over the icons and labels.
///
/// v4.14: five items, so the labels are compact (10.5 pt) and the
/// font sizes are pinned — no selected-item growth, no clipping
/// on small screens. On the Weather tab the bar follows the
/// weather mood's theme (the shell passes the weather chrome
/// theme); everywhere else it follows the Home mood.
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
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: theme.navFill,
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
            child: BottomNavigationBar(
              currentIndex: currentIndex,
              onTap: onTap,
              type: BottomNavigationBarType.fixed,
              backgroundColor: Colors.transparent,
              elevation: 0,
              selectedItemColor: accent,
              unselectedItemColor: theme.textPrimary.withValues(alpha: 0.55),
              selectedFontSize: 10.5,
              unselectedFontSize: 10.5,
              selectedLabelStyle: AppFonts.jakarta(
                  fontSize: 10.5, fontWeight: FontWeight.w700),
              unselectedLabelStyle: AppFonts.jakarta(fontSize: 10.5),
              items: [
                BottomNavigationBarItem(
                  icon: const Icon(Icons.home_outlined),
                  activeIcon: Icon(Icons.home, color: accent),
                  label: 'Home',
                ),
                BottomNavigationBarItem(
                  icon: const Icon(Icons.cloud_outlined),
                  activeIcon: Icon(Icons.cloud, color: accent),
                  label: 'Weather',
                ),
                BottomNavigationBarItem(
                  icon: const Icon(Icons.calendar_month_outlined),
                  activeIcon: Icon(Icons.calendar_month, color: accent),
                  label: 'Log',
                ),
                BottomNavigationBarItem(
                  icon: const Icon(Icons.bar_chart_outlined),
                  activeIcon: Icon(Icons.bar_chart, color: accent),
                  label: 'Report',
                ),
                BottomNavigationBarItem(
                  icon: const Icon(Icons.settings_outlined),
                  activeIcon: Icon(Icons.settings, color: accent),
                  label: 'Settings',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
