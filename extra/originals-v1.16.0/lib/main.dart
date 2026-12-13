import 'dart:async';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/app_shell.dart';
import 'screens/auth_screen.dart';
import 'screens/onboarding_screen.dart';
// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import 'services/app_lock_service.dart';
import 'services/auth_service.dart';
import 'services/cloud_mood_log_service.dart';
import 'services/mood_log_service.dart';
// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import 'services/reminder_service.dart';
import 'services/supabase_service.dart';
import 'services/user_profile_service.dart';
import 'services/weather_service.dart';

// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): import 'widgets/app_lock_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Daily mood log (Phase 5) + user profile (v2 onboarding): open
  // the Hive boxes before the app starts. If storage cannot be
  // opened, the app still starts — the home screen shows honest
  // "unavailable" cards instead, and onboarding is skipped.
  MoodLogService? logService;
  UserProfileService? profileService;
  try {
    await Hive.initFlutter();
    logService = await MoodLogService.open();
    profileService = await UserProfileService.open();
  } catch (_) {
    logService = null;
    profileService = null;
  }

  // Supabase Auth + cloud database (v4.6). Init never throws: when
  // there is no network or the config is wrong, the app keeps
  // working in local/guest mode and sign-in simply reports itself
  // as unavailable. The anon key is public by design — Row Level
  // Security is what protects user data.
  AuthService authService;
  CloudMoodLogService? cloudLogService;
  final bool supabaseAvailable = await SupabaseService.initialize();
  if (supabaseAvailable) {
    final SupabaseClient client = SupabaseService.client;
    authService = AuthService(backend: SupabaseAuthBackend(client));
    cloudLogService = CloudMoodLogService(SupabaseMoodLogCloudStore(client));
  } else {
    authService = AuthService();
  }

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): daily reminder disabled — notification plugin is not initialised, nothing scheduled.
  //   // Daily mood reminder (v1.0.0): initialise the local
  //   // notification plugin + timezone database before the app
  //   // starts. Best-effort and never throws — on platforms without
  //   // notifications (web) the reminder simply stays unavailable.
  //   await ReminderService.initialize();

  runApp(
    MoodWeatherApp(
      moodLogService: logService,
      profileService: profileService,
      authService: authService,
      cloudLogService: cloudLogService,
    ),
  );
}

/// Root of the Mood Weather App.
///
/// v2: onboarding (first launch) → app shell with bottom navigation
/// (Home / Log / Report / Settings). Phase 1: home screen + mood
/// system. Phase 2: animated weather. Phase 3: live Open-Meteo
/// weather + quote polish. Phase 4: interactions (tap ripple, tilt,
/// share card). Phase 5: daily mood log + weekly report. v2:
/// mockup-faithful liquid design, multi-page shell, onboarding,
/// personalised greetings, settings, custom icon, per-mood music /
/// Tilawat. v4.6: Supabase Auth + cloud mood-log sync (guest mode
/// keeps working exactly as before when logged out). v4.7: login
/// FIRST at launch (with "Continue as Guest"), then onboarding on
/// a single page, then the shell.
class MoodWeatherApp extends StatelessWidget {
  const MoodWeatherApp({
    super.key,
    this.moodLogService,
    this.profileService,
    this.weatherService,
    this.authService,
    this.cloudLogService,
  });

  /// Injectable for tests — production passes the Hive-backed log
  /// service opened in [main].
  final MoodLogService? moodLogService;

  /// Injectable for tests — production passes the Hive-backed
  /// profile service opened in [main].
  final UserProfileService? profileService;

  /// Injectable for tests — production leaves it null and the shell
  /// creates a real [WeatherService].
  final WeatherService? weatherService;

  /// Injectable for tests — production passes the [AuthService]
  /// built in [main]. Null in older tests: the app runs in guest
  /// mode and the Settings account card reports sign-in as
  /// unavailable.
  final AuthService? authService;

  /// Injectable for tests — production passes the cloud log service
  /// built in [main]. Null means mood logs stay local only.
  final CloudMoodLogService? cloudLogService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mood Weather',
      debugShowCheckedModeBanner: false,
      // v1.14.0 — cap system font scaling so a huge phone font
      // setting can never break cards or turn labels into
      // vertical one-letter columns. Layouts still grow with
      // text inside this safe range.
      builder: (context, child) {
        final MediaQueryData mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: MediaQuery.textScalerOf(context)
                .clamp(minScaleFactor: 0.85, maxScaleFactor: 1.15),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      // v1.12.1 — component themes so Material defaults can never
      // leak the light theme onto the app's dark glass surfaces
      // again. The entry-sheet tag chips rendered as near-white
      // pills with white text because RawChip paints its
      // translucent background over the light theme's canvas
      // surface; disabled buttons vanished the same way
      // (onSurface-38% text on a dark sheet ≈ 1:1). Every
      // default below is an opaque obsidian-glass colour that
      // stays readable on both dark and light mood scenes;
      // screens still override with mood colours where they
      // already do.
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
        chipTheme: const ChipThemeData(
          backgroundColor: Color(0xFF2A2F4A),
          selectedColor: Color(0xFF5B4B8A),
          checkmarkColor: Colors.white,
          labelStyle: TextStyle(color: Colors.white),
          side: BorderSide(color: Color(0x59FFFFFF)),
        ),
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: Color(0xFF1B1F32),
          contentTextStyle: TextStyle(color: Colors.white),
          actionTextColor: Color(0xFFC9B3EA),
        ),
        dialogTheme: const DialogThemeData(
          backgroundColor: Color(0xFF1B1F32),
          titleTextStyle: TextStyle(
            color: Color(0xFFF5F7FA),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          contentTextStyle: TextStyle(color: Color(0xFFC6CCDE)),
        ),
        timePickerTheme: const TimePickerThemeData(
          backgroundColor: Color(0xFF1B1F32),
          hourMinuteTextColor: Colors.white,
          hourMinuteColor: Color(0xFF2A2F4A),
          dialBackgroundColor: Color(0xFF232946),
          dialHandColor: Color(0xFFC9B3EA),
          dialTextColor: Colors.white,
          entryModeIconColor: Color(0xFFC6CCDE),
          dayPeriodTextColor: Colors.white,
          dayPeriodColor: Color(0xFF2A2F4A),
          helpTextStyle: TextStyle(color: Color(0xFFC6CCDE)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            disabledBackgroundColor: const Color(0xFF3A3F5C),
            disabledForegroundColor: Colors.white70,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            disabledBackgroundColor: const Color(0xFF3A3F5C),
            disabledForegroundColor: Colors.white70,
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            disabledForegroundColor: const Color(0xFF8A90A6),
          ),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: Color(0xFFC9B3EA),
        ),
        textSelectionTheme: const TextSelectionThemeData(
          selectionColor: Color(0x66C9B3EA),
          selectionHandleColor: Color(0xFF8B6FC0),
        ),
        tooltipTheme: const TooltipThemeData(
          decoration: BoxDecoration(
            color: Color(0xFF1B1F32),
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
          textStyle: TextStyle(color: Colors.white),
        ),
      ),
      home: _Root(
        moodLogService: moodLogService,
        profileService: profileService,
        weatherService: weatherService,
        authService: authService,
        cloudLogService: cloudLogService,
      ),
    );
  }
}

/// Picks the launch gate, onboarding, or the app shell.
///
/// v4.7 launch flow: login FIRST (with "Continue as Guest") →
/// onboarding on a single page (only when not done before) → app
/// shell. A signed-in user (session restored at startup) skips the
/// gate entirely; a returning user with onboarding done goes
/// straight to Home after the gate. Re-shows onboarding when the
/// user resets it from Settings.
///
/// v1.8.0: onboarding is per-account. A brand-new account (email
/// sign-up or first Google sign-in) always sees onboarding, even
/// on a device where a guest or another account already did it;
/// the same account never repeats it. Guests keep the original
/// per-device flag, unchanged.
class _Root extends StatefulWidget {
  const _Root({
    required this.moodLogService,
    required this.profileService,
    required this.weatherService,
    required this.authService,
    required this.cloudLogService,
  });

  final MoodLogService? moodLogService;
  final UserProfileService? profileService;
  final WeatherService? weatherService;
  final AuthService? authService;
  final CloudMoodLogService? cloudLogService;

  @override
  State<_Root> createState() => _RootState();
}

// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): app-lock lifecycle observer removed:
// class _RootState extends State<_Root> with WidgetsBindingObserver {
class _RootState extends State<_Root> {
  /// False until the user signs in or continues as a guest.
  bool _authDone = false;
  bool _showOnboarding = false;

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): app-lock state disabled.
  //   /// App Lock (v1.6.0): false until the user unlocks, when the
  //   /// lock is enabled in Settings. The lock screen sits BEFORE
  //   /// the login gate — a stranger holding the phone should not
  //   /// even reach sign-in.
  //   bool _unlocked = true;
  //
  //   /// When the app genuinely went to the background while
  //   /// unlocked (v1.15.0 lock-after grace). Auth-prompt lifecycle
  //   /// events never set this — the AppLockService guard covers
  //   /// them — and cold start always locks regardless.
  //   DateTime? _backgroundedAt;
  //
  //   /// The system-auth lifecycle guard lives in [AppLockService]
  //   /// so the lock screen and the Settings toggle share it. It
  //   /// covers the prompt itself plus the trailing lifecycle
  //   /// events Android can deliver after dismissal/unlock.

  /// Which auth form the launch gate shows. Starts at sign-in;
  /// switches to set-new-password when a password-reset link is
  /// opened while the gate is up.
  AuthMode _gateMode = AuthMode.signIn;

  StreamSubscription<AuthStateEvent>? _authSubscription;

  @override
  void initState() {
    super.initState();
    // Per-account onboarding migration (v1.8.0), once ever: a
    // restored session on a device where onboarding was already
    // done belongs to an existing user — seed their id so the
    // update does not send them through onboarding again. New
    // accounts created after this are never seeded; they always
    // see onboarding.
    final UserProfileService? profile = widget.profileService;
    final String? restoredUserId = widget.authService?.currentUser?.id;
    bool seededRestoredUser = false;
    if (profile != null && !profile.onboardingPerAccountMigrated) {
      if (profile.onboardingDone && restoredUserId != null) {
        seededRestoredUser = true;
        unawaited(profile.markOnboardingDoneForUser(restoredUserId));
      }
      unawaited(profile.setOnboardingPerAccountMigrated());
    }
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour disabled — no tour seeding.
    //     // Quick feature tour seeding (v1.9.0), once ever: a device
    //     // where onboarding was already done belongs to an existing
    //     // user — seed the tour as seen so the update does not
    //     // ambush them with a walkthrough (Settings → Replay App
    //     // Guide still runs it on demand). A brand-new user has not
    //     // done onboarding yet, so the tour stays unseen and runs
    //     // once when they first reach Home after onboarding.
    //     if (profile != null && !profile.appTourSeeded) {
    //       final bool existingUser =
    //           profile.onboardingDone ||
    //           (restoredUserId != null &&
    //               profile.onboardingDoneForUser(restoredUserId));
    //       if (existingUser) {
    //         unawaited(profile.setAppTourSeen());
    //       }
    //       unawaited(profile.setAppTourSeeded());
    //     }
    // First launch: onboarding, unless storage failed (then the app
    // opens directly — onboarding cannot be saved anyway). Signed
    // in: per-account (v1.8.0). Guest: the device flag, as before.
    _showOnboarding =
        profile != null &&
        (restoredUserId != null
            ? !(seededRestoredUser ||
                  profile.onboardingDoneForUser(restoredUserId))
            : !profile.onboardingDone);
    // Already signed in (session restored at startup) — or no auth
    // at all (older tests, Supabase unavailable) — skip the gate.
    _authDone = widget.authService == null || widget.authService!.isSignedIn;
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): app lock disabled — app opens straight to auth/home.
    //     // App Lock (v1.6.0): locked on launch when enabled; the lock
    //     // screen auto-prompts the system auth when it appears.
    //     _unlocked = !(widget.profileService?.appLockEnabled ?? false);
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): app-lock lifecycle observer disabled.
    // WidgetsBinding.instance.addObserver(this);
    _authSubscription = widget.authService?.authStateChanges.listen(
      _handleAuthEvent,
    );
  }

  @override
  void dispose() {
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): app-lock lifecycle observer disabled.
    // WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    super.dispose();
  }

  // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): app-lock background/resume locking disabled.
  //   /// App Lock (v1.6.0; lock-after grace v1.15.0): a genuine
  //   /// backgrounding re-locks the app — immediately, or after the
  //   /// chosen grace (30 sec / 5 min / 30 min) measured from the
  //   /// first genuine paused/hidden while unlocked. Returning
  //   /// within the grace shows no lock screen; returning after it
  //   /// locks. Cold start always locks (see initState).
  //   ///
  //   /// v1.14.0 loop fix preserved, tightened v1.15.1:
  //   /// paused/hidden caused by the biometric/PIN prompt itself
  //   /// (during the prompt, or within the 500 ms trailing window
  //   /// after dismissal) are ignored while
  //   /// [AppLockService.lifecycleGuardActive] is armed, so they
  //   /// can neither re-lock nor start the grace timer. A genuine
  //   /// backgrounding after that window — unlock → Home included —
  //   /// records/locks per the lock-after setting instead of being
  //   /// swallowed by the old 1500 ms fail-open guard.
  //   @override
  //   void didChangeAppLifecycleState(AppLifecycleState state) {
  //     if (state == AppLifecycleState.resumed) {
  //       AppLockService.noteAppResumed();
  //       final DateTime? backgroundedAt = _backgroundedAt;
  //       _backgroundedAt = null;
  //       if (backgroundedAt != null &&
  //           _unlocked &&
  //           (widget.profileService?.appLockEnabled ?? false)) {
  //         final Duration grace =
  //             widget.profileService!.appLockOptions.lockAfter.duration;
  //         if (DateTime.now().difference(backgroundedAt) >= grace) {
  //           setState(() => _unlocked = false);
  //         }
  //       }
  //       return;
  //     }
  //     if (state == AppLifecycleState.paused ||
  //         state == AppLifecycleState.hidden) {
  //       if ((widget.profileService?.appLockEnabled ?? false) &&
  //           !AppLockService.lifecycleGuardActive &&
  //           _unlocked) {
  //         final Duration grace =
  //             widget.profileService!.appLockOptions.lockAfter.duration;
  //         if (grace == Duration.zero) {
  //           _backgroundedAt = null;
  //           setState(() => _unlocked = false);
  //         } else {
  //           // First genuine backgrounding starts the clock; the
  //           // paired hidden/paused event must not restart it.
  //           _backgroundedAt ??= DateTime.now();
  //         }
  //       }
  //     }
  //   }
  //
  /// Reacts to auth state changes while the gate is up.
  void _handleAuthEvent(AuthStateEvent event) {
    if (!mounted) return;
    switch (event) {
      case AuthStateEvent.signedIn:
        // Sign-in from the gate, Settings, or a new account being
        // created (email sign-up / first Google sign-in): proceed
        // past the gate, and show onboarding when this account
        // has never completed it on this device (v1.8.0). The
        // same account signing back in skips it.
        final String? userId = widget.authService?.currentUser?.id;
        final bool needsOnboarding =
            widget.profileService != null &&
            userId != null &&
            !widget.profileService!.onboardingDoneForUser(userId);
        setState(() {
          _authDone = true;
          if (needsOnboarding) _showOnboarding = true;
        });
      case AuthStateEvent.passwordRecovery:
        // A reset link was opened while the gate is up: show the
        // "set a new password" form. When the user is already past
        // the gate, the app shell's own overlay handles this — the
        // gate must not pop back up mid-session.
        if (!_authDone) {
          setState(() => _gateMode = AuthMode.setNewPassword);
        }
      case AuthStateEvent.signedOut:
        // Deliberate no-op: signing out from Settings stays in the
        // app as a guest (v4.6 behaviour). The gate is launch-only.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // DISABLED 2026-12-13 (commented out per request; restore by uncommenting): app lock disabled — no lock gate before the login gate/home.
    //     // v1.6.0 — App Lock FIRST, before the login gate: the lock
    //     // protects the local journal, and a stranger holding the
    //     // phone should not even reach sign-in. Sign-in / guest mode
    //     // are untouched behind it.
    //     if (!_unlocked) {
    //       return AppLockScreen(
    //         options:
    //             widget.profileService?.appLockOptions ?? const AppLockOptions(),
    //         // Lockout recovery (v1.15.1): biometrics could not
    //         // answer and the device credential opened the app —
    //         // re-enable PIN/pattern in the saved options so the
    //         // next unlock is not a dead biometricOnly prompt.
    //         onBiometricRecovery: () {
    //           final UserProfileService? profile = widget.profileService;
    //           if (profile == null) return;
    //           unawaited(
    //             profile.setAppLockOptions(
    //               profile.appLockOptions.copyWith(deviceCredential: true),
    //             ),
    //           );
    //         },
    //         onUnlocked: () {
    //           _backgroundedAt = null;
    //           if (mounted) setState(() => _unlocked = true);
    //         },
    //       );
    //     }
    // v4.7 launch gate: not signed in → login first, with a
    // "Continue as Guest" escape on the same screen. The key
    // rebuilds the form when the gate switches to set-new-password.
    if (!_authDone && widget.authService != null) {
      return AuthScreen(
        key: ValueKey<AuthMode>(_gateMode),
        authService: widget.authService!,
        initialMode: _gateMode,
        onClose: () => setState(() => _authDone = true),
        onGuest: () => setState(() => _authDone = true),
      );
    }
    if (_showOnboarding && widget.profileService != null) {
      return OnboardingScreen(
        profileService: widget.profileService!,
        weatherService: widget.weatherService ?? WeatherService(),
        onDone: () {
          // Remember completion for this account too (v1.8.0), so
          // it never repeats for them; the device flag for the
          // guest flow is set inside the onboarding screen.
          final String? userId = widget.authService?.currentUser?.id;
          if (userId != null) {
            unawaited(widget.profileService!.markOnboardingDoneForUser(userId));
          }
          setState(() => _showOnboarding = false);
        },
      );
    }
    return AppShell(
      moodLogService: widget.moodLogService,
      profileService: widget.profileService,
      weatherService: widget.weatherService,
      authService: widget.authService,
      cloudLogService: widget.cloudLogService,
      onResetOnboarding: () async {
        // Reset the flags so the flow can run again, then show it.
        // The per-account record for the signed-in user goes too
        // (v1.8.0), so completion state stays consistent.
        await widget.profileService?.setOnboardingDone(false);
        final String? userId = widget.authService?.currentUser?.id;
        if (userId != null) {
          await widget.profileService?.clearOnboardingDoneForUser(userId);
        }
        if (mounted) setState(() => _showOnboarding = true);
      },
    );
  }
}
