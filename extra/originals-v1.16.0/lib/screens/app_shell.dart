import 'dart:async';
import 'dart:math';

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
// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import '../services/home_widget_service.dart';
import '../services/mood_log_service.dart';
// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import '../services/reminder_service.dart';
import '../services/user_profile_service.dart';
// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import '../services/wallpaper_service.dart';
import '../services/weather_api_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import '../widgets/app_tour_overlay.dart';
import '../widgets/audio_pill.dart';
import '../widgets/audio_studio_sheet.dart';
import '../widgets/city_search_sheet.dart';
// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import '../widgets/first_run_setup_sheet.dart';
import '../widgets/glass_card.dart';
import '../widgets/live_atmosphere_background.dart';
import '../widgets/scroll_activity.dart';
import '../widgets/share_card.dart';
import '../widgets/share_preview_sheet.dart';
import 'auth_screen.dart';
import 'home_screen.dart';
import 'log_screen.dart';
import 'report_screen.dart';
// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import 'settings_screen.dart';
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

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): wallpaper sync disabled.
  //   /// Wallpaper Sync (v1.10.0): debounces rapid mood taps so
  //   /// only the latest mood becomes the phone wallpaper. The
  //   /// toggle + target are read fresh from the profile on every
  //   /// mood change, so Settings changes apply on the next tap.
  //   /// Works the same for guest and signed-in users.
  //   final WallpaperSyncDebouncer _wallpaperSync = WallpaperSyncDebouncer();

  /// v1.11.0 — Log tab key, so a daily-reminder notification tap
  /// can open the entry sheet directly.
  final GlobalKey<LogScreenState> _logKey = GlobalKey<LogScreenState>();

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): home-screen widget sync disabled.
  //   /// v1.11.0 — latest live city + temperature for the
  //   /// home-screen widget's weather line, fed by BOTH the Home
  //   /// weather load and the Weather tab. Null until real live
  //   /// weather loads — the widget then shows mood + quote only
  //   /// (weather is never faked).
  //   String? _widgetCity;
  //   double? _widgetTempC;

  /// v1.5.0 — guided 4-7-8 breathing mode: the centre orb runs
  /// the breathing scale cycle (see [LiquidOrbHero]). Lives here
  /// because HomeScreen is stateless. Never auto-starts
  /// music/Tilawat and never touches the ambient bed.
  bool _breathing = false;

  /// Auto-exit timer for the Rescue card's "1-Min Breathing"
  /// (see [_startRescueBreathing]): ~1 minute, then breathing
  /// mode exits on its own. Null for a manual Breathe-pill
  /// launch, which runs open-ended until the user exits.
  Timer? _breathingTimer;

  /// Delayed silent Tilawat/Calm Music prefix pre-warm
  /// (v1.15.0): starts only after Home has settled.
  Timer? _audioPrewarmTimer;

  /// v1.5.0 — moods whose Rescue card was dismissed this
  /// session (X or swipe): the card never reappears for that
  /// mood until the next app launch.
  final Set<Mood> _rescueDismissed = <Mood>{};

  /// v1.9.0 — hold-to-admire: true while the user press-and-
  /// holds the eye button. The AppBar (with the audio pill),
  /// the bottom nav and Home's foreground (except the centre
  /// orb) fade out over 250 ms; releasing restores everything.
  bool _admire = false;

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour disabled.
  //   /// v1.9.0 — quick feature tour: spotlight target keys (audio
  //   /// pill, centre orb, bottom nav — the nav items are sliced
  //   /// from the bar's own rect, five equal fifths) and the
  //   /// current step. Null step = tour inactive. The tour runs
  //   /// once for new users after onboarding (existing installs
  //   /// are seeded as seen in main.dart) and on demand from
  //   /// Settings → Replay App Guide.
  //   final GlobalKey _tourPillKey = GlobalKey();
  //   final GlobalKey _tourHeroKey = GlobalKey();
  //   final GlobalKey _tourNavKey = GlobalKey();
  //   int? _tourStep;
  //   List<Rect> _tourRects = const <Rect>[];
  //
  //   /// Tour copy, one line per step (v1.9.0).
  //   static const List<String> _tourTexts = <String>[
  //     'Tap here to explore 6 Mood Soundscapes, Calm Music & '
  //         'Tilawat-e-Quran.',
  //     'Tap a mood orb to transform the atmosphere, long-press '
  //         'the center orb for 4-7-8 Guided Breathing, or press & '
  //         'hold the eye icon (top-right) to view the full '
  //         'atmosphere.',
  //     'Check detailed hourly & daily forecasts with live '
  //         'weather-synced atmospheres.',
  //     'Track your daily mood journal, voice notes, and discover '
  //         'how weather affects your mood.',
  //   ];

  /// v1.9.0 — hold-to-admire hint pill: fades in after 10 s on
  /// Home (once per session, never during the tour), fades out
  /// after 4 s or the moment the user tries the hold. Once the
  /// hold has been used successfully the profile flag stops it
  /// for good, across sessions.
  bool _hintVisible = false;
  bool _hintShownThisSession = false;
  Timer? _hintTimer;
  Timer? _hintHideTimer;

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): first-run setup sheet disabled — never shown.
  //   /// v1.12.0 — one-time first-run setup sheet (notifications,
  //   /// widget, wallpaper, city). It runs after onboarding + tour
  //   /// for new users and once after the update for existing users,
  //   /// only on a settled, unlocked Home — never stacked over the
  //   /// tour, auth overlay, app lock, login gate or onboarding
  //   /// (the shell itself only mounts past those gates). The hint
  //   /// pill waits until setup is resolved for the session.
  //   Timer? _setupTimer;
  //   bool _setupCheckInFlight = false;
  //   bool _setupSheetOpen = false;
  //   bool _setupResolvedThisSession = false;
  //   bool _pendingNotificationLogTapAfterSetup = false;

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): first-run setup / Settings mirror disabled.
  //   /// Bumped when the setup sheet closes so Settings (kept alive
  //   /// in the IndexedStack) re-mirrors reminder/wallpaper choices.
  //   int _setupRevision = 0;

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
    _audioService = widget.audioService ?? AudioService();
    _audioService.setChoice(
      widget.profileService?.audioChoice ?? AudioChoice.music,
    );
    // Ambient soundscapes (v4.10): a second player, separate from
    // the music. It follows the mood from the first frame and
    // auto-starts once the app is open (unless muted — the mute
    // state persists in the user profile).
    _ambientService =
        widget.ambientSoundService ??
        AmbientSoundService(
          muted: widget.profileService?.ambientMuted ?? false,
          // DISABLED 2026-12-13: Settings volume slider gone — ambient volume stays at the code default (0.35); stored value kept in Hive, restore by uncommenting:
          //           volume:
          //               widget.profileService?.ambientVolume ??
          //               AmbientSoundService.targetVolume,
          volume: AmbientSoundService.targetVolume,
        );
    // DISABLED 2026-12-13: Settings unit toggle gone — temperature stays at the code default °C; stored value kept in Hive, restore by uncommenting:
    //     _tempUnit =
    //         widget.profileService?.temperatureUnit ?? TemperatureUnit.celsius;
    _tempUnit = TemperatureUnit.celsius;
    _coordinator = AudioCoordinator(
      ambient: _ambientService,
      music: _audioService,
    );
    // v1.15.1 — a tapped Studio/pill/Rescue track that cannot
    // play says so plainly instead of failing silently.
    _coordinator.errorEvents.addListener(_onAudioError);
    unawaited(_coordinator.setMood(_selected));
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled — no notification tap routing.
    //     // v1.11.0 — daily-reminder tap opens the Mood Log entry
    //     // sheet. Warm taps route here directly; a cold-start tap
    //     // (or one that arrived behind app lock / login gate) is
    //     // consumed below, now that the shell is mounted.
    //     ReminderService.onLogTapRequested = _openLogEntrySheetFromNotification;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_coordinator.start());
      // v1.15.0 — pre-warm the first ~14 seconds of every
      // Tilawat + Calm Music track in the background, a few
      // seconds after Home settles. Sequential, silent, pauses
      // while the user plays something; cache files are checked
      // every launch so an OS cache clear re-warms quietly.
      _audioPrewarmTimer = Timer(const Duration(seconds: 4), () {
        if (!mounted) return;
        _coordinator.startAudioPrewarm();
      });
      // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): widget sync + wallpaper sync + reminder tap disabled at launch.
      //       // Home-screen widget: push the current mood + quote once
      //       // at launch (weather line joins when live weather loads).
      //       _syncHomeWidget();
      //       // Wallpaper Sync is ON by default (v1.11.0): apply the
      //       // current mood's artwork once at launch, silently (no
      //       // snackbar — mood-change sync keeps its own). An
      //       // explicitly stored OFF is respected.
      //       final UserProfileService? profile = widget.profileService;
      //       if (profile != null &&
      //           profile.wallpaperSyncEnabled &&
      //           WallpaperService.isSupported) {
      //         _wallpaperSync.schedule(
      //           _selected,
      //           profile.wallpaperTarget,
      //           onResult: (_) {},
      //         );
      //       }
      //       if (ReminderService.consumePendingLogTap()) {
      //         _openLogEntrySheetFromNotification();
      //       }
    });
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour + first-run setup disabled — neither is ever shown; the admire hint countdown starts directly.
    //     // v1.9.0 — quick feature tour: a brand-new user (tour not
    //     // seen, not seeded as an existing install — see main.dart)
    //     // gets the spotlight walkthrough once, shortly after Home
    //     // first settles. Everyone else goes straight to the
    //     // hold-to-admire hint countdown (which itself waits for
    //     // the tour when one is running).
    //     WidgetsBinding.instance.addPostFrameCallback((_) {
    //       if (!mounted) return;
    //       final UserProfileService? profile = widget.profileService;
    //       if (profile != null && !profile.appTourSeen) {
    //         Timer(const Duration(milliseconds: 700), () {
    //           if (mounted && _tab == 0 && _tourStep == null) {
    //             _startTour();
    //           }
    //         });
    //       } else {
    //         // Existing user (tour already seen/seeded): the one-time
    //         // setup sheet is due on this first launch after the
    //         // update; the hint waits until it is resolved.
    //         _scheduleFirstRunSetup();
    //       }
    //     });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeScheduleHint();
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
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled — nothing scheduled at launch.
    //     // v1.6.0 — weather-aware reminder: re-compose the daily
    //     // notification from the latest known weather on every launch
    //     // (it re-composes again below once fresh weather loads).
    //     unawaited(_rescheduleReminder());
  }

  @override
  void dispose() {
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled.
    //     if (ReminderService.onLogTapRequested ==
    //         _openLogEntrySheetFromNotification) {
    //       ReminderService.onLogTapRequested = null;
    //     }
    _authSubscription?.cancel();
    _breathingTimer?.cancel();
    _audioPrewarmTimer?.cancel();
    _hintTimer?.cancel();
    _hintHideTimer?.cancel();
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): first-run setup disabled.
    // _setupTimer?.cancel();
    _weatherCityOverride.dispose();
    WidgetsBinding.instance.removeObserver(this);
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): wallpaper sync disabled.
    // _wallpaperSync.dispose();
    _coordinator.errorEvents.removeListener(_onAudioError);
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

  /// Playback failure snackbar (v1.15.1): load failure or a
  /// late stream drop on an explicit pick, reported by the
  /// coordinator. The spinner has already cleared by then.
  bool _audioStudioOpen = false;

  void _onAudioError() {
    // While the Studio sheet is open it shows the error inline
    // (a Scaffold snackbar would sit behind the modal sheet).
    if (!mounted || _audioStudioOpen) return;
    final String? message = _coordinator.lastErrorMessage;
    if (message == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): home-screen widget sync disabled.
  //   /// v1.11.0 — pushes the active mood, live weather line and
  //   /// active quote to the home-screen widget. [moodOverride] is
  //   /// the just-logged mood when a Log entry was saved (its quote
  //   /// is drawn fresh for that mood); otherwise the Home mood +
  //   /// the quote on screen. Fire-and-forget, Android-only inside
  //   /// the service, never blocks or throws into the UI.
  //   void _syncHomeWidget({Mood? moodOverride}) {
  //     final Mood mood = moodOverride ?? _selected;
  //     final MoodQuote quote = mood == _selected
  //         ? moodQuotes[mood]![_quoteIndex]
  //         : moodQuotes[mood]![_random.nextInt(moodQuotes[mood]!.length)];
  //     final String? weatherLine = (_widgetCity != null && _widgetTempC != null)
  //         ? '${_tempUnit.format(_widgetTempC!)} $_widgetCity'
  //         : null;
  //     unawaited(
  //       HomeWidgetService.sync(
  //         mood: mood,
  //         quote: quote,
  //         weatherLine: weatherLine,
  //       ),
  //     );
  //   }
  //
  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled — no notification tap handling.
  //   /// v1.11.0 — daily-reminder notification tap: land on the Log
  //   /// tab with a fresh entry sheet open. Runs only once the
  //   /// shell is mounted, i.e. after app lock / login gate /
  //   /// onboarding — the sheet never opens behind them.
  //   void _openLogEntrySheetFromNotification() {
  //     if (!mounted) return;
  //     // Never stack the entry sheet over the setup sheet: remember
  //     // the tap and open it the moment setup closes.
  //     if (_setupSheetOpen) {
  //       _pendingNotificationLogTapAfterSetup = true;
  //       return;
  //     }
  //     if (_tab != 2) _selectTab(2);
  //     WidgetsBinding.instance.addPostFrameCallback((_) {
  //       if (mounted) _logKey.currentState?.openNewEntrySheet();
  //     });
  //   }
  //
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

    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): wallpaper sync disabled — mood change never changes the wallpaper.
    //     // Wallpaper Sync (v1.10.0): when the Settings toggle is on,
    //     // the new mood's artwork becomes the phone wallpaper.
    //     // Scheduled, never awaited — the debounce + native decode
    //     // run off the tap's hot path, so animation, audio and
    //     // haptics are untouched. Rapid taps collapse to the latest
    //     // mood only, with one friendly snackbar for the result.
    //     final UserProfileService? profile = widget.profileService;
    //     if (profile != null &&
    //         profile.wallpaperSyncEnabled &&
    //         WallpaperService.isSupported) {
    //       _wallpaperSync.schedule(
    //         mood,
    //         profile.wallpaperTarget,
    //         onResult: (WallpaperResult result) {
    //           if (!mounted) return;
    //           ScaffoldMessenger.of(context)
    //             ..hideCurrentSnackBar()
    //             ..showSnackBar(SnackBar(content: Text(result.message)));
    //         },
    //       );
    //     }
    //
    //     // Follow the mood with audio (v1.2.0 — via the coordinator):
    //     // the ambient bed cross-fades to the new loop (a no-op when
    //     // muted or pill-paused), and the music switches track only
    //     // when it is mood-following (an explicit Audio Studio pick
    //     // stays across mood changes).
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
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): home-screen widget sync disabled.
    //     // v1.11.0 — home-screen widget follows the mood change.
    //     _syncHomeWidget();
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
    unawaited(_coordinator.setTabMood(_tab == 1 ? _weatherMood : _selected));
  }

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
    _applyAmbientForTab();
    // v1.9.0 — the hint pill counts 10 s ON Home: leaving
    // cancels the countdown, returning restarts it (until it
    // has shown once this session or the hold was used).
    if (index == 0) {
      // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): first-run setup disabled.
      //       // Returning Home is a setup-sheet retry point (it defers
      //       // while another tab is active); the hint itself waits
      //       // until setup is resolved.
      //       _scheduleFirstRunSetup(delay: const Duration(milliseconds: 350));
      _maybeScheduleHint();
    } else {
      _hintTimer?.cancel();
    }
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
    unawaited(
      _coordinator.playLibraryTrack(
        AudioLibrary.recommendedTilawatFor(_selected),
        AudioSource.tilawat,
      ),
    );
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

  // ---------------------------------------------------------------
  // v1.9.0 — hold-to-admire, quick feature tour, hint pill.
  // ---------------------------------------------------------------

  /// Press-and-hold on the eye button started: fade every
  /// foreground element out (AppBar + audio pill + bottom nav
  /// here, Home's own UI in HomeScreen) leaving the scene and
  /// the centre orb. A successful hold also retires the hint
  /// pill for good.
  void _onAdmireStart() {
    if (_admire) return; // DISABLED 2026-12-13: was `if (_admire || _tourStep != null)` — Quick Tour disabled.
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
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): first-run setup disabled (admire release).
    // _scheduleFirstRunSetup(delay: const Duration(milliseconds: 350));
  }

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour disabled — tour measurement/steps/replay preserved as comments.
  //   /// Global rect of a tour target, or null when it is not laid
  //   /// out (the tour then simply does not run — never a crash).
  //   Rect? _rectFor(GlobalKey key) {
  //     final BuildContext? ctx = key.currentContext;
  //     if (ctx == null) return null;
  //     final RenderObject? render = ctx.findRenderObject();
  //     if (render is! RenderBox || !render.hasSize) return null;
  //     return render.localToGlobal(Offset.zero) & render.size;
  //   }
  //
  //   /// Measures the four spotlight targets: audio pill, centre
  //   /// orb, Weather tab, Log + Report tabs (the nav items are
  //   /// five equal fifths of the bar's own rect). Null when any
  //   /// target cannot be measured.
  //   List<Rect>? _measureTourRects() {
  //     final Rect? pillBar = _rectFor(_tourPillKey);
  //     final Rect? hero = _rectFor(_tourHeroKey);
  //     final Rect? nav = _rectFor(_tourNavKey);
  //     if (pillBar == null || hero == null || nav == null) return null;
  //     // AudioPillBar pads the pill by (16, 2, 16, 10) inside its
  //     // 54 px bar — hug the pill itself, not the whole bar.
  //     final Rect pill = Rect.fromLTWH(
  //       pillBar.left + 16,
  //       pillBar.top + 2,
  //       pillBar.width - 32,
  //       pillBar.height - 12,
  //     );
  //     final double itemWidth = nav.width / 5;
  //     Rect navItem(int index) => Rect.fromLTWH(
  //       nav.left + itemWidth * index,
  //       nav.top,
  //       itemWidth,
  //       nav.height,
  //     );
  //     return <Rect>[
  //       pill,
  //       hero,
  //       navItem(1),
  //       navItem(2).expandToInclude(navItem(3)),
  //     ];
  //   }
  //
  //   /// Starts the spotlight tour at step 1. Targets are measured
  //   /// fresh every run, so a replay after rotation / resize
  //   /// still lands exactly on the pill, orb and tabs.
  //   void _startTour() {
  //     final List<Rect>? rects = _measureTourRects();
  //     if (rects == null) {
  //       // Nothing measurable (should not happen on Home): mark
  //       // seen so a new user is never stuck retrying, and move
  //       // on to the hint countdown.
  //       final UserProfileService? profile = widget.profileService;
  //       if (profile != null && !profile.appTourSeen) {
  //         unawaited(profile.setAppTourSeen());
  //       }
  //       _afterTour();
  //       return;
  //     }
  //     _hintTimer?.cancel();
  //     if (mounted) {
  //       setState(() {
  //         _tourRects = rects;
  //         _tourStep = 0;
  //         _hintVisible = false;
  //       });
  //     }
  //   }
  //
  //   /// Next button: advance, or finish on the last step.
  //   void _nextTourStep() {
  //     final int? step = _tourStep;
  //     if (step == null) return;
  //     unawaited(HapticFeedback.lightImpact());
  //     if (step >= _tourTexts.length - 1) {
  //       _endTour();
  //     } else if (mounted) {
  //       setState(() => _tourStep = step + 1);
  //     }
  //   }
  //
  //   /// Skip / finish: the tour never reappears on its own after
  //   /// this (Settings → Replay App Guide runs it on demand). The
  //   /// one-time setup sheet follows the tour; the hint countdown
  //   /// starts only once setup is resolved.
  //   void _endTour() {
  //     final UserProfileService? profile = widget.profileService;
  //     if (profile != null && !profile.appTourSeen) {
  //       unawaited(profile.setAppTourSeen());
  //     }
  //     if (mounted) setState(() => _tourStep = null);
  //     _afterTour();
  //   }
  //
  //   /// Tour finished (or could not start): first-run setup comes
  //   /// next for a new user; on a replay, setup is already
  //   /// resolved, so the hint countdown resumes instead.
  //   void _afterTour() {
  //     if (_setupResolvedThisSession) {
  //       _maybeScheduleHint();
  //     } else {
  //       _scheduleFirstRunSetup(delay: const Duration(milliseconds: 350));
  //     }
  //   }
  //
  //   /// Settings → Replay App Guide: jump to Home first (the pill
  //   /// and orb live there), then run the tour once layout has
  //   /// settled.
  //   void _replayTour() {
  //     if (_tab != 0) _selectTab(0);
  //     WidgetsBinding.instance.addPostFrameCallback((_) {
  //       if (mounted) _startTour();
  //     });
  //   }
  //
  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): first-run setup sheet disabled — scheduling/check/sheet preserved as comments.
  //   /// Schedules the one-time setup check (v1.12.0). Safe to call
  //   /// from every retry point (launch, tour end, returning Home,
  //   /// auth overlay close, admire release): it no-ops once setup
  //   /// is resolved for the session or already in flight.
  //   void _scheduleFirstRunSetup({
  //     Duration delay = const Duration(milliseconds: 700),
  //   }) {
  //     if (_setupResolvedThisSession || _setupSheetOpen || _setupCheckInFlight) {
  //       return;
  //     }
  //     _setupTimer?.cancel();
  //     _setupTimer = Timer(delay, () {
  //       unawaited(_maybeShowFirstRunSetup());
  //     });
  //   }
  //
  //   /// Wallpaper choice from the setup sheet was saved: apply the
  //   /// current mood's artwork right away when sync is on (the
  //   /// debouncer collapses rapid On/target flips to the latest).
  //   void _onSetupWallpaperChanged(bool enabled, WallpaperTarget target) {
  //     if (!enabled || !WallpaperService.isSupported) return;
  //     _wallpaperSync.schedule(
  //       _selected,
  //       target,
  //       onResult: (WallpaperResult result) {
  //         if (!mounted || _setupSheetOpen) return;
  //         ScaffoldMessenger.of(context)
  //           ..hideCurrentSnackBar()
  //           ..showSnackBar(SnackBar(content: Text(result.message)));
  //       },
  //     );
  //   }
  //
  //   /// Shows the setup sheet when every gate holds and at least
  //   /// one item is still unasked. Items already settled on the
  //   /// device (permission granted, widget pinned, platform
  //   /// unsupported) are seeded silently and never asked. The
  //   /// shell only mounts past app lock / login / onboarding, and
  //   /// this additionally waits for Home + no tour + no auth
  //   /// overlay + no admire, so the sheet never stacks.
  //   Future<void> _maybeShowFirstRunSetup() async {
  //     if (!mounted ||
  //         _setupResolvedThisSession ||
  //         _setupSheetOpen ||
  //         _setupCheckInFlight) {
  //       return;
  //     }
  //     if (_tab != 0 || _tourStep != null || _authOverlayMode != null || _admire) {
  //       return;
  //     }
  //     final UserProfileService? profile = widget.profileService;
  //     if (profile == null) {
  //       _setupResolvedThisSession = true;
  //       _maybeScheduleHint();
  //       return;
  //     }
  //     if (!profile.appTourSeen) {
  //       // Tour first (e.g. the user left Home before it started):
  //       // run it now; its end re-schedules setup.
  //       _startTour();
  //       return;
  //     }
  //     _setupCheckInFlight = true;
  //     try {
  //       bool showNotifications = false;
  //       if (profile.setupNotificationsPrompt.isEmpty) {
  //         if (!ReminderService.isSupported) {
  //           await profile.setSetupNotificationsPrompt('skipped');
  //         } else if (await ReminderService.hasPermission()) {
  //           await profile.setSetupNotificationsPrompt('granted');
  //         } else {
  //           showNotifications = true;
  //         }
  //       }
  //       bool showWidget = false;
  //       if (profile.setupWidgetPrompt.isEmpty) {
  //         if (!HomeWidgetService.isSupported) {
  //           await profile.setSetupWidgetPrompt('skipped');
  //         } else if (await HomeWidgetService.isPinned()) {
  //           await profile.setSetupWidgetPrompt('pinned');
  //         } else {
  //           showWidget = true;
  //         }
  //       }
  //       bool showWallpaper = false;
  //       if (profile.setupWallpaperPrompt.isEmpty) {
  //         if (!WallpaperService.isSupported) {
  //           await profile.setSetupWallpaperPrompt('skipped');
  //         } else {
  //           showWallpaper = true;
  //         }
  //       }
  //       final bool showCity = profile.setupCityPrompt.isEmpty;
  //
  //       if (!mounted) return;
  //       // Re-check the gates after the async device reads: the
  //       // user may have switched tab or opened auth meanwhile.
  //       // Seeded flags stay seeded; the sheet retries on the next
  //       // Home/auth-close/tour-end scheduling point.
  //       if (_tab != 0 ||
  //           _tourStep != null ||
  //           _authOverlayMode != null ||
  //           _admire) {
  //         return;
  //       }
  //       if (!showNotifications && !showWidget && !showWallpaper && !showCity) {
  //         _setupResolvedThisSession = true;
  //         _maybeScheduleHint();
  //         return;
  //       }
  //       _hintTimer?.cancel();
  //       _hintHideTimer?.cancel();
  //       setState(() {
  //         _setupSheetOpen = true;
  //         _hintVisible = false;
  //       });
  //       await showModalBottomSheet<void>(
  //         context: context,
  //         isScrollControlled: true,
  //         useSafeArea: true,
  //         backgroundColor: Colors.transparent,
  //         builder: (context) => FirstRunSetupSheet(
  //           profile: profile,
  //           theme: MoodTheme.byMood[_selected]!,
  //           weatherService: _weatherService,
  //           showNotifications: showNotifications,
  //           showWidget: showWidget,
  //           showWallpaper: showWallpaper,
  //           showCity: showCity,
  //           onCitySelected: _loadWeatherForCity,
  //           onWallpaperChanged: _onSetupWallpaperChanged,
  //         ),
  //       );
  //       // Dismissed without choosing (close button / barrier /
  //       // back): remaining items count as skipped, so the sheet
  //       // never nags. Choices made inside already recorded
  //       // their own outcomes and are untouched here.
  //       if (showNotifications && profile.setupNotificationsPrompt.isEmpty) {
  //         await profile.setSetupNotificationsPrompt('skipped');
  //       }
  //       if (showWidget && profile.setupWidgetPrompt.isEmpty) {
  //         await profile.setSetupWidgetPrompt('skipped');
  //       }
  //       if (showWallpaper && profile.setupWallpaperPrompt.isEmpty) {
  //         await profile.setSetupWallpaperPrompt('skipped');
  //       }
  //       if (showCity && profile.setupCityPrompt.isEmpty) {
  //         await profile.setSetupCityPrompt('skipped');
  //       }
  //       _setupSheetOpen = false;
  //       _setupResolvedThisSession = true;
  //       if (!mounted) return;
  //       // Refresh Settings mirrors (reminder / wallpaper / city)
  //       // from the profile the sheet just wrote.
  //       setState(() => _setupRevision++);
  //       if (_pendingNotificationLogTapAfterSetup) {
  //         _pendingNotificationLogTapAfterSetup = false;
  //         _openLogEntrySheetFromNotification();
  //         return;
  //       }
  //       _maybeScheduleHint();
  //     } catch (_) {
  //       // Setup is a prompt, never a blocker: on any unexpected
  //       // failure the app carries on and the flags stay unset for
  //       // a future launch.
  //       _setupSheetOpen = false;
  //       _setupResolvedThisSession = true;
  //       if (mounted) _maybeScheduleHint();
  //     } finally {
  //       _setupCheckInFlight = false;
  //     }
  //   }
  //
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
      // DISABLED 2026-12-13: tour/setup conditions removed from the
      // hint gate above (was also `_tourStep != null ||
      // !_setupResolvedThisSession || _setupSheetOpen`).
      return;
    }
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted || _tab != 0 || _admire || _hintShownThisSession) {
        // DISABLED 2026-12-13: tour/setup conditions removed here too.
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
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): home-screen widget sync disabled.
    //     // v1.11.0 — the widget shows the active quote.
    //     _syncHomeWidget();
  }

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled — no re-scheduling on weather load.
  //   /// v1.6.0 — weather-aware daily reminder: re-schedules the
  //   /// daily notification from the latest known weather (stored in
  //   /// the profile), when the reminder is on. A scheduled
  //   /// notification cannot fetch live weather when it fires, so the
  //   /// copy tracks the latest known sky instead. Best-effort and
  //   /// never throws.
  //   Future<void> _rescheduleReminder() async {
  //     final UserProfileService? profile = widget.profileService;
  //     if (profile == null || !profile.reminderEnabled) return;
  //     final (int, int) t = profile.reminderTime;
  //     await ReminderService.scheduleDaily(
  //       TimeOfDay(hour: t.$1, minute: t.$2),
  //       snapshot: profile.lastReminderWeather,
  //     );
  //   }
  //
  //   /// v1.6.0 — called with every fresh live snapshot: stores it
  //   /// as the reminder's latest known weather and re-composes the
  //   /// daily notification from it.
  //   Future<void> _onLiveWeather(WeatherSnapshot snapshot) async {
  //     // v1.11.0 — fresh live sky also refreshes the widget's
  //     // weather line (only ever from a real live snapshot).
  //     if (snapshot.isLive) {
  //       _widgetCity = snapshot.city;
  //       _widgetTempC = snapshot.temperatureC;
  //       _syncHomeWidget();
  //     }
  //     final UserProfileService? profile = widget.profileService;
  //     if (profile == null) return;
  //     await profile.setLastReminderWeather(snapshot);
  //     await _rescheduleReminder();
  //   }
  //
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
      // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled.
      // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled.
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
      // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled.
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
  Future<void> _shareMoodCard() async {
    // v1.5.0 — one light pulse per button press.
    unawaited(HapticFeedback.lightImpact());
    final MoodTheme theme = MoodTheme.byMood[_selected]!;
    final MoodQuote quote = moodQuotes[_selected]![_quoteIndex];
    final WeatherSnapshot? live = (_snapshot != null && _snapshot!.isLive)
        ? _snapshot
        : null;
    final String city =
        _snapshot?.city ??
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

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Settings audio-choice handler disabled (choice still settable in Audio Studio/pill).
  //   Future<void> _setAudioChoice(AudioChoice choice) async {
  //     await widget.profileService?.setAudioChoice(choice);
  //     await _audioService.setChoice(choice);
  //     // v1.2.0: the choice flip clears any explicit Audio Studio
  //     // pick — the coordinator re-names the pill for the new default.
  //     _coordinator.onAudioChoiceChanged();
  //     if (mounted) setState(() {});
  //   }
  //
  /// Opens the Audio Studio sheet (v1.2.0): Mood Sounds | Tilawat |
  /// Calm Music, with the live "Recommended for Current Mood"
  /// banner. The sheet listens to the coordinator, so it always
  /// reflects the true playback state.
  void _openAudioStudio(MoodTheme theme) {
    // v1.5.0 — one light pulse per button press.
    unawaited(HapticFeedback.lightImpact());
    _audioStudioOpen = true;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          AudioStudioSheet(coordinator: _coordinator, theme: theme),
    ).whenComplete(() => _audioStudioOpen = false);
  }

  /// Flips the speaker mute (v4.10; absolute since v1.14.0) and
  /// persists it. The coordinator silences every layer — ambient,
  /// thunder, Music, Tilawat — so the icon can never show OFF
  /// while sound keeps playing. The AppBar button rebuilds
  /// itself from the service's [ValueNotifier].
  Future<void> _toggleAmbientMuted() async {
    final bool muted = !_ambientService.isMuted;
    await widget.profileService?.setAmbientMuted(muted);
    await _coordinator.setMuted(muted);
  }

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Settings handlers disabled — °C + ambient volume stay at code defaults.
  //   /// Temperature unit picked in Settings (v1.0.0): persist it and
  //   /// rebuild so the Weather tab + Home pill convert together.
  //   Future<void> _onTempUnitChanged(TemperatureUnit unit) async {
  //     await widget.profileService?.setTemperatureUnit(unit);
  //     if (mounted) setState(() => _tempUnit = unit);
  //     // v1.11.0 — widget weather line follows the unit.
  //     _syncHomeWidget();
  //   }
  //
  //   /// Ambient volume picked in Settings (v1.0.0): persist it and
  //   /// apply it to the live ambient player.
  //   Future<void> _onAmbientVolumeChanged(double volume) async {
  //     await widget.profileService?.setAmbientVolume(volume);
  //     await _ambientService.setVolume(volume);
  //   }
  //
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
    final String greeting = widget.profileService?.greeting() ?? 'Good day';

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
    // DISABLED 2026-12-13: Settings tab removed — chrome always follows the Home/Weather mood theme. Original:
    //     final bool settingsTab = _tab == 4;
    //     final MoodTheme settingsChrome = MoodTheme.byMood[Mood.thakaHua]!;
    //     final MoodTheme chromeTheme = _tab == 1
    //         ? MoodTheme.byMood[_weatherMood]!
    //         : settingsTab
    //         ? settingsChrome
    //         : theme;
    //     final MoodTheme appBarTheme = settingsTab ? settingsChrome : theme;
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
        preferredSize: Size.fromHeight(
          kToolbarHeight + ((_tab == 0 || _tab == 1) ? 54 : 0),
        ),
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
                _AmbientMuteButton(
                  ambientService: _ambientService,
                  theme: appBarTheme,
                  onToggle: _toggleAmbientMuted,
                ),
                // DISABLED 2026-12-13: Settings gear removed with the Settings page. Original:
                //                 IconButton(
                //                   icon: Icon(
                //                     Icons.settings_outlined,
                //                     color: appBarTheme.headerTextColor,
                //                   ),
                //                   tooltip: 'Settings',
                //                   // v1.5.0 — routed through _selectTab (was a
                //                   // direct setState) so the tab-switch haptic
                //                   // fires here too.
                //                   onPressed: () => _selectTab(4),
                //                 ),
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
              bottom: (_tab == 0 || _tab == 1)
                  ? AudioPillBar(
                      // v1.9.0 — tour step 1 spotlight target.
                      // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour disabled.
                      // key: _tourPillKey,
                      coordinator: _coordinator,
                      theme: appBarTheme,
                      onOpenStudio: () => _openAudioStudio(appBarTheme),
                    )
                  : null,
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
                onShare: _shareMoodCard,
                temperatureUnit: _tempUnit,
                // v1.5.0 — breathing mode + Mood Rescue card.
                breathingMode: _breathing,
                onToggleBreathing: _toggleBreathing,
                onLongPressOrb: () => _startBreathing(),
                showRescueCard: _showRescueCard,
                rescueTilawatTitle: AudioLibrary.recommendedTilawatFor(
                  _selected,
                ).title,
                rescueTilawatId: AudioLibrary.recommendedTilawatFor(_selected)
                    .id,
                audioStateListenable: _coordinator.state,
                onRescueBreathe: _startRescueBreathing,
                onRescueTilawat: _playRescueTilawat,
                onDismissRescue: _dismissRescue,
                // v1.9.0 — hold-to-admire + tour orb target.
                admireMode: _admire,
                onAdmireStart: _onAdmireStart,
                onAdmireEnd: _onAdmireEnd,
                // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour disabled.
                // heroKey: _tourHeroKey,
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
                // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): home-screen widget sync disabled.
                //                 // v1.11.0 — Weather tab live loads keep the
                //                 // home-screen widget's weather line fresh. The
                //                 // Home mood is never touched by this.
                //                 onWeatherUpdated: (String city, double temperatureC) {
                //                   _widgetCity = city;
                //                   _widgetTempC = temperatureC;
                //                   _syncHomeWidget();
                //                 },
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
                // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): home-screen widget sync disabled.
                //                 // v1.11.0 — a saved entry also syncs the
                //                 // home-screen widget to the logged mood.
                onLogChanged: (Mood? loggedMood) {
                  _refreshLog();
                  //                   _syncHomeWidget(moodOverride: loggedMood);
                },
                // v1.10.3 — duck the ambient bed under voice-note
                // playback, restore it after (like Music/Tilawat).
                onVoicePlaybackChanged: (bool playing) {
                  if (playing) {
                    unawaited(_coordinator.duckForVoiceNote());
                  } else {
                    unawaited(_coordinator.unduckAfterVoiceNote());
                  }
                },
              ),
              ReportScreen(
                logService: _logService,
                logDays: _logDays,
                logUnavailable: _logUnavailable,
                accent: theme.accent,
                theme: theme,
                // v1.4.0 — the share card's date & city pill.
                cityName:
                    _snapshot?.city ??
                    widget.profileService?.cityName ??
                    WeatherService.kharianName,
              ),
              // DISABLED 2026-12-13: Settings page removed from the shell (bottom nav is now Home/Weather/Log/Report). Original entry:
              //               SettingsScreen(
              //                 profileService: widget.profileService,
              //                 audioChoice: _audioService.choice,
              //                 onAudioChoice: _setAudioChoice,
              //                 onCitySelected: _loadWeatherForCity,
              //                 onUseMyLocation: _loadWeather,
              //                 onUseDefault: _loadDefaultCity,
              //                 onResetOnboarding: widget.onResetOnboarding,
              //                 weatherService: _weatherService,
              //                 theme: theme,
              //                 authService: widget.authService,
              //                 onOpenAuth: (AuthMode mode) =>
              //                     setState(() => _authOverlayMode = mode),
              //                 ambientService: _ambientService,
              //                 onToggleAmbientMuted: _toggleAmbientMuted,
              //                 onAmbientVolumeChanged: _onAmbientVolumeChanged,
              //                 temperatureUnit: _tempUnit,
              //                 onTempUnitChanged: _onTempUnitChanged,
              //                 moodLogService: _logService,
              //                 // v1.9.0 — Settings → Replay App Guide.
              //                 onReplayTour: _replayTour,
              //                 // v1.10.0 — manual "Set current mood as
              //                 // wallpaper" in Settings acts on this mood.
              //                 currentMood: _selected,
              //                 // v1.12.0 — re-mirror setup-sheet choices.
              //                 setupRevision: _setupRevision,
              //               ),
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
            // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour disabled.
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
          // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Settings background branch removed — mood scene on every tab. Original:
          //           settingsTab
          //               ? Container(color: const Color(0xFF11131F), child: scaffold)
          //               : LiveAtmosphereBackground(
          LiveAtmosphereBackground(
            mood: _tab == 1 ? _weatherMood : _selected,
            theme: chromeTheme,
            // v4.12 — the thunder clap fires at the exact
            // moment an Udaas lightning flash starts, so
            // the thunder lands in perfect sync with the
            // bolt.
            onLightningStrike: () => unawaited(_ambientService.playThunder()),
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
                            '✨ Press & hold the eye icon to view '
                            'full atmosphere',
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
          // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour overlay disabled — never shown.
          //           // v1.9.0 — quick feature tour spotlight overlay. Above
          //           // the scaffold (pill, orb and nav targets all live
          //           // there), below the auth overlay.
          //           if (_tourStep != null)
          //             Positioned.fill(
          //               child: AppTourOverlay(
          //                 step: _tourStep!,
          //                 total: _tourTexts.length,
          //                 targetRect: _tourRects[_tourStep!],
          //                 text: _tourTexts[_tourStep!],
          //                 accent: theme.accent,
          //                 theme: theme,
          //                 onNext: _nextTourStep,
          //                 onSkip: _endTour,
          //               ),
          //             ),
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
                  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): first-run setup disabled (auth overlay close).
                  //                   _scheduleFirstRunSetup(
                  //                     delay: const Duration(milliseconds: 350),
                  //                   );
                },
              ),
            ),
        ],
      ),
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
          tooltip: muted ? 'Unmute sounds' : 'Mute sounds',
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
/// v4.3: the bar is SOLID frosted glass — the theme's
/// 0.60-opaque nav fill (v1.13.0: faux-glass gradient, no
/// real-time backdrop blur) — so the Ghussa flames and rising
/// embers read as a warm glow *behind* the bar, never a wash
/// over the icons and labels.
///
/// v4.14: five items, so the labels are compact (10.5 pt) and the
/// font sizes are pinned — no selected-item growth, no clipping
/// on small screens. On the Weather tab the bar follows the
/// weather mood's theme (the shell passes the weather chrome
/// theme); everywhere else it follows the Home mood.
class _BottomNav extends StatelessWidget {
  const _BottomNav({
    // DISABLED 2026-12-13: Quick Tour nav key removed. Original: super.key,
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
                        'Log',
                      ),
                      (3, Icons.bar_chart_outlined, Icons.bar_chart, 'Report'),
                      // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Settings tab removed — bottom nav is Home/Weather/Log/Report.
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
