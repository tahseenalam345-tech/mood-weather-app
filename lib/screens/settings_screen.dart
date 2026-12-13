// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Settings page disabled; settings stay at code defaults (see app_shell.dart). Sign-out moved to the app-bar corner icon; WeatherAPI key entry stays here, commented out.
// The entire original implementation is preserved below as comments. Nothing was deleted;
// import 'dart:convert';
//
// import 'package:material_ui/material_ui.dart';
// import 'package:package_info_plus/package_info_plus.dart';
// import 'package:share_plus/share_plus.dart';
//
// import '../models/mood.dart';
// import '../services/ambient_sound_service.dart';
// import '../services/app_lock_service.dart';
// import '../services/auth_service.dart';
// import '../services/home_widget_service.dart';
// import '../services/mood_log_service.dart';
// import '../services/reminder_service.dart';
// import '../services/supabase_service.dart';
// import '../services/user_profile_service.dart';
// import '../services/wallpaper_service.dart';
// import '../services/weather_service.dart';
// import '../services/weekly_report.dart';
// import '../theme/app_fonts.dart';
// import '../theme/mood_theme.dart';
// import '../widgets/city_search_sheet.dart';
// import 'auth_screen.dart';
//
// /// Settings page (v1.0.0 — full redesign).
// ///
// /// A calm, official, flagship settings page with its OWN static
// /// background — a deep serene liquid-silk / frosted twilight-slate
// /// gradient (#11131F → #1B1F32 → #151828) with soft silver-indigo
// /// radial light. It is deliberately INDEPENDENT from the Home mood
// /// and the Weather condition: the shell paints no mood scene
// /// underneath this tab, and this screen takes no theme from the
// /// mood (the [theme] parameter is kept only so older call sites
// /// keep compiling).
// ///
// /// Borderless elegance: no hard dividers between rows — settings
// /// live in soft borderless frosted-glass cards (white 0.06,
// /// blur 18, radius 22) with generous spacing.
// ///
// /// Every control is REAL — wired to Hive, the ambient service,
// /// Supabase, or the local-notification scheduler. There are no
// /// decorative toggles and no fake rows.
// class SettingsScreen extends StatefulWidget {
//   const SettingsScreen({
//     super.key,
//     required this.profileService,
//     required this.audioChoice,
//     required this.onAudioChoice,
//     required this.onCitySelected,
//     required this.onUseMyLocation,
//     required this.onUseDefault,
//     required this.onResetOnboarding,
//     required this.weatherService,
//     this.theme,
//     this.authService,
//     this.onOpenAuth,
//     this.ambientService,
//     this.onToggleAmbientMuted,
//     this.onAmbientVolumeChanged,
//     this.temperatureUnit = TemperatureUnit.celsius,
//     this.onTempUnitChanged,
//     this.moodLogService,
//     this.onReplayTour,
//     this.currentMood = Mood.khush,
//     this.setupRevision = 0,
//   });
//
//   final UserProfileService? profileService;
//   final AudioChoice audioChoice;
//   final ValueChanged<AudioChoice> onAudioChoice;
//   final ValueChanged<CityResult> onCitySelected;
//   final VoidCallback onUseMyLocation;
//   final VoidCallback onUseDefault;
//   final VoidCallback? onResetOnboarding;
//   final WeatherService weatherService;
//
//   /// Retained for API compatibility only (v1.0.0): the screen is
//   /// intentionally independent of the mood theme and never reads
//   /// this. The shell still passes it.
//   final MoodTheme? theme;
//
//   /// Auth service (v4.6). Null in older tests: the account card
//   /// reports sign-in as unavailable.
//   final AuthService? authService;
//
//   /// Opens the auth screen overlay (v4.6) in the given mode.
//   final ValueChanged<AuthMode>? onOpenAuth;
//
//   /// Ambient soundscape service (v1.0.0): the mute toggle here
//   /// reads and drives the SAME mute state as the AppBar speaker
//   /// button, and the volume slider drives this player's volume.
//   final AmbientSoundService? ambientService;
//
//   /// Flips the ambient mute (owned by the shell, which persists
//   /// it). Null when no ambient service is wired in.
//   final VoidCallback? onToggleAmbientMuted;
//
//   /// Applies + persists a new ambient volume (owned by the shell).
//   final ValueChanged<double>? onAmbientVolumeChanged;
//
//   /// Temperature unit (v1.0.0): the shell owns it and passes it
//   /// to the Weather tab + Home pill, so a change here converts
//   /// every temperature in the app at once.
//   final TemperatureUnit temperatureUnit;
//
//   /// Called when the unit toggle moves (shell persists + rebuilds).
//   final ValueChanged<TemperatureUnit>? onTempUnitChanged;
//
//   /// Mood log (v1.0.0): the Export action builds its CSV from
//   /// this. Null means export reports itself unavailable.
//   final MoodLogService? moodLogService;
//
//   /// Replays the quick feature tour (v1.9.0): the shell jumps
//   /// to Home and runs the spotlight walkthrough again. Null in
//   /// older tests — the row then does nothing.
//   final VoidCallback? onReplayTour;
//
//   /// Currently selected Home mood (v1.10.0): the manual
//   /// "Set current mood as wallpaper" button acts on this mood,
//   /// whether Wallpaper Sync is on or off.
//   final Mood currentMood;
//
//   /// Bumped by the shell when the first-run setup sheet closes
//   /// (v1.12.0): reminder / wallpaper / city choices were written
//   /// straight to the profile, so this screen re-mirrors them
//   /// instead of showing stale toggles. Gated on the revision so
//   /// ordinary shell rebuilds can never revert a toggle the user
//   /// is flipping here.
//   final int setupRevision;
//
//   @override
//   State<SettingsScreen> createState() => _SettingsScreenState();
// }
//
// class _SettingsScreenState extends State<SettingsScreen> {
//   /// App version, read from pubspec at runtime (v1.0.0) — never
//   /// hardcoded. Falls back to '1.0.0' if the platform call fails.
//   String _version = '1.0.0';
//
//   late final TextEditingController _nameController;
//   late final TextEditingController _apiKeyController;
//   bool _showApiKey = false;
//
//   /// Local mirror of the shell-owned temperature unit, so the
//   /// segmented control updates instantly. Synced back from the
//   /// widget in [didUpdateWidget].
//   late TemperatureUnit _tempUnit;
//
//   /// Ambient volume slider value (v1.0.0). Mirrors the service's
//   /// live volume; the shell persists each change.
//   late double _volume;
//
//   /// Daily mood reminder state (v1.0.0), persisted in Hive.
//   late bool _reminderEnabled;
//   late TimeOfDay _reminderTime;
//
//   /// App Lock state (v1.6.0), persisted in Hive. The toggle only
//   /// ever flips after a successful auth (see
//   /// [_setAppLockEnabled]).
//   late bool _appLockEnabled;
//
//   /// App Lock unlock methods + lock-after timing (v1.15.0),
//   /// persisted in Hive. Meaningful only while the lock is on.
//   late AppLockOptions _appLockOptions;
//
//   /// Device biometric report for the method toggles; null while
//   /// the platform check is still running.
//   AppLockAvailability? _appLockAvailability;
//
//   /// True while an App Lock auth prompt/change is in flight, so
//   /// toggles cannot stack prompts.
//   bool _appLockBusy = false;
//
//   /// Wallpaper Sync state (v1.10.0), persisted in Hive. ON by
//   /// default since v1.11.0 (only an explicitly stored OFF is
//   /// off); [_wallpaperTarget] picks Home / Lock / Both.
//   late bool _wallpaperSyncEnabled;
//   late WallpaperTarget _wallpaperTarget;
//
//   /// True while the manual wallpaper button is applying, so a
//   /// double-tap cannot stack two sets.
//   bool _settingWallpaper = false;
//
//   @override
//   void initState() {
//     super.initState();
//     final UserProfileService? profile = widget.profileService;
//     _nameController = TextEditingController(text: profile?.name ?? '');
//     _apiKeyController = TextEditingController(
//       text: profile?.weatherApiKey ?? '',
//     );
//     _tempUnit = widget.temperatureUnit;
//     _volume =
//         widget.ambientService?.volume ??
//         profile?.ambientVolume ??
//         AmbientSoundService.targetVolume;
//     _reminderEnabled = profile?.reminderEnabled ?? false;
//     final (int, int) reminderTime = profile?.reminderTime ?? (20, 30);
//     _reminderTime = TimeOfDay(hour: reminderTime.$1, minute: reminderTime.$2);
//     _appLockEnabled = profile?.appLockEnabled ?? false;
//     _appLockOptions = profile?.appLockOptions ?? const AppLockOptions();
//     _loadAppLockAvailability();
//     _wallpaperSyncEnabled = profile?.wallpaperSyncEnabled ?? true;
//     _wallpaperTarget = profile?.wallpaperTarget ?? WallpaperTarget.both;
//     _loadVersion();
//   }
//
//   @override
//   void didUpdateWidget(SettingsScreen oldWidget) {
//     super.didUpdateWidget(oldWidget);
//     if (widget.temperatureUnit != _tempUnit) {
//       setState(() => _tempUnit = widget.temperatureUnit);
//     }
//     // First-run setup (v1.12.0) writes reminder / wallpaper
//     // choices straight to the profile while this screen already
//     // exists in the shell's IndexedStack: mirror them here so
//     // Settings never shows a stale toggle. Direct assignment —
//     // build() runs right after didUpdateWidget.
//     final UserProfileService? profile = widget.profileService;
//     if (profile != null && widget.setupRevision != oldWidget.setupRevision) {
//       _reminderEnabled = profile.reminderEnabled;
//       final (int, int) reminderTime = profile.reminderTime;
//       _reminderTime = TimeOfDay(hour: reminderTime.$1, minute: reminderTime.$2);
//       _wallpaperSyncEnabled = profile.wallpaperSyncEnabled;
//       _wallpaperTarget = profile.wallpaperTarget;
//       _appLockEnabled = profile.appLockEnabled;
//       _appLockOptions = profile.appLockOptions;
//     }
//   }
//
//   @override
//   void dispose() {
//     _nameController.dispose();
//     _apiKeyController.dispose();
//     super.dispose();
//   }
//
//   Future<void> _loadAppLockAvailability() async {
//     final AppLockAvailability availability =
//         await AppLockService.availability();
//     if (!mounted) return;
//     setState(() => _appLockAvailability = availability);
//   }
//
//   Future<void> _loadVersion() async {
//     try {
//       final PackageInfo info = await PackageInfo.fromPlatform();
//       if (!mounted) return;
//       setState(() => _version = info.version);
//     } catch (_) {
//       // Keep the '1.0.0' fallback — the footer never shows a
//       // blank or a wrong version.
//     }
//   }
//
//   void _snack(String message) {
//     if (!mounted) return;
//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(SnackBar(content: Text(message)));
//   }
//
//   // ------------------------------------------------------------------
//   // Wallpaper Sync (v1.10.0)
//   // ------------------------------------------------------------------
//
//   Future<void> _setWallpaperSyncEnabled(bool enabled) async {
//     setState(() => _wallpaperSyncEnabled = enabled);
//     await widget.profileService?.setWallpaperSyncEnabled(enabled);
//     if (enabled) {
//       _snack(
//         'Wallpaper sync on — changing mood will update '
//         'your wallpaper.',
//       );
//     }
//   }
//
//   Future<void> _setWallpaperTarget(WallpaperTarget target) async {
//     setState(() => _wallpaperTarget = target);
//     await widget.profileService?.setWallpaperTarget(target);
//   }
//
//   /// Manual one-shot: sets the currently selected mood as the
//   /// wallpaper right now, whether sync is on or off.
//   Future<void> _setCurrentMoodAsWallpaper() async {
//     if (_settingWallpaper) return;
//     setState(() => _settingWallpaper = true);
//     final WallpaperResult result = await const WallpaperService().setWallpaper(
//       widget.currentMood,
//       _wallpaperTarget,
//     );
//     if (!mounted) return;
//     setState(() => _settingWallpaper = false);
//     _snack(result.message);
//   }
//
//   // ------------------------------------------------------------------
//   // Profile
//   // ------------------------------------------------------------------
//
//   /// The name shown in the hero: the saved profile name, or
//   /// "Tahseen" when none was entered yet.
//   String get _displayName {
//     final String name = (widget.profileService?.name ?? '').trim();
//     return name.isEmpty ? 'Tahseen' : name;
//   }
//
//   String _initials(String name) {
//     final List<String> parts = name
//         .trim()
//         .split(RegExp(r'\s+'))
//         .where((s) => s.isNotEmpty)
//         .toList();
//     if (parts.isEmpty) return 'T';
//     if (parts.length == 1) return parts.first[0].toUpperCase();
//     return (parts.first[0] + parts.last[0]).toUpperCase();
//   }
//
//   void _openEditProfile() {
//     _nameController.text = widget.profileService?.name ?? '';
//     _showSheet(
//       title: 'Edit Profile',
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.stretch,
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           const Text(
//             'Your name is used for greetings on the Home screen. '
//             'It is saved on this device, and — when you are signed '
//             'in — on your cloud profile too.',
//             style: TextStyle(color: _kSubtitle, fontSize: 13, height: 1.5),
//           ),
//           const SizedBox(height: 16),
//           TextField(
//             controller: _nameController,
//             cursorColor: Colors.white70,
//             textCapitalization: TextCapitalization.words,
//             style: AppFonts.jakarta(color: _kTitle, fontSize: 16),
//             decoration: InputDecoration(
//               hintText: 'Tahseen',
//               hintStyle: AppFonts.jakarta(color: _kFaint),
//               filled: true,
//               fillColor: Colors.white.withValues(alpha: 0.08),
//               border: OutlineInputBorder(
//                 borderRadius: BorderRadius.circular(14),
//                 borderSide: BorderSide.none,
//               ),
//             ),
//           ),
//           const SizedBox(height: 16),
//           _SheetButton(
//             label: 'Save name',
//             onTap: () async {
//               final String name = _nameController.text.trim();
//               await widget.profileService?.setName(name);
//               await _syncNameToCloud(name);
//               if (!mounted) return;
//               Navigator.of(context).pop();
//               _snack(name.isEmpty ? 'Name cleared.' : 'Saved — hello, $name.');
//               setState(() {});
//             },
//           ),
//         ],
//       ),
//     );
//   }
//
//   /// Best-effort cloud save of the display name: the `profiles`
//   /// row created at sign-up (v4.6 migration). Hive already holds
//   /// the name, so a cloud failure changes nothing locally.
//   Future<void> _syncNameToCloud(String name) async {
//     try {
//       final AuthService? auth = widget.authService;
//       final String? userId = auth?.currentUser?.id;
//       if (auth == null || !auth.isSignedIn || userId == null) return;
//       if (!SupabaseService.isAvailable) return;
//       await SupabaseService.client
//           .from('profiles')
//           .update(<String, dynamic>{'display_name': name})
//           .eq('id', userId);
//     } catch (_) {
//       // Hive is the source of truth; the cloud row retries on
//       // the next edit.
//     }
//   }
//
//   Future<void> _confirmSignOut() async {
//     final bool? confirmed = await showDialog<bool>(
//       context: context,
//       builder: (context) => AlertDialog(
//         backgroundColor: const Color(0xFF1B1F32),
//         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
//         title: Text(
//           'Sign out?',
//           maxLines: 2,
//           overflow: TextOverflow.ellipsis,
//           style: AppFonts.jakarta(
//             color: _kTitle,
//             fontSize: 18,
//             fontWeight: FontWeight.w700,
//           ),
//         ),
//         content: Text(
//           'Your moods stay saved on this device. Cloud sync pauses '
//           'until you sign in again.',
//           style: AppFonts.jakarta(color: _kSubtitle, fontSize: 14, height: 1.5),
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.of(context).pop(false),
//             child: const Text(
//               'Cancel',
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: TextStyle(color: _kSubtitle),
//             ),
//           ),
//           TextButton(
//             onPressed: () => Navigator.of(context).pop(true),
//             child: const Text(
//               'Sign out',
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: TextStyle(color: Color(0xFFFF8A80)),
//             ),
//           ),
//         ],
//       ),
//     );
//     if (confirmed != true) return;
//     await widget.authService?.signOut();
//     if (!mounted) return;
//     _snack('Signed out — you are browsing as a guest.');
//     setState(() {});
//   }
//
//   // ------------------------------------------------------------------
//   // City
//   // ------------------------------------------------------------------
//
//   /// The real saved default city: the Weather tab's last city
//   /// wins, then the onboarding city, then Kharian.
//   String get _defaultCityLabel {
//     final CityResult? last = widget.profileService?.weatherLastCity;
//     if (last != null) {
//       return last.country.isEmpty ? last.name : '${last.name}, ${last.country}';
//     }
//     final String city = widget.profileService?.cityName ?? '';
//     if (city.isNotEmpty) return city;
//     return 'Kharian, Pakistan';
//   }
//
//   void _openCitySearch() {
//     showModalBottomSheet<void>(
//       context: context,
//       isScrollControlled: true,
//       useSafeArea: true,
//       backgroundColor: Colors.transparent,
//       builder: (context) => CitySearchSheet(
//         service: widget.weatherService,
//         onCitySelected: (CityResult city) async {
//           await widget.profileService?.setCity(
//             name: city.name,
//             latitude: city.latitude,
//             longitude: city.longitude,
//           );
//           // The Weather tab follows immediately: its last city +
//           // recents are updated, and the shell's city callback
//           // reloads the live weather for the new city.
//           await widget.profileService?.addWeatherSavedCity(city);
//           await widget.profileService?.setWeatherLastCity(city);
//           widget.onCitySelected(city);
//           if (mounted) setState(() {});
//         },
//         onUseMyLocation: widget.onUseMyLocation,
//         onUseDefault: widget.onUseDefault,
//       ),
//     );
//   }
//
//   // ------------------------------------------------------------------
//   // Temperature unit
//   // ------------------------------------------------------------------
//
//   Future<void> _setTempUnit(TemperatureUnit unit) async {
//     if (unit == _tempUnit) return;
//     setState(() => _tempUnit = unit);
//     widget.onTempUnitChanged?.call(unit);
//   }
//
//   // ------------------------------------------------------------------
//   // Home Screen Widget (v1.11.0)
//   // ------------------------------------------------------------------
//
//   /// Asks the launcher to pin the Mood Weather widget. When the
//   /// launcher cannot (older Android / OEM launcher), say plainly
//   /// how to add it by hand — Android never lets an app place a
//   /// widget silently.
//   Future<void> _addHomeWidget() async {
//     final bool prompted = await HomeWidgetService.requestPin();
//     if (!mounted) return;
//     _snack(
//       prompted
//           ? 'Follow the prompt to place the widget.'
//           : 'Long-press your home screen → Widgets → '
//                 'Mood Weather to add it.',
//     );
//   }
//
//   // ------------------------------------------------------------------
//   // Daily mood reminder
//   // ------------------------------------------------------------------
//
//   Future<void> _setReminderEnabled(bool enabled) async {
//     final UserProfileService? profile = widget.profileService;
//     // Capture the label before any await (the lint forbids
//     // BuildContext use across async gaps).
//     final String timeLabel = _reminderTime.format(context);
//     if (enabled) {
//       // The OS permission is the gate: without it nothing can
//       // ever fire, so ask first and stay off when denied.
//       final bool granted = await ReminderService.requestPermission();
//       if (!granted) {
//         // The toggle stays off — it always reflects reality —
//         // with a plain explanation and, on Android, a direct
//         // route to the app's notification settings (the runtime
//         // dialog will not show again after a denial).
//         if (!mounted) return;
//         final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
//         messenger.hideCurrentSnackBar();
//         messenger.showSnackBar(
//           SnackBar(
//             content: const Text(
//               'Notifications are blocked for Mood Weather. '
//               'Allow them in app settings, then turn the '
//               'reminder on again.',
//             ),
//             duration: const Duration(seconds: 8),
//             action: ReminderService.canOpenAppSettings
//                 ? SnackBarAction(
//                     label: 'Open settings',
//                     onPressed: () async {
//                       final bool opened =
//                           await ReminderService.openAppSettings();
//                       if (!opened && mounted) {
//                         _snack(
//                           'Open your phone Settings → Apps → '
//                           'Mood Weather → Notifications and '
//                           'allow notifications.',
//                         );
//                       }
//                     },
//                   )
//                 : null,
//           ),
//         );
//         return;
//       }
//       final bool scheduled = await ReminderService.scheduleDaily(
//         _reminderTime,
//         // v1.6.0 — composed from the latest known weather at
//         // schedule time; the shell re-composes it on every launch
//         // once fresh weather loads.
//         snapshot: profile?.lastReminderWeather,
//       );
//       if (!scheduled) {
//         _snack('Could not schedule the reminder on this device.');
//         return;
//       }
//       await profile?.setReminderEnabled(true);
//       if (!mounted) return;
//       setState(() => _reminderEnabled = true);
//       _snack('Reminder set — every day at $timeLabel.');
//     } else {
//       await ReminderService.cancel();
//       await profile?.setReminderEnabled(false);
//       if (!mounted) return;
//       setState(() => _reminderEnabled = false);
//       _snack('Daily reminder turned off.');
//     }
//   }
//
//   Future<void> _pickReminderTime() async {
//     final TimeOfDay? picked = await showTimePicker(
//       context: context,
//       initialTime: _reminderTime,
//     );
//     if (picked == null) return;
//     // No BuildContext formatting here: the method already awaited
//     // the picker, so build the label from the parts directly.
//     final String pickedLabel =
//         '${picked.hourOfPeriod}:${picked.minute.toString().padLeft(2, '0')} '
//         '${picked.period == DayPeriod.am ? 'AM' : 'PM'}';
//     await widget.profileService?.setReminderTime(picked.hour, picked.minute);
//     setState(() => _reminderTime = picked);
//     if (_reminderEnabled) {
//       final bool scheduled = await ReminderService.scheduleDaily(
//         picked,
//         // v1.6.0 — re-composed from the latest known weather.
//         snapshot: widget.profileService?.lastReminderWeather,
//       );
//       if (!scheduled) {
//         _snack('Could not reschedule the reminder on this device.');
//         return;
//       }
//       _snack('Reminder moved to $pickedLabel.');
//     }
//   }
//
//   // ------------------------------------------------------------------
//   // Privacy & App Lock (v1.6.0)
//   // ------------------------------------------------------------------
//
//   /// Auth proof with biometricOnly lockout recovery (v1.15.1):
//   /// when the saved options are biometric-only but no biometric
//   /// is enrolled/available — or the prompt reports a permanent
//   /// biometric failure (Android lockout, broken sensor) — fall
//   /// back to the device credential and re-enable PIN/pattern in
//   /// the saved options, instead of retrying a dead prompt
//   /// forever. Returns (ok, recovered). When biometrics work,
//   /// the biometricOnly prompt is unchanged.
//   Future<(bool, bool)> _authenticateWithRecovery(
//     AppLockOptions options,
//   ) async {
//     if (!options.biometricOnly) {
//       return (await AppLockService.authenticate(options: options), false);
//     }
//     final AppLockAvailability availability =
//         _appLockAvailability ?? await AppLockService.availability();
//     if (mounted) setState(() => _appLockAvailability = availability);
//     if (!availability.hasAnyBiometric || !availability.canCheckBiometrics) {
//       final bool ok = await AppLockService.authenticate(
//         options: options,
//         biometricOnlyOverride: false,
//       );
//       if (ok) await _persistCredentialRecovery();
//       return (ok, ok);
//     }
//     final AppLockAuthResult result =
//         await AppLockService.authenticateDetailed(options: options);
//     if (result == AppLockAuthResult.biometricUnavailable) {
//       final bool ok = await AppLockService.authenticate(
//         options: options,
//         biometricOnlyOverride: false,
//       );
//       if (ok) await _persistCredentialRecovery();
//       return (ok, ok);
//     }
//     return (result == AppLockAuthResult.success, false);
//   }
//
//   Future<void> _persistCredentialRecovery() async {
//     _appLockOptions = _appLockOptions.copyWith(deviceCredential: true);
//     await widget.profileService?.setAppLockOptions(_appLockOptions);
//     if (mounted) setState(() {});
//   }
//
//   /// Turning the lock ON or OFF both need a successful auth
//   /// first: nobody else holding the phone can switch it. A
//   /// device with no biometrics and no PIN / pattern keeps the
//   /// toggle off and says so plainly.
//   Future<void> _setAppLockEnabled(bool enabled) async {
//     if (enabled == _appLockEnabled || _appLockBusy) return;
//     _appLockBusy = true;
//     try {
//       if (enabled) {
//         final AppLockAvailability availability =
//             _appLockAvailability ?? await AppLockService.availability();
//         if (!mounted) return;
//         setState(() => _appLockAvailability = availability);
//         if (!availability.deviceSupported) {
//           _snack(
//             'This device has no fingerprint, face or PIN set '
//             'up, so App Lock can’t be turned on.',
//           );
//           return;
//         }
//         // Stored options may be biometric-only from a previous
//         // period while no biometric is enrolled any more (or
//         // biometrics are locked out): recover via the device
//         // credential and re-enable it in the saved options, so
//         // turning the lock on can never lock the user out.
//         final (bool ok, bool biometricUnavailable) =
//             await _authenticateWithRecovery(_appLockOptions);
//         if (!ok) {
//           _snack('App Lock stays off — unlock to change it.');
//           return;
//         }
//         await widget.profileService?.setAppLockEnabled(true);
//         if (!mounted) return;
//         setState(() => _appLockEnabled = true);
//         _snack(
//           biometricUnavailable
//               ? 'App Lock on — PIN / pattern was re-enabled '
//                     'because no fingerprint or face is set up.'
//               : 'App Lock on — Mood Weather will ask you to '
//                     'unlock when it opens.',
//         );
//       } else {
//         // Turning OFF gets the same lockout recovery as the
//         // lock screen (v1.15.1): a dead biometricOnly prompt
//         // must not trap the user with clear-data as the only
//         // escape.
//         final (bool ok, bool recovered) = await _authenticateWithRecovery(
//           _appLockOptions,
//         );
//         if (!ok) {
//           _snack('Still locked — unlock to turn App Lock off.');
//           return;
//         }
//         if (recovered) {
//           _snack(
//             'Biometrics aren’t available — PIN / pattern was '
//             're-enabled in App Lock options.',
//           );
//         }
//         await widget.profileService?.setAppLockEnabled(false);
//         if (!mounted) return;
//         setState(() => _appLockEnabled = false);
//         _snack('App Lock turned off.');
//       }
//     } finally {
//       _appLockBusy = false;
//       if (mounted) setState(() {});
//     }
//   }
//
//   /// Saves new App Lock options after a successful auth.
//   /// Changing unlock methods or lock-after timing is a security
//   /// change, so it needs the same proof as toggling the lock.
//   /// Turning PIN/pattern off additionally proves a biometric
//   /// unlock works first (biometricOnly prompt), so the user can
//   /// never switch themselves into a lockout.
//   Future<void> _saveAppLockOptions(AppLockOptions candidateIn) async {
//     AppLockOptions candidate = candidateIn;
//     if (!_appLockEnabled || _appLockBusy) return;
//     if (candidate.fingerprint == _appLockOptions.fingerprint &&
//         candidate.face == _appLockOptions.face &&
//         candidate.deviceCredential == _appLockOptions.deviceCredential &&
//         candidate.lockAfter == _appLockOptions.lockAfter) {
//       return;
//     }
//     if (candidate.enabledMethodCount == 0) {
//       _snack('Keep at least one unlock method on.');
//       return;
//     }
//     final bool turningPinOff =
//         _appLockOptions.deviceCredential && !candidate.deviceCredential;
//     if (turningPinOff) {
//       final AppLockAvailability availability =
//           _appLockAvailability ?? await AppLockService.availability();
//       if (!mounted) return;
//       setState(() => _appLockAvailability = availability);
//       if (!availability.hasAnyBiometric) {
//         _snack(
//           'No fingerprint or face is set up on this device, so '
//           'PIN / pattern has to stay on.',
//         );
//         return;
//       }
//     }
//     _appLockBusy = true;
//     try {
//       // The PIN-off proof must stay biometricOnly (that is the
//       // point of the proof); every other options change gets
//       // lockout recovery, so re-enabling PIN from a broken
//       // biometricOnly state is always possible (v1.15.1).
//       final (bool ok, bool recovered) = turningPinOff
//           ? (await AppLockService.authenticate(options: candidate), false)
//           : await _authenticateWithRecovery(_appLockOptions);
//       if (ok && recovered && !candidate.deviceCredential) {
//         // Recovery re-enabled PIN/pattern; the candidate was
//         // built from the pre-recovery options and must not
//         // overwrite that back to a broken biometricOnly state.
//         candidate = candidate.copyWith(deviceCredential: true);
//       }
//       if (!ok) {
//         _snack('App Lock options unchanged — unlock to change them.');
//         return;
//       }
//       await widget.profileService?.setAppLockOptions(candidate);
//       if (!mounted) return;
//       setState(() => _appLockOptions = candidate);
//     } finally {
//       _appLockBusy = false;
//       if (mounted) setState(() {});
//     }
//   }
//
//   String _biometricSubtitle({
//     required bool specificAvailable,
//     required String availableText,
//     required String unavailableText,
//   }) {
//     final AppLockAvailability? availability = _appLockAvailability;
//     if (availability == null) return 'Checking this device…';
//     if (specificAvailable) return availableText;
//     if (availability.hasAnyBiometric && !availability.sensorIdentityKnown) {
//       // Android reports only strong/weak, never which sensor.
//       return 'Android reports biometrics, but not which sensor';
//     }
//     return unavailableText;
//   }
//
//   bool get _biometricToggleEnabled {
//     final AppLockAvailability? availability = _appLockAvailability;
//     return _appLockEnabled &&
//         !_appLockBusy &&
//         availability != null &&
//         availability.hasAnyBiometric;
//   }
//
//   /// Per-sensor hardware awareness (v1.15.1): where the
//   /// platform names the sensors, an absent sensor's toggle is
//   /// disabled and shows off. Android names none (strong/weak
//   /// only), so both toggles key off any-biometric there, with
//   /// the plain note under the rows.
//   bool _sensorToggleEnabled(bool specificAvailable) {
//     final AppLockAvailability? availability = _appLockAvailability;
//     if (availability != null && availability.sensorIdentityKnown) {
//       return _appLockEnabled && !_appLockBusy && specificAvailable;
//     }
//     return _biometricToggleEnabled;
//   }
//
//   bool _sensorToggleValue(bool optionOn, bool specificAvailable) {
//     final AppLockAvailability? availability = _appLockAvailability;
//     if (availability == null) return false;
//     if (availability.sensorIdentityKnown) {
//       return optionOn && specificAvailable;
//     }
//     return optionOn && availability.hasAnyBiometric;
//   }
//
//   Widget _appLockSwitch({
//     required bool value,
//     required bool enabled,
//     required ValueChanged<bool> onChanged,
//   }) {
//     return Switch(
//       value: value,
//       onChanged: enabled ? onChanged : null,
//       activeThumbColor: const Color(0xFFB7C3F5),
//       activeTrackColor: const Color(0xFF4A5578),
//       inactiveThumbColor: const Color(0xFF9AA3B8),
//       inactiveTrackColor: Colors.white.withValues(alpha: 0.28),
//     );
//   }
//
//   /// Lock-after selector: Immediately / 30 sec / 5 min / 30 min.
//   /// Two-by-two on narrow phones, one row when there is room —
//   /// labels never squeeze or overflow.
//   Widget _lockAfterSelector() {
//     return LayoutBuilder(
//       builder: (context, constraints) {
//         final bool twoByTwo = constraints.maxWidth < 520;
//         final double itemWidth = twoByTwo
//             ? (constraints.maxWidth - 8) / 2
//             : (constraints.maxWidth - 24) / 4;
//         return Wrap(
//           spacing: 8,
//           runSpacing: 8,
//           children: [
//             for (final AppLockAfter option in AppLockAfter.values)
//               SizedBox(
//                 width: itemWidth,
//                 child: GestureDetector(
//                   onTap: _appLockEnabled && !_appLockBusy
//                       ? () => _saveAppLockOptions(
//                           _appLockOptions.copyWith(lockAfter: option),
//                         )
//                       : null,
//                   child: AnimatedContainer(
//                     duration: const Duration(milliseconds: 180),
//                     padding: const EdgeInsets.symmetric(
//                       horizontal: 6,
//                       vertical: 9,
//                     ),
//                     decoration: BoxDecoration(
//                       color: option == _appLockOptions.lockAfter
//                           ? Colors.white.withValues(alpha: 0.92)
//                           : Colors.white.withValues(alpha: 0.08),
//                       borderRadius: BorderRadius.circular(11),
//                     ),
//                     child: Text(
//                       option.label,
//                       maxLines: 1,
//                       overflow: TextOverflow.ellipsis,
//                       textAlign: TextAlign.center,
//                       style: AppFonts.jakarta(
//                         color: option == _appLockOptions.lockAfter
//                             ? const Color(0xFF11131F)
//                             : const Color(0xFFB9C1D6),
//                         fontSize: 12.5,
//                         fontWeight: FontWeight.w700,
//                       ),
//                     ),
//                   ),
//                 ),
//               ),
//           ],
//         );
//       },
//     );
//   }
//
//   // ------------------------------------------------------------------
//   // Weather API key
//   // ------------------------------------------------------------------
//
//   void _openApiKeySheet() {
//     _apiKeyController.text = widget.profileService?.weatherApiKey ?? '';
//     _showSheet(
//       title: 'Weather API Key',
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.stretch,
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           const Text(
//             'Optional — the Weather tab already works live with '
//             'free Open-Meteo. Paste a WeatherAPI.com key to switch '
//             'providers; leave it empty to keep Open-Meteo. The key '
//             'is stored on this device only, never in the app code.',
//             style: TextStyle(color: _kSubtitle, fontSize: 13, height: 1.5),
//           ),
//           const SizedBox(height: 16),
//           TextField(
//             controller: _apiKeyController,
//             cursorColor: Colors.white70,
//             obscureText: !_showApiKey,
//             enableSuggestions: false,
//             autocorrect: false,
//             style: AppFonts.jakarta(color: _kTitle, fontSize: 15),
//             decoration: InputDecoration(
//               hintText: 'WeatherAPI.com key (optional)',
//               hintStyle: AppFonts.jakarta(color: _kFaint),
//               filled: true,
//               fillColor: Colors.white.withValues(alpha: 0.08),
//               border: OutlineInputBorder(
//                 borderRadius: BorderRadius.circular(14),
//                 borderSide: BorderSide.none,
//               ),
//               suffixIcon: IconButton(
//                 icon: Icon(
//                   _showApiKey
//                       ? Icons.visibility_off_outlined
//                       : Icons.visibility_outlined,
//                   color: _kFaint,
//                 ),
//                 onPressed: () => setState(() => _showApiKey = !_showApiKey),
//               ),
//             ),
//           ),
//           const SizedBox(height: 16),
//           _SheetButton(
//             label: 'Save API key',
//             onTap: () async {
//               final String key = _apiKeyController.text.trim();
//               await widget.profileService?.setWeatherApiKey(key);
//               if (!mounted) return;
//               Navigator.of(context).pop();
//               _snack(
//                 key.isEmpty
//                     ? 'Weather API key cleared — using Open-Meteo.'
//                     : 'Weather API key saved on this device.',
//               );
//               setState(() {});
//             },
//           ),
//           const SizedBox(height: 10),
//           _SheetButton(
//             label: 'Reset to default (Open-Meteo)',
//             outlined: true,
//             onTap: () async {
//               await widget.profileService?.setWeatherApiKey('');
//               if (!mounted) return;
//               Navigator.of(context).pop();
//               _snack('Weather API key cleared — using Open-Meteo.');
//               setState(() {});
//             },
//           ),
//         ],
//       ),
//     );
//   }
//
//   // ------------------------------------------------------------------
//   // Export + clear cache
//   // ------------------------------------------------------------------
//
//   /// Builds the mood history CSV from the REAL Hive log — every
//   /// logged day plus the current week's insights — and opens the
//   /// platform share sheet. CSV only: the `pdf` package is not a
//   /// dependency, so no PDF is offered.
//   Future<void> _exportMoodHistory() async {
//     final MoodLogService? log = widget.moodLogService;
//     if (log == null) {
//       _snack('Mood history is unavailable right now.');
//       return;
//     }
//     final List<MoodLogDay> entries = log.allEntries();
//     if (entries.isEmpty) {
//       _snack('No moods logged yet — nothing to export.');
//       return;
//     }
//     final StringBuffer csv = StringBuffer('date,mood,weather\n');
//     for (final MoodLogDay entry in entries) {
//       final Mood? mood = entry.mood;
//       if (mood == null) continue;
//       csv.writeln(
//         '${MoodLogService.dateKey(entry.date)},${mood.id},${mood.weather}',
//       );
//     }
//     final WeeklyReport report = WeeklyReport(log.lastDays(7));
//     csv.writeln();
//     csv.writeln('weekly summary,${report.summary}');
//     for (final ({Mood mood, int count, double share}) row in report.ranked) {
//       csv.writeln(
//         'weekly share,${row.mood.id},${row.count},${(row.share * 100).round()}%',
//       );
//     }
//     final String fileName =
//         'mood-weather-history-${MoodLogService.dateKey(DateTime.now())}.csv';
//     try {
//       await Share.shareXFiles(<XFile>[
//         XFile.fromData(
//           utf8.encode(csv.toString()),
//           name: fileName,
//           mimeType: 'text/csv',
//         ),
//       ], text: 'My Mood Weather history');
//     } catch (_) {
//       _snack('Could not open the share sheet.');
//     }
//   }
//
//   /// Clears ONLY the in-memory image cache (the precached mood
//   /// overlays / sprites). There is no weather-response cache box
//   /// in this app — the only Hive boxes are `user_profile` and
//   /// `mood_log`, and NEITHER is touched here. Mood logs, profile,
//   /// onboarding state, saved cities, and the auth session are all
//   /// left exactly as they are.
//   Future<void> _confirmClearCache() async {
//     final bool? confirmed = await showDialog<bool>(
//       context: context,
//       builder: (context) => AlertDialog(
//         backgroundColor: const Color(0xFF1B1F32),
//         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
//         title: Text(
//           'Clear cached data?',
//           maxLines: 2,
//           overflow: TextOverflow.ellipsis,
//           style: AppFonts.jakarta(
//             color: _kTitle,
//             fontSize: 18,
//             fontWeight: FontWeight.w700,
//           ),
//         ),
//         content: Text(
//           'This clears only the cached images held in memory. '
//           'Your mood history, profile, saved cities, onboarding '
//           'answers, and sign-in are never touched.',
//           style: AppFonts.jakarta(color: _kSubtitle, fontSize: 14, height: 1.5),
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.of(context).pop(false),
//             child: const Text(
//               'Cancel',
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: TextStyle(color: _kSubtitle),
//             ),
//           ),
//           TextButton(
//             onPressed: () => Navigator.of(context).pop(true),
//             child: const Text(
//               'Clear cache',
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: TextStyle(color: Color(0xFFFF8A80)),
//             ),
//           ),
//         ],
//       ),
//     );
//     if (confirmed != true) return;
//     PaintingBinding.instance.imageCache.clear();
//     PaintingBinding.instance.imageCache.clearLiveImages();
//     _snack(
//       'Cached images cleared. Your moods, profile, cities '
//       'and sign-in were not touched.',
//     );
//   }
//
//   // ------------------------------------------------------------------
//   // About & legal sheets
//   // ------------------------------------------------------------------
//
//   void _showSheet({required String title, required Widget child}) {
//     showModalBottomSheet<void>(
//       context: context,
//       isScrollControlled: true,
//       useSafeArea: true,
//       backgroundColor: Colors.transparent,
//       builder: (context) {
//         final Size screenSize = MediaQuery.sizeOf(context);
//         final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
//         final double usableHeight = (screenSize.height - keyboardInset).clamp(
//           0.0,
//           screenSize.height,
//         );
//         final double maxHeight = usableHeight * 0.92 < screenSize.height * 0.88
//             ? usableHeight * 0.92
//             : screenSize.height * 0.88;
//         return Padding(
//           padding: EdgeInsets.only(bottom: keyboardInset),
//           child: ConstrainedBox(
//             constraints: BoxConstraints(maxHeight: maxHeight),
//             child: Container(
//               decoration: const BoxDecoration(
//                 color: Color(0xFF1B1F32),
//                 borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
//               ),
//               padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
//               child: SafeArea(
//                 top: false,
//                 child: SingleChildScrollView(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     mainAxisSize: MainAxisSize.min,
//                     children: [
//                       Center(
//                         child: Container(
//                           width: 40,
//                           height: 4,
//                           decoration: BoxDecoration(
//                             color: Colors.white.withValues(alpha: 0.25),
//                             borderRadius: BorderRadius.circular(2),
//                           ),
//                         ),
//                       ),
//                       const SizedBox(height: 16),
//                       Text(
//                         title,
//                         maxLines: 2,
//                         overflow: TextOverflow.ellipsis,
//                         style: AppFonts.jakarta(
//                           color: _kTitle,
//                           fontSize: 19,
//                           fontWeight: FontWeight.w700,
//                         ),
//                       ),
//                       const SizedBox(height: 12),
//                       child,
//                     ],
//                   ),
//                 ),
//               ),
//             ),
//           ),
//         );
//       },
//     );
//   }
//
//   void _openAbout() {
//     _showSheet(
//       title: 'About Mood Weather',
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           _SheetText(
//             'Mood Weather turns how you feel into living weather. '
//             'Pick a mood — Khush, Udaas, Ghussa, Thaka Hua, '
//             'Pareshan, or Pur-Sukoon — and the whole screen becomes '
//             'that feeling: a sunrise, rain, a storm, a quiet night, '
//             'drifting fog, or a soft breeze, with matching sounds '
//             'and a line to sit with.',
//           ),
//           const SizedBox(height: 12),
//           _SheetText(
//             'The Weather tab reads the real sky over your city and '
//             'paints the matching mood, so the app reflects both '
//             'worlds: the weather outside, and the weather inside '
//             'you. Every mood you pick is logged for the day, and '
//             'the Log and Report tabs show your week as weather — '
//             'never as a judgement.',
//           ),
//           const SizedBox(height: 12),
//           _SheetText(
//             'Your data stays yours: moods live on your device, and '
//             'only travel to the cloud when you sign in. There are '
//             'no ads, no feeds, and nothing to scroll.',
//           ),
//           const SizedBox(height: 16),
//           Text(
//             'Version $_version',
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: AppFonts.jakarta(
//               color: _kSubtitle,
//               fontSize: 13,
//               fontWeight: FontWeight.w600,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
//
//   void _openPrivacy() {
//     _showSheet(
//       title: 'Privacy Policy',
//       child: const Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           _SheetText(
//             'Mood Weather is built to keep your inner weather '
//             'private. This policy explains what is stored, where, '
//             'and what you control.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('What is stored on your device'),
//           _SheetText(
//             'Your name, onboarding answers, default city, saved '
//             'cities, preferences (temperature unit, sound volume, '
//             'reminder time), and your daily mood log are stored '
//             'locally on your phone (Hive on-device storage). They '
//             'never leave the device unless you sign in.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('Voice notes & App Lock'),
//           _SheetText(
//             'Voice notes you record in the Log are saved as files '
//             'on this device only — they are never synced to the '
//             'cloud, even when you are signed in. App Lock '
//             '(Settings → Privacy & App Lock) asks for your '
//             'fingerprint, face or device PIN every time the app '
//             'opens, so nobody else holding your phone can read '
//             'your journal.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('What is stored in the cloud'),
//           _SheetText(
//             'Only when you sign in: your profile (name, city) and '
//             'your daily mood log are synced to your private Supabase '
//             'account, protected by Row Level Security so only you '
//             'can read them. Signing out stops the sync; the local '
//             'copy stays on your device.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('Location'),
//           _SheetText(
//             'Your location is used only when you ask for weather '
//             'at your current position, and only to fetch that '
//             'weather. It is not stored, not tracked, and not shared.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('What is never collected'),
//           _SheetText(
//             'No advertising identifiers, no contacts, no messages, '
//             'no precise location history, and no analytics that '
//             'identify you. The app shows no ads.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('Your control'),
//           _SheetText(
//             'Export your full mood history as CSV from Settings → '
//             'Data. Sign out any time to stop cloud sync. Clearing '
//             'cached data removes only cached images — never your '
//             'moods or profile.',
//           ),
//         ],
//       ),
//     );
//   }
//
//   void _openTerms() {
//     _showSheet(
//       title: 'Terms of Service',
//       child: const Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           _SheetText(
//             'By using Mood Weather you agree to these terms. The '
//             'app is provided as-is for personal, non-commercial '
//             'reflection and enjoyment.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('Your account'),
//           _SheetText(
//             'You are responsible for keeping your sign-in details '
//             'safe. Guest mode works without an account; your moods '
//             'then live only on your device.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('Your content'),
//           _SheetText(
//             'Your moods, name, and preferences belong to you. The '
//             'app never sells them and never shows them to anyone '
//             'else.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('Weather data'),
//           _SheetText(
//             'Live weather is provided by Open-Meteo '
//             '(open-meteo.com) by default, and by WeatherAPI.com '
//             '(weatherapi.com) when you add your own key in '
//             'Settings. Forecasts and conditions are estimates and '
//             'may differ from the weather you see outside.',
//           ),
//           SizedBox(height: 12),
//           _SheetHeading('Fair use'),
//           _SheetText(
//             'Please do not misuse the app, attempt to access other '
//             'people\u2019s data, or use it in a way that harms '
//             'others. We may update these terms as the app grows; '
//             'the current version is always shown here.',
//           ),
//         ],
//       ),
//     );
//   }
//
//   void _openFeedback() {
//     _showSheet(
//       title: 'Rate & Feedback',
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.stretch,
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           const Text(
//             'Tell us what the app feels like to live with — what '
//             'calms you, what jars, and what you wish it did. '
//             'Sharing opens your usual share sheet, so you can send '
//             'it wherever you like.',
//             style: TextStyle(color: _kSubtitle, fontSize: 13, height: 1.5),
//           ),
//           const SizedBox(height: 16),
//           _SheetButton(
//             label: 'Share Mood Weather',
//             onTap: () async {
//               Navigator.of(context).pop();
//               try {
//                 await Share.share(
//                   'Mood Weather — your mood becomes the weather on '
//                   'screen. Calm, private, and beautiful.',
//                 );
//               } catch (_) {
//                 _snack('Could not open the share sheet.');
//               }
//             },
//           ),
//           const SizedBox(height: 10),
//           _SheetButton(
//             label: 'Send feedback',
//             outlined: true,
//             onTap: () async {
//               Navigator.of(context).pop();
//               try {
//                 await Share.share(
//                   'Feedback for Mood Weather (v$_version):\n\n',
//                 );
//               } catch (_) {
//                 _snack('Could not open the share sheet.');
//               }
//             },
//           ),
//         ],
//       ),
//     );
//   }
//
//   // ------------------------------------------------------------------
//   // Build
//   // ------------------------------------------------------------------
//
//   @override
//   Widget build(BuildContext context) {
//     final UserProfileService? profile = widget.profileService;
//     final AuthService? auth = widget.authService;
//     final AppUser? user = auth?.currentUser;
//     final bool signedIn = auth?.isSignedIn ?? false;
//
//     final String cityLabel = _defaultCityLabel;
//     final String apiKeyLabel = (profile?.weatherApiKey ?? '').isEmpty
//         ? 'Not set — using free Open-Meteo'
//         : 'Set — using WeatherAPI.com';
//     final String reminderSubtitle = _reminderEnabled
//         ? 'Every day at ${_reminderTime.format(context)} · the '
//               'message follows the weather'
//         : 'A gentle daily check-in, at a time you choose';
//
//     return Stack(
//       children: [
//         // OWN static background — calm twilight slate, never the
//         // mood or weather scene. The top colour matches the
//         // shell's plain base behind the app bar, so the seam is
//         // invisible.
//         const Positioned.fill(child: _SettingsBackground()),
//         SafeArea(
//           top: false,
//           child: SingleChildScrollView(
//             padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.stretch,
//               children: [
//                 Text(
//                   'Settings',
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   textAlign: TextAlign.center,
//                   style: AppFonts.jakarta(
//                     color: _kTitle,
//                     fontSize: 20,
//                     fontWeight: FontWeight.w700,
//                   ),
//                 ),
//                 const SizedBox(height: 4),
//                 Text(
//                   'Calm, private, yours.',
//                   maxLines: 2,
//                   overflow: TextOverflow.ellipsis,
//                   textAlign: TextAlign.center,
//                   style: AppFonts.jakarta(color: _kSubtitle, fontSize: 13),
//                 ),
//                 const SizedBox(height: 18),
//                 // ---- Profile & Cloud Sync hero ----
//                 _FrostedCard(
//                   child: Column(
//                     children: [
//                       Row(
//                         children: [
//                           Container(
//                             width: 56,
//                             height: 56,
//                             decoration: BoxDecoration(
//                               borderRadius: BorderRadius.circular(18),
//                               gradient: const LinearGradient(
//                                 begin: Alignment.topLeft,
//                                 end: Alignment.bottomRight,
//                                 colors: [Color(0xFF6E7FC0), Color(0xFF5B6BA8)],
//                               ),
//                             ),
//                             alignment: Alignment.center,
//                             child: Padding(
//                               padding: const EdgeInsets.all(4),
//                               child: FittedBox(
//                                 fit: BoxFit.scaleDown,
//                                 child: Text(
//                                   _initials(_displayName),
//                                   maxLines: 1,
//                                   softWrap: false,
//                                   style: AppFonts.jakarta(
//                                     color: Colors.white,
//                                     fontSize: 22,
//                                     fontWeight: FontWeight.w800,
//                                   ),
//                                 ),
//                               ),
//                             ),
//                           ),
//                           const SizedBox(width: 14),
//                           Expanded(
//                             child: Column(
//                               crossAxisAlignment: CrossAxisAlignment.start,
//                               children: [
//                                 Text(
//                                   _displayName,
//                                   maxLines: 1,
//                                   overflow: TextOverflow.ellipsis,
//                                   style: AppFonts.jakarta(
//                                     color: _kTitle,
//                                     fontSize: 18,
//                                     fontWeight: FontWeight.w700,
//                                   ),
//                                 ),
//                                 const SizedBox(height: 3),
//                                 Row(
//                                   children: [
//                                     Container(
//                                       width: 8,
//                                       height: 8,
//                                       decoration: BoxDecoration(
//                                         color: signedIn
//                                             ? const Color(0xFF4ADE80)
//                                             : const Color(0xFF9AA3B8),
//                                         shape: BoxShape.circle,
//                                       ),
//                                     ),
//                                     const SizedBox(width: 6),
//                                     Expanded(
//                                       child: Text(
//                                         auth == null || !auth.isAvailable
//                                             ? 'Sign-in unavailable'
//                                             : signedIn
//                                             ? 'Cloud Sync Active'
//                                             : 'Guest Mode',
//                                         maxLines: 1,
//                                         overflow: TextOverflow.ellipsis,
//                                         style: AppFonts.jakarta(
//                                           color: _kSubtitle,
//                                           fontSize: 12.5,
//                                           fontWeight: FontWeight.w600,
//                                         ),
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                                 if (signedIn && user != null) ...[
//                                   const SizedBox(height: 2),
//                                   Text(
//                                     user.email,
//                                     maxLines: 1,
//                                     overflow: TextOverflow.ellipsis,
//                                     style: AppFonts.jakarta(
//                                       color: _kFaint,
//                                       fontSize: 12.5,
//                                     ),
//                                   ),
//                                 ],
//                                 if (!signedIn &&
//                                     auth != null &&
//                                     auth.isAvailable) ...[
//                                   const SizedBox(height: 2),
//                                   Text(
//                                     'Moods saved on this device only',
//                                     maxLines: 2,
//                                     overflow: TextOverflow.ellipsis,
//                                     style: AppFonts.jakarta(
//                                       color: _kFaint,
//                                       fontSize: 12.5,
//                                     ),
//                                   ),
//                                 ],
//                               ],
//                             ),
//                           ),
//                         ],
//                       ),
//                       const SizedBox(height: 16),
//                       Row(
//                         children: [
//                           Expanded(
//                             child: _CardButton(
//                               label: 'Edit Profile',
//                               icon: Icons.edit_outlined,
//                               onTap: _openEditProfile,
//                             ),
//                           ),
//                           const SizedBox(width: 10),
//                           Expanded(
//                             child: signedIn
//                                 ? _CardButton(
//                                     label: 'Sign Out',
//                                     icon: Icons.logout_outlined,
//                                     danger: true,
//                                     onTap: _confirmSignOut,
//                                   )
//                                 : _CardButton(
//                                     label: 'Sign In',
//                                     icon: Icons.login_outlined,
//                                     onTap: () => widget.onOpenAuth?.call(
//                                       AuthMode.signIn,
//                                     ),
//                                   ),
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: 24),
//                 // ---- Preferences & Experience ----
//                 const _SectionHeader('Preferences & Experience'),
//                 const SizedBox(height: 12),
//                 _FrostedCard(
//                   child: Column(
//                     children: [
//                       _Row(
//                         icon: Icons.thermostat_outlined,
//                         iconTint: const Color(0xFF7FB8FF),
//                         title: 'Temperature Unit',
//                         subtitle:
//                             'Applies everywhere — Weather '
//                             'tab and the Home pill',
//                         trailing: _SegmentedControl<TemperatureUnit>(
//                           options: const <TemperatureUnit>[
//                             TemperatureUnit.celsius,
//                             TemperatureUnit.fahrenheit,
//                           ],
//                           labels: const <String>['°C', '°F'],
//                           selected: _tempUnit,
//                           onSelected: _setTempUnit,
//                         ),
//                       ),
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.music_note_outlined,
//                         iconTint: const Color(0xFFB7C3F5),
//                         title: 'Background Audio',
//                         subtitle:
//                             'Music follows your mood; '
//                             'Tilawat plays recitation instead',
//                         stackTrailingOnNarrow: true,
//                         trailing: _SegmentedControl<AudioChoice>(
//                           options: const <AudioChoice>[
//                             AudioChoice.music,
//                             AudioChoice.tilawat,
//                           ],
//                           labels: const <String>['Music', 'Tilawat'],
//                           selected: widget.audioChoice,
//                           onSelected: widget.onAudioChoice,
//                         ),
//                       ),
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.volume_up_outlined,
//                         iconTint: const Color(0xFF8FE3B0),
//                         title: 'Ambient Soundscapes',
//                         subtitle: widget.ambientService == null
//                             ? 'Unavailable on this device'
//                             : 'Same soundscape switch as the '
//                                   'speaker button up top',
//                         trailing: widget.ambientService == null
//                             ? null
//                             : ValueListenableBuilder<bool>(
//                                 valueListenable:
//                                     widget.ambientService!.mutedNotifier,
//                                 builder: (context, muted, _) => Switch(
//                                   value: !muted,
//                                   onChanged: (_) =>
//                                       widget.onToggleAmbientMuted?.call(),
//                                   activeThumbColor: const Color(0xFFB7C3F5),
//                                   activeTrackColor: const Color(0xFF4A5578),
//                                   inactiveThumbColor: const Color(0xFF9AA3B8),
//                                   inactiveTrackColor: Colors.white.withValues(
//                                     alpha: 0.28,
//                                   ),
//                                 ),
//                               ),
//                       ),
//                       if (widget.ambientService != null) ...[
//                         const SizedBox(height: 4),
//                         Row(
//                           children: [
//                             const SizedBox(width: 44),
//                             const Icon(
//                               Icons.volume_down_outlined,
//                               color: _kFaint,
//                               size: 18,
//                             ),
//                             Expanded(
//                               child: SliderTheme(
//                                 data: SliderTheme.of(context).copyWith(
//                                   activeTrackColor: const Color(0xFF8B9BD6),
//                                   inactiveTrackColor: Colors.white.withValues(
//                                     alpha: 0.28,
//                                   ),
//                                   thumbColor: const Color(0xFFB7C3F5),
//                                   overlayColor: const Color(0x338B9BD6),
//                                   trackHeight: 3,
//                                 ),
//                                 child: Slider(
//                                   value: _volume,
//                                   min: 0.0,
//                                   max: 1.0,
//                                   onChanged: (double v) {
//                                     setState(() => _volume = v);
//                                     widget.onAmbientVolumeChanged?.call(v);
//                                   },
//                                 ),
//                               ),
//                             ),
//                             const Icon(
//                               Icons.volume_up_outlined,
//                               color: _kFaint,
//                               size: 18,
//                             ),
//                             const SizedBox(width: 8),
//                             SizedBox(
//                               width: 38,
//                               child: FittedBox(
//                                 fit: BoxFit.scaleDown,
//                                 alignment: Alignment.centerRight,
//                                 child: Text(
//                                   '${(_volume * 100).round()}%',
//                                   maxLines: 1,
//                                   softWrap: false,
//                                   textAlign: TextAlign.right,
//                                   style: AppFonts.jakarta(
//                                     color: _kSubtitle,
//                                     fontSize: 12.5,
//                                     fontWeight: FontWeight.w600,
//                                   ),
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ],
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.notifications_outlined,
//                         iconTint: const Color(0xFFFFC98A),
//                         title: 'Daily Mood Reminder',
//                         subtitle: reminderSubtitle,
//                         trailing: Switch(
//                           value: _reminderEnabled,
//                           onChanged: (bool v) => _setReminderEnabled(v),
//                           activeThumbColor: const Color(0xFFB7C3F5),
//                           activeTrackColor: const Color(0xFF4A5578),
//                           inactiveThumbColor: const Color(0xFF9AA3B8),
//                           inactiveTrackColor: Colors.white.withValues(
//                             alpha: 0.28,
//                           ),
//                         ),
//                       ),
//                       if (_reminderEnabled) ...[
//                         const SizedBox(height: 4),
//                         GestureDetector(
//                           onTap: _pickReminderTime,
//                           child: Row(
//                             children: [
//                               const SizedBox(width: 44),
//                               const Icon(
//                                 Icons.schedule_outlined,
//                                 color: _kFaint,
//                                 size: 18,
//                               ),
//                               const SizedBox(width: 8),
//                               Expanded(
//                                 child: Text(
//                                   'Remind me at '
//                                   '${_reminderTime.format(context)}',
//                                   maxLines: 2,
//                                   overflow: TextOverflow.ellipsis,
//                                   style: AppFonts.jakarta(
//                                     color: _kTitle,
//                                     fontSize: 14,
//                                     fontWeight: FontWeight.w600,
//                                   ),
//                                 ),
//                               ),
//                               const SizedBox(width: 8),
//                               const Text(
//                                 'Change',
//                                 maxLines: 1,
//                                 overflow: TextOverflow.ellipsis,
//                                 style: TextStyle(
//                                   color: Color(0xFFB7C3F5),
//                                   fontSize: 13,
//                                   fontWeight: FontWeight.w700,
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),
//                       ],
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.location_city_outlined,
//                         iconTint: const Color(0xFF9AD1FF),
//                         title: 'Default Weather City',
//                         subtitle: cityLabel,
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: _openCitySearch,
//                       ),
//                       const SizedBox(height: 8),
//                       // ---- Wallpaper Sync (v1.10.0) ----
//                       // Android only: iOS/web have no wallpaper
//                       // API, so the row explains instead of
//                       // offering a switch that cannot work.
//                       if (!WallpaperService.isSupported)
//                         const _Row(
//                           icon: Icons.wallpaper_outlined,
//                           iconTint: Color(0xFFC9B7F5),
//                           title: 'Sync Wallpaper with Mood',
//                           subtitle:
//                               'Only available on Android — this '
//                               'device does not let apps set the '
//                               'wallpaper',
//                         )
//                       else ...[
//                         _Row(
//                           icon: Icons.wallpaper_outlined,
//                           iconTint: const Color(0xFFC9B7F5),
//                           title: 'Sync Wallpaper with Mood',
//                           subtitle: _wallpaperSyncEnabled
//                               ? 'Changing mood updates your '
//                                     'phone wallpaper'
//                               : 'Off — your wallpaper stays as '
//                                     'you set it',
//                           trailing: Switch(
//                             value: _wallpaperSyncEnabled,
//                             onChanged: (bool v) => _setWallpaperSyncEnabled(v),
//                             activeThumbColor: const Color(0xFFB7C3F5),
//                             activeTrackColor: const Color(0xFF4A5578),
//                             inactiveThumbColor: const Color(0xFF9AA3B8),
//                             inactiveTrackColor: Colors.white.withValues(
//                               alpha: 0.28,
//                             ),
//                           ),
//                         ),
//                         const SizedBox(height: 4),
//                         LayoutBuilder(
//                           builder: (context, constraints) {
//                             final Widget label = Text(
//                               'Apply to',
//                               maxLines: 1,
//                               overflow: TextOverflow.ellipsis,
//                               style: AppFonts.jakarta(
//                                 color: _kTitle,
//                                 fontSize: 14,
//                                 fontWeight: FontWeight.w600,
//                               ),
//                             );
//                             final Widget control =
//                                 _SegmentedControl<WallpaperTarget>(
//                                   options: const <WallpaperTarget>[
//                                     WallpaperTarget.home,
//                                     WallpaperTarget.lock,
//                                     WallpaperTarget.both,
//                                   ],
//                                   labels: const <String>[
//                                     'Home',
//                                     'Lock',
//                                     'Both',
//                                   ],
//                                   selected: _wallpaperTarget,
//                                   onSelected: _setWallpaperTarget,
//                                 );
//                             if (constraints.maxWidth < 340) {
//                               return Padding(
//                                 padding: const EdgeInsets.only(left: 44),
//                                 child: Column(
//                                   crossAxisAlignment:
//                                       CrossAxisAlignment.stretch,
//                                   children: [
//                                     label,
//                                     const SizedBox(height: 8),
//                                     Align(
//                                       alignment: Alignment.centerRight,
//                                       child: control,
//                                     ),
//                                   ],
//                                 ),
//                               );
//                             }
//                             return Row(
//                               children: [
//                                 const SizedBox(width: 44),
//                                 Expanded(child: label),
//                                 const SizedBox(width: 8),
//                                 control,
//                               ],
//                             );
//                           },
//                         ),
//                         const SizedBox(height: 12),
//                         Padding(
//                           padding: const EdgeInsets.only(left: 44),
//                           child: _CardButton(
//                             label: _settingWallpaper
//                                 ? 'Setting wallpaper…'
//                                 : 'Set Current Mood as Wallpaper',
//                             icon: Icons.image_outlined,
//                             onTap: _setCurrentMoodAsWallpaper,
//                           ),
//                         ),
//                         const SizedBox(height: 4),
//                         Padding(
//                           padding: const EdgeInsets.only(left: 44),
//                           child: Text(
//                             'Current mood: '
//                             '${widget.currentMood.labelRoman}. '
//                             'Some phones apply the lock screen '
//                             'wallpaper with a delay.',
//                             style: AppFonts.jakarta(
//                               color: _kSubtitle,
//                               fontSize: 12.5,
//                               height: 1.35,
//                             ),
//                           ),
//                         ),
//                       ],
//                       const SizedBox(height: 8),
//                       // ---- Home Screen Widget (v1.11.0) ----
//                       // Android AppWidgetProvider: mood orb +
//                       // name, live weather line and the active
//                       // quote on an obsidian card, pushed fresh
//                       // on mood change / log save / weather
//                       // update. iOS/web have no widget target,
//                       // so the row explains instead.
//                       if (!HomeWidgetService.isSupported)
//                         const _Row(
//                           icon: Icons.widgets_outlined,
//                           iconTint: Color(0xFF9AD1FF),
//                           title: 'Home Screen Widget',
//                           subtitle:
//                               'Only available on Android — long-press '
//                               'your home screen → Widgets → Mood '
//                               'Weather',
//                         )
//                       else ...[
//                         const _Row(
//                           icon: Icons.widgets_outlined,
//                           iconTint: Color(0xFF9AD1FF),
//                           title: 'Home Screen Widget',
//                           subtitle:
//                               'Mood, live weather and quote on your '
//                               'home screen — updates with your mood',
//                         ),
//                         const SizedBox(height: 4),
//                         Padding(
//                           padding: const EdgeInsets.only(left: 44),
//                           child: _CardButton(
//                             label: 'Add Widget to Home Screen',
//                             icon: Icons.add_to_home_screen_outlined,
//                             onTap: _addHomeWidget,
//                           ),
//                         ),
//                         const SizedBox(height: 4),
//                         Padding(
//                           padding: const EdgeInsets.only(left: 44),
//                           child: Text(
//                             'Or long-press your home screen → '
//                             'Widgets → Mood Weather. Tapping the '
//                             'widget opens the app.',
//                             style: AppFonts.jakarta(
//                               color: _kSubtitle,
//                               fontSize: 12.5,
//                               height: 1.35,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: 24),
//                 // ---- Privacy & App Lock (v1.6.0; options v1.15.0) ----
//                 const _SectionHeader('Privacy & App Lock'),
//                 const SizedBox(height: 12),
//                 _FrostedCard(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.stretch,
//                     children: [
//                       _Row(
//                         icon: Icons.fingerprint_outlined,
//                         iconTint: const Color(0xFFB7C3F5),
//                         title: 'App Lock',
//                         subtitle: _appLockEnabled
//                             ? 'Locked on open — choose unlock methods '
//                                   'and lock timing below'
//                             : (_appLockAvailability != null &&
//                                   !_appLockAvailability!.hasAnyBiometric)
//                             ? 'Lock the app with PIN / pattern'
//                             : 'Lock the app with biometrics or '
//                                   'PIN / pattern',
//                         trailing: _appLockSwitch(
//                           value: _appLockEnabled,
//                           enabled: !_appLockBusy,
//                           onChanged: _setAppLockEnabled,
//                         ),
//                       ),
//                       const SizedBox(height: 6),
//                       _Row(
//                         icon: Icons.fingerprint,
//                         iconTint: const Color(0xFF9AD1FF),
//                         title: 'Fingerprint',
//                         subtitle: _biometricSubtitle(
//                           specificAvailable:
//                               _appLockAvailability?.hasFingerprint ?? false,
//                           availableText: 'Allow fingerprint unlock',
//                           unavailableText:
//                               'No fingerprint is set up on this device',
//                         ),
//                         trailing: _appLockSwitch(
//                           value: _sensorToggleValue(
//                             _appLockOptions.fingerprint,
//                             _appLockAvailability?.hasFingerprint ?? false,
//                           ),
//                           enabled: _sensorToggleEnabled(
//                             _appLockAvailability?.hasFingerprint ?? false,
//                           ),
//                           onChanged: (bool v) => _saveAppLockOptions(
//                             _appLockOptions.copyWith(fingerprint: v),
//                           ),
//                         ),
//                       ),
//                       _Row(
//                         icon: Icons.face_outlined,
//                         iconTint: const Color(0xFFFFC4D6),
//                         title: 'Face Lock',
//                         subtitle: _biometricSubtitle(
//                           specificAvailable:
//                               _appLockAvailability?.hasFace ?? false,
//                           availableText: 'Allow face unlock',
//                           unavailableText:
//                               'No face unlock is set up on this device',
//                         ),
//                         trailing: _appLockSwitch(
//                           value: _sensorToggleValue(
//                             _appLockOptions.face,
//                             _appLockAvailability?.hasFace ?? false,
//                           ),
//                           enabled: _sensorToggleEnabled(
//                             _appLockAvailability?.hasFace ?? false,
//                           ),
//                           onChanged: (bool v) => _saveAppLockOptions(
//                             _appLockOptions.copyWith(face: v),
//                           ),
//                         ),
//                       ),
//                       _Row(
//                         icon: Icons.pin_outlined,
//                         iconTint: const Color(0xFFE8C87F),
//                         title: 'PIN / Pattern',
//                         subtitle: _appLockOptions.anyBiometric
//                             ? 'Allow device PIN, pattern or password'
//                             : 'Allow device PIN, pattern or password. '
//                                   'Android may still offer an enrolled '
//                                   'biometric in its system prompt.',
//                         trailing: _appLockSwitch(
//                           value: _appLockOptions.deviceCredential,
//                           enabled: _appLockEnabled && !_appLockBusy,
//                           onChanged: (bool v) => _saveAppLockOptions(
//                             _appLockOptions.copyWith(deviceCredential: v),
//                           ),
//                         ),
//                       ),
//                       Padding(
//                         padding: const EdgeInsets.only(left: 48, top: 2),
//                         child: Text(
//                           'Android controls the system unlock prompt '
//                           'and does not let apps allow fingerprint '
//                           'without face (or face without '
//                           'fingerprint). If either biometric is on, '
//                           'Android may offer any enrolled biometric.',
//                           style: AppFonts.jakarta(
//                             color: _kSubtitle,
//                             fontSize: 12,
//                             height: 1.4,
//                           ),
//                         ),
//                       ),
//                       const SizedBox(height: 14),
//                       _Row(
//                         icon: Icons.timer_outlined,
//                         iconTint: const Color(0xFF8FE3B0),
//                         title: 'Lock After',
//                         subtitle:
//                             'Re-lock after the app has been in the '
//                             'background this long. Opening the app '
//                             'always asks to unlock.',
//                       ),
//                       Padding(
//                         padding: const EdgeInsets.only(left: 48),
//                         child: Opacity(
//                           opacity: _appLockEnabled ? 1 : 0.45,
//                           child: _lockAfterSelector(),
//                         ),
//                       ),
//                       const SizedBox(height: 6),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: 24),
//                 // ---- Data & API Configuration ----
//                 const _SectionHeader('Data & API'),
//                 const SizedBox(height: 12),
//                 _FrostedCard(
//                   child: Column(
//                     children: [
//                       _Row(
//                         icon: Icons.key_outlined,
//                         iconTint: const Color(0xFFE8C87F),
//                         title: 'Weather API Key',
//                         subtitle: apiKeyLabel,
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: _openApiKeySheet,
//                       ),
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.file_download_outlined,
//                         iconTint: const Color(0xFF8FE3B0),
//                         title: 'Export Mood History',
//                         subtitle:
//                             'Every logged mood + this week\u2019s '
//                             'insights, as CSV',
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: _exportMoodHistory,
//                       ),
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.cleaning_services_outlined,
//                         iconTint: const Color(0xFFFF9AA2),
//                         title: 'Clear Cached Data',
//                         subtitle:
//                             'Cached images only — never your '
//                             'moods or profile',
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: _confirmClearCache,
//                       ),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: 24),
//                 // ---- About You (onboarding) ----
//                 if (profile != null &&
//                     (profile.q1.isNotEmpty ||
//                         profile.q2.isNotEmpty ||
//                         profile.q3.isNotEmpty)) ...[
//                   const _SectionHeader('About You'),
//                   const SizedBox(height: 12),
//                   _FrostedCard(
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         if (profile.q1.isNotEmpty)
//                           _AnswerRow(
//                             question: 'How you usually feel',
//                             answer: profile.q1,
//                           ),
//                         if (profile.q2.isNotEmpty)
//                           _AnswerRow(
//                             question: 'What helps you relax',
//                             answer: profile.q2,
//                           ),
//                         if (profile.q3.isNotEmpty)
//                           _AnswerRow(
//                             question: 'When you need the app most',
//                             answer: profile.q3,
//                           ),
//                       ],
//                     ),
//                   ),
//                   const SizedBox(height: 24),
//                 ],
//                 // ---- About & Legal ----
//                 const _SectionHeader('About & Legal'),
//                 const SizedBox(height: 12),
//                 _FrostedCard(
//                   child: Column(
//                     children: [
//                       _Row(
//                         icon: Icons.info_outlined,
//                         iconTint: const Color(0xFFB7C3F5),
//                         title: 'About Mood Weather',
//                         subtitle: 'Our story · Version $_version',
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: _openAbout,
//                       ),
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.privacy_tip_outlined,
//                         iconTint: const Color(0xFF8FE3B0),
//                         title: 'Privacy Policy',
//                         subtitle: 'What is stored, and what you control',
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: _openPrivacy,
//                       ),
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.description_outlined,
//                         iconTint: const Color(0xFF9AD1FF),
//                         title: 'Terms of Service',
//                         subtitle: 'The plain-language terms',
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: _openTerms,
//                       ),
//                       const SizedBox(height: 8),
//                       _Row(
//                         icon: Icons.star_outline,
//                         iconTint: const Color(0xFFFFC98A),
//                         title: 'Rate App & Send Feedback',
//                         subtitle: 'Tell us how it feels to live with',
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: _openFeedback,
//                       ),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: 24),
//                 // ---- Onboarding + App Guide ----
//                 _FrostedCard(
//                   child: Column(
//                     children: [
//                       _Row(
//                         icon: Icons.restart_alt_outlined,
//                         iconTint: const Color(0xFF9AA3B8),
//                         title: 'Re-run Onboarding',
//                         subtitle: 'Name, questions, city, music or Tilawat',
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: () => widget.onResetOnboarding?.call(),
//                       ),
//                       const SizedBox(height: 8),
//                       // v1.9.0 — replay the spotlight tour any
//                       // time (it otherwise runs once, for new
//                       // users after onboarding).
//                       _Row(
//                         icon: Icons.explore_outlined,
//                         iconTint: const Color(0xFF9AD1FF),
//                         title: 'Replay App Guide',
//                         subtitle:
//                             'Quick tour of sounds, orb, weather '
//                             'and journal',
//                         trailing: const Icon(
//                           Icons.chevron_right,
//                           color: _kFaint,
//                         ),
//                         onTap: () => widget.onReplayTour?.call(),
//                       ),
//                     ],
//                   ),
//                 ),
//                 const SizedBox(height: 40),
//                 Text(
//                   'Mood Weather • Version $_version',
//                   maxLines: 2,
//                   overflow: TextOverflow.ellipsis,
//                   textAlign: TextAlign.center,
//                   style: AppFonts.jakarta(
//                     color: _kFaint,
//                     fontSize: 12.5,
//                     fontWeight: FontWeight.w600,
//                     letterSpacing: 0.4,
//                   ),
//                 ),
//                 const SizedBox(height: 6),
//                 Text(
//                   'Live weather by Open-Meteo · WeatherAPI.com optional',
//                   maxLines: 2,
//                   overflow: TextOverflow.ellipsis,
//                   textAlign: TextAlign.center,
//                   style: AppFonts.jakarta(color: _kFaint, fontSize: 11.5),
//                 ),
//                 const SizedBox(height: 32),
//               ],
//             ),
//           ),
//         ),
//       ],
//     );
//   }
// }
//
// /// The Settings palette: crisp white titles, muted silver-grey
// /// subtitles, faint text for the footer.
// const Color _kTitle = Color(0xFFF5F7FA);
// const Color _kSubtitle = Color(0xFF9AA3B8);
// // v1.12.1 — raised from 0xFF6E7890 (faint tier was ~3.9:1).
// const Color _kFaint = Color(0xFF8B94AC);
//
// /// The screen's OWN static background: a smooth deep serene
// /// liquid-silk / frosted twilight-slate gradient with two
// /// ultra-soft ambient radial light blurs in muted silver-indigo.
// /// Static — it never moves, never syncs with any mood or weather.
// class _SettingsBackground extends StatelessWidget {
//   const _SettingsBackground();
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       decoration: const BoxDecoration(
//         gradient: LinearGradient(
//           begin: Alignment.topCenter,
//           end: Alignment.bottomCenter,
//           colors: [Color(0xFF11131F), Color(0xFF1B1F32), Color(0xFF151828)],
//           stops: [0.0, 0.55, 1.0],
//         ),
//       ),
//       child: Stack(
//         children: [
//           Positioned(
//             top: -80,
//             right: -60,
//             child: Container(
//               width: 260,
//               height: 260,
//               decoration: BoxDecoration(
//                 shape: BoxShape.circle,
//                 gradient: RadialGradient(
//                   colors: [
//                     const Color(0xFF8B9BD6).withValues(alpha: 0.16),
//                     const Color(0xFF8B9BD6).withValues(alpha: 0.0),
//                   ],
//                 ),
//               ),
//             ),
//           ),
//           Positioned(
//             bottom: 120,
//             left: -90,
//             child: Container(
//               width: 300,
//               height: 300,
//               decoration: BoxDecoration(
//                 shape: BoxShape.circle,
//                 gradient: RadialGradient(
//                   colors: [
//                     const Color(0xFFB7C3F5).withValues(alpha: 0.10),
//                     const Color(0xFFB7C3F5).withValues(alpha: 0.0),
//                   ],
//                 ),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//
// /// Soft frosted-glass card: translucent white gradient +
// /// 1px specular border, radius 22. Flat since v1.9.1 (was a
// /// sigma-18 BackdropFilter per section card over a static
// /// background — pure GPU cost while scrolling); the fill is
// /// boosted so the card reads exactly as before.
// class _FrostedCard extends StatelessWidget {
//   const _FrostedCard({required this.child});
//
//   final Widget child;
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       decoration: BoxDecoration(
//         borderRadius: BorderRadius.circular(22),
//         gradient: LinearGradient(
//           begin: Alignment.topLeft,
//           end: Alignment.bottomRight,
//           colors: <Color>[
//             Colors.white.withValues(alpha: 0.10),
//             Colors.white.withValues(alpha: 0.05),
//           ],
//         ),
//         border: Border.all(
//           color: Colors.white.withValues(alpha: 0.07),
//           width: 1,
//         ),
//       ),
//       padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
//       child: child,
//     );
//   }
// }
//
// /// Small-caps section label above each card group.
// class _SectionHeader extends StatelessWidget {
//   const _SectionHeader(this.text);
//
//   final String text;
//
//   @override
//   Widget build(BuildContext context) {
//     return Text(
//       text.toUpperCase(),
//       maxLines: 2,
//       overflow: TextOverflow.ellipsis,
//       style: AppFonts.jakarta(
//         color: const Color(0xFF93A0BC),
//         fontSize: 12,
//         fontWeight: FontWeight.w700,
//         letterSpacing: 1.4,
//       ),
//     );
//   }
// }
//
// /// One settings row: a 36×36 rounded-square tinted icon badge, a
// /// crisp white title + muted subtitle, and a trailing control.
// /// Tappable rows pass [onTap]; control rows leave it null.
// class _Row extends StatelessWidget {
//   const _Row({
//     required this.icon,
//     required this.iconTint,
//     required this.title,
//     required this.subtitle,
//     this.trailing,
//     this.onTap,
//     this.stackTrailingOnNarrow = false,
//   });
//
//   final IconData icon;
//   final Color iconTint;
//   final String title;
//   final String subtitle;
//   final Widget? trailing;
//   final VoidCallback? onTap;
//
//   /// Wide trailing controls (Music/Tilawat segmented pill) move
//   /// below the text on narrow phones instead of squeezing the
//   /// title/subtitle into a vertical sliver.
//   final bool stackTrailingOnNarrow;
//
//   @override
//   Widget build(BuildContext context) {
//     final Widget row = Padding(
//       padding: const EdgeInsets.symmetric(vertical: 8),
//       child: LayoutBuilder(
//         builder: (context, constraints) {
//           final Widget textColumn = Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Text(
//                 title,
//                 maxLines: 2,
//                 overflow: TextOverflow.ellipsis,
//                 style: AppFonts.jakarta(
//                   color: _kTitle,
//                   fontSize: 15.5,
//                   fontWeight: FontWeight.w500,
//                 ),
//               ),
//               const SizedBox(height: 2),
//               Text(
//                 subtitle,
//                 maxLines: 3,
//                 overflow: TextOverflow.ellipsis,
//                 style: AppFonts.jakarta(
//                   color: _kSubtitle,
//                   fontSize: 12.5,
//                   height: 1.35,
//                 ),
//               ),
//             ],
//           );
//           final Widget headerRow = Row(
//             children: [
//               Container(
//                 width: 36,
//                 height: 36,
//                 decoration: BoxDecoration(
//                   color: iconTint.withValues(alpha: 0.16),
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 alignment: Alignment.center,
//                 child: Icon(icon, color: iconTint, size: 20),
//               ),
//               const SizedBox(width: 12),
//               Expanded(child: textColumn),
//               if (trailing != null &&
//                   !(stackTrailingOnNarrow && constraints.maxWidth < 340)) ...[
//                 const SizedBox(width: 10),
//                 trailing!,
//               ],
//             ],
//           );
//           if (trailing == null ||
//               !stackTrailingOnNarrow ||
//               constraints.maxWidth >= 340) {
//             return headerRow;
//           }
//           return Column(
//             crossAxisAlignment: CrossAxisAlignment.stretch,
//             children: [
//               headerRow,
//               const SizedBox(height: 10),
//               Align(alignment: Alignment.centerRight, child: trailing),
//             ],
//           );
//         },
//       ),
//     );
//     if (onTap == null) return row;
//     return GestureDetector(
//       behavior: HitTestBehavior.opaque,
//       onTap: onTap,
//       child: row,
//     );
//   }
// }
//
// /// Sleek segmented toggle pill: two options in one pill, the
// /// selected one a near-white chip with dark ink.
// class _SegmentedControl<T> extends StatelessWidget {
//   const _SegmentedControl({
//     required this.options,
//     required this.labels,
//     required this.selected,
//     required this.onSelected,
//   });
//
//   final List<T> options;
//   final List<String> labels;
//   final T selected;
//   final ValueChanged<T> onSelected;
//
//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       padding: const EdgeInsets.all(3),
//       decoration: BoxDecoration(
//         color: Colors.white.withValues(alpha: 0.08),
//         borderRadius: BorderRadius.circular(13),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           for (int i = 0; i < options.length; i++)
//             GestureDetector(
//               onTap: () => onSelected(options[i]),
//               child: AnimatedContainer(
//                 duration: const Duration(milliseconds: 180),
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 11,
//                   vertical: 7,
//                 ),
//                 decoration: BoxDecoration(
//                   color: options[i] == selected
//                       ? Colors.white.withValues(alpha: 0.92)
//                       : Colors.transparent,
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: Text(
//                   labels[i],
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   textAlign: TextAlign.center,
//                   style: AppFonts.jakarta(
//                     color: options[i] == selected
//                         ? const Color(0xFF11131F)
//                         : const Color(0xFFB9C1D6),
//                     fontSize: 13,
//                     fontWeight: FontWeight.w700,
//                   ),
//                 ),
//               ),
//             ),
//         ],
//       ),
//     );
//   }
// }
//
// /// Quiet filled button inside a card (hero actions).
// class _CardButton extends StatelessWidget {
//   const _CardButton({
//     required this.label,
//     required this.icon,
//     required this.onTap,
//     this.danger = false,
//   });
//
//   final String label;
//   final IconData icon;
//   final VoidCallback onTap;
//   final bool danger;
//
//   @override
//   Widget build(BuildContext context) {
//     return GestureDetector(
//       onTap: onTap,
//       child: Container(
//         padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
//         decoration: BoxDecoration(
//           color: danger
//               ? const Color(0xFFFF8A80).withValues(alpha: 0.14)
//               : Colors.white.withValues(alpha: 0.10),
//           borderRadius: BorderRadius.circular(14),
//         ),
//         child: Row(
//           mainAxisAlignment: MainAxisAlignment.center,
//           children: [
//             Icon(
//               icon,
//               color: danger ? const Color(0xFFFF8A80) : _kTitle,
//               size: 17,
//             ),
//             const SizedBox(width: 7),
//             Flexible(
//               child: Text(
//                 label,
//                 maxLines: 2,
//                 overflow: TextOverflow.ellipsis,
//                 textAlign: TextAlign.center,
//                 style: AppFonts.jakarta(
//                   color: danger ? const Color(0xFFFF8A80) : _kTitle,
//                   fontSize: 14,
//                   fontWeight: FontWeight.w600,
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }
//
// /// Primary button inside a bottom sheet.
// class _SheetButton extends StatelessWidget {
//   const _SheetButton({
//     required this.label,
//     required this.onTap,
//     this.outlined = false,
//   });
//
//   final String label;
//   final VoidCallback onTap;
//   final bool outlined;
//
//   @override
//   Widget build(BuildContext context) {
//     return GestureDetector(
//       onTap: onTap,
//       child: Container(
//         padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
//         decoration: BoxDecoration(
//           color: outlined
//               ? Colors.transparent
//               : Colors.white.withValues(alpha: 0.92),
//           borderRadius: BorderRadius.circular(14),
//           border: outlined
//               ? Border.all(color: Colors.white.withValues(alpha: 0.55))
//               : null,
//         ),
//         alignment: Alignment.center,
//         child: Text(
//           label,
//           maxLines: 2,
//           overflow: TextOverflow.ellipsis,
//           textAlign: TextAlign.center,
//           style: AppFonts.jakarta(
//             color: outlined ? _kTitle : const Color(0xFF11131F),
//             fontSize: 15,
//             fontWeight: FontWeight.w700,
//           ),
//         ),
//       ),
//     );
//   }
// }
//
// /// Body text inside a bottom sheet.
// class _SheetText extends StatelessWidget {
//   const _SheetText(this.text);
//
//   final String text;
//
//   @override
//   Widget build(BuildContext context) {
//     return Text(
//       text,
//       style: AppFonts.jakarta(color: _kSubtitle, fontSize: 14, height: 1.6),
//     );
//   }
// }
//
// /// Sub-heading inside a bottom sheet.
// class _SheetHeading extends StatelessWidget {
//   const _SheetHeading(this.text);
//
//   final String text;
//
//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 4),
//       child: Text(
//         text,
//         maxLines: 2,
//         overflow: TextOverflow.ellipsis,
//         style: AppFonts.jakarta(
//           color: _kTitle,
//           fontSize: 14.5,
//           fontWeight: FontWeight.w700,
//         ),
//       ),
//     );
//   }
// }
//
// class _AnswerRow extends StatelessWidget {
//   const _AnswerRow({required this.question, required this.answer});
//
//   final String question;
//   final String answer;
//
//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(vertical: 8),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             question,
//             maxLines: 2,
//             overflow: TextOverflow.ellipsis,
//             style: AppFonts.jakarta(
//               color: _kFaint,
//               fontSize: 12,
//               fontWeight: FontWeight.w600,
//             ),
//           ),
//           const SizedBox(height: 2),
//           Text(
//             answer,
//             maxLines: 3,
//             overflow: TextOverflow.ellipsis,
//             style: AppFonts.jakarta(
//               color: _kTitle,
//               fontSize: 15,
//               fontWeight: FontWeight.w600,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
//