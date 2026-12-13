// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): First-run setup sheet disabled; never shown, no permission/pin/wallpaper prompts.
// The entire original implementation is preserved below as comments. Nothing was deleted;
// import 'dart:async';
//
// import 'package:material_ui/material_ui.dart';
//
// import '../data/pakistani_cities.dart';
// import '../services/home_widget_service.dart';
// import '../services/reminder_service.dart';
// import '../services/user_profile_service.dart';
// import '../services/weather_service.dart';
// import '../theme/app_fonts.dart';
// import '../theme/mood_theme.dart';
// import 'city_search_sheet.dart';
// import 'glass_card.dart';
// import 'scroll_activity.dart';
//
// /// One-time first-run setup sheet (v1.12.0).
// ///
// /// The app proactively asks about the four things that otherwise
// /// hide in Settings: daily reminder notifications, the home-screen
// /// widget, Wallpaper Sync, and the weather city. The shell shows
// /// this only after onboarding + the Quick Tour (new users) or once
// /// on the first launch after the update (existing users), and only
// /// for items whose Hive outcome flag is still unset — already
// /// granted permission and an already-pinned widget are seeded by
// /// the shell and never asked again. Every choice here saves
// /// immediately and records its outcome, so the sheet never nags;
// /// Settings remains the permanent home for all four controls.
// class FirstRunSetupSheet extends StatefulWidget {
//   const FirstRunSetupSheet({
//     super.key,
//     required this.profile,
//     required this.theme,
//     required this.weatherService,
//     required this.showNotifications,
//     required this.showWidget,
//     required this.showWallpaper,
//     required this.showCity,
//     required this.onCitySelected,
//     required this.onWallpaperChanged,
//   });
//
//   final UserProfileService profile;
//   final MoodTheme theme;
//   final WeatherService weatherService;
//
//   /// Which items are still unasked (the shell seeds the rest).
//   final bool showNotifications;
//   final bool showWidget;
//   final bool showWallpaper;
//   final bool showCity;
//
//   /// A city was picked (GPS or search) and saved: the shell
//   /// reloads Home weather and points the Weather tab at it.
//   final ValueChanged<CityResult> onCitySelected;
//
//   /// Wallpaper choice saved: the shell applies the current
//   /// mood's artwork when sync is on.
//   final void Function(bool enabled, WallpaperTarget target) onWallpaperChanged;
//
//   @override
//   State<FirstRunSetupSheet> createState() => _FirstRunSetupSheetState();
// }
//
// class _FirstRunSetupSheetState extends State<FirstRunSetupSheet> {
//   bool _notificationsResolved = false;
//   bool _notificationsWorking = false;
//   String? _notificationsMessage;
//
//   bool _widgetResolved = false;
//   bool _widgetWorking = false;
//   String? _widgetMessage;
//
//   bool _wallpaperResolved = false;
//   late bool _wallpaperEnabled;
//   late WallpaperTarget _wallpaperTarget;
//   String? _wallpaperMessage;
//
//   bool _cityResolved = false;
//   bool _cityWorking = false;
//   String? _cityMessage;
//   late String _cityLabel;
//
//   @override
//   void initState() {
//     super.initState();
//     _wallpaperEnabled = widget.profile.wallpaperSyncEnabled;
//     _wallpaperTarget = widget.profile.wallpaperTarget;
//     _cityLabel = _currentCityLabel();
//   }
//
//   bool get _working => _notificationsWorking || _widgetWorking || _cityWorking;
//
//   bool get _allResolved =>
//       (!widget.showNotifications || _notificationsResolved) &&
//       (!widget.showWidget || _widgetResolved) &&
//       (!widget.showWallpaper || _wallpaperResolved) &&
//       (!widget.showCity || _cityResolved);
//
//   String _currentCityLabel() {
//     final CityResult? last = widget.profile.weatherLastCity;
//     if (last != null && last.name.isNotEmpty) {
//       return last.country.isEmpty ? last.name : '${last.name}, ${last.country}';
//     }
//     final String city = widget.profile.cityName.trim();
//     if (city.isNotEmpty) return city;
//     return 'Kharian, Pakistan';
//   }
//
//   String get _reminderTimeLabel {
//     final (int hour, int minute) = widget.profile.reminderTime;
//     final int hour12 = hour % 12 == 0 ? 12 : hour % 12;
//     final String period = hour < 12 ? 'AM' : 'PM';
//     return '$hour12:${minute.toString().padLeft(2, '0')} $period';
//   }
//
//   // -----------------------------------------------------------------
//   // Daily reminders
//   // -----------------------------------------------------------------
//
//   Future<void> _allowNotifications() async {
//     if (_notificationsWorking || _notificationsResolved) return;
//     setState(() {
//       _notificationsWorking = true;
//       _notificationsMessage = null;
//     });
//     final bool granted = await ReminderService.requestPermission();
//     if (!mounted) return;
//     if (!granted) {
//       // The toggle always reflects reality: a reminder left on
//       // from before permission was revoked turns off here.
//       await widget.profile.setReminderEnabled(false);
//       await ReminderService.cancel();
//       await widget.profile.setSetupNotificationsPrompt('skipped');
//       if (!mounted) return;
//       setState(() {
//         _notificationsWorking = false;
//         _notificationsResolved = true;
//         _notificationsMessage =
//             'Notifications are off. You can turn the daily '
//             'reminder on later in Settings.';
//       });
//       return;
//     }
//     final (int hour, int minute) = widget.profile.reminderTime;
//     final bool scheduled = await ReminderService.scheduleDaily(
//       TimeOfDay(hour: hour, minute: minute),
//       snapshot: widget.profile.lastReminderWeather,
//     );
//     if (!mounted) return;
//     if (!scheduled) {
//       // Permission is granted but scheduling failed on this
//       // device: stay unresolved so Allow can be retried, and
//       // say so plainly instead of pretending it is on.
//       setState(() {
//         _notificationsWorking = false;
//         _notificationsMessage =
//             'Permission allowed, but the reminder could not be '
//             'scheduled on this device. Try again, or set it in '
//             'Settings.';
//       });
//       return;
//     }
//     await widget.profile.setReminderEnabled(true);
//     await widget.profile.setSetupNotificationsPrompt('granted');
//     if (!mounted) return;
//     setState(() {
//       _notificationsWorking = false;
//       _notificationsResolved = true;
//       _notificationsMessage =
//           'Daily reminder on — every day at $_reminderTimeLabel.';
//     });
//   }
//
//   Future<void> _skipNotifications() async {
//     if (_notificationsWorking || _notificationsResolved) return;
//     // Same reality rule as a denial: skipping while permission
//     // is not granted leaves the reminder off.
//     await widget.profile.setReminderEnabled(false);
//     await ReminderService.cancel();
//     await widget.profile.setSetupNotificationsPrompt('skipped');
//     if (!mounted) return;
//     setState(() {
//       _notificationsResolved = true;
//       _notificationsMessage = 'Skipped — turn it on anytime in Settings.';
//     });
//   }
//
//   // -----------------------------------------------------------------
//   // Home-screen widget
//   // -----------------------------------------------------------------
//
//   Future<void> _addWidget() async {
//     if (_widgetWorking || _widgetResolved) return;
//     setState(() {
//       _widgetWorking = true;
//       _widgetMessage = null;
//     });
//     final bool prompted = await HomeWidgetService.requestPin();
//     await widget.profile.setSetupWidgetPrompt('asked');
//     if (!mounted) return;
//     setState(() {
//       _widgetWorking = false;
//       _widgetResolved = true;
//       _widgetMessage = prompted
//           ? 'Follow the prompt to place the widget on your '
//                 'home screen.'
//           : 'This launcher cannot add it automatically — '
//                 'long-press your home screen → Widgets → '
//                 'Mood Weather.';
//     });
//   }
//
//   Future<void> _skipWidget() async {
//     if (_widgetWorking || _widgetResolved) return;
//     await widget.profile.setSetupWidgetPrompt('skipped');
//     if (!mounted) return;
//     setState(() {
//       _widgetResolved = true;
//       _widgetMessage = 'Skipped — add it anytime from Settings.';
//     });
//   }
//
//   // -----------------------------------------------------------------
//   // Wallpaper Sync
//   // -----------------------------------------------------------------
//
//   Future<void> _saveWallpaperChoice() async {
//     await widget.profile.setWallpaperSyncEnabled(_wallpaperEnabled);
//     await widget.profile.setWallpaperTarget(_wallpaperTarget);
//     await widget.profile.setSetupWallpaperPrompt('chosen');
//     widget.onWallpaperChanged(_wallpaperEnabled, _wallpaperTarget);
//   }
//
//   Future<void> _chooseWallpaperEnabled(bool enabled) async {
//     setState(() {
//       _wallpaperEnabled = enabled;
//       _wallpaperResolved = true;
//       _wallpaperMessage = enabled
//           ? 'On — your background will follow your mood '
//                 '(${_wallpaperTarget.label}).'
//           : 'Off — your wallpaper stays as you set it.';
//     });
//     await _saveWallpaperChoice();
//   }
//
//   Future<void> _chooseWallpaperTarget(WallpaperTarget target) async {
//     setState(() {
//       _wallpaperTarget = target;
//       _wallpaperResolved = true;
//       _wallpaperMessage = _wallpaperEnabled
//           ? 'On — your background will follow your mood '
//                 '(${target.label}).'
//           : 'Off — your wallpaper stays as you set it.';
//     });
//     await _saveWallpaperChoice();
//   }
//
//   // -----------------------------------------------------------------
//   // Weather city
//   // -----------------------------------------------------------------
//
//   /// Saves a picked city exactly like Settings → Default
//   /// Weather City: onboarding city + Weather-tab recents + last
//   /// city, then the shell reloads Home and the Weather tab.
//   Future<void> _saveCity(CityResult city) async {
//     if (_cityWorking || _cityResolved) return;
//     setState(() {
//       _cityWorking = true;
//       _cityMessage = null;
//     });
//     await widget.profile.setCity(
//       name: city.name,
//       latitude: city.latitude,
//       longitude: city.longitude,
//     );
//     await widget.profile.addWeatherSavedCity(city);
//     await widget.profile.setWeatherLastCity(city);
//     await widget.profile.setSetupCityPrompt('chosen');
//     widget.onCitySelected(city);
//     if (!mounted) return;
//     setState(() {
//       _cityWorking = false;
//       _cityResolved = true;
//       _cityLabel = city.country.isEmpty
//           ? city.name
//           : '${city.name}, ${city.country}';
//       _cityMessage = 'Weather city set to $_cityLabel.';
//     });
//   }
//
//   Future<void> _useCurrentLocation() async {
//     if (_cityWorking || _cityResolved) return;
//     setState(() {
//       _cityWorking = true;
//       _cityMessage = null;
//     });
//     final position = await WeatherService.resolveDevicePosition();
//     if (!mounted) return;
//     if (position == null) {
//       setState(() {
//         _cityWorking = false;
//         _cityMessage =
//             'Location is unavailable or permission was denied. '
//             'Search for your city instead, or keep $_cityLabel.';
//       });
//       return;
//     }
//     final KnownCity? near = nearestKnownCity(
//       position.latitude,
//       position.longitude,
//     );
//     setState(() => _cityWorking = false);
//     await _saveCity(
//       CityResult(
//         name: near?.name ?? 'Your location',
//         admin1: near?.admin1 ?? '',
//         country: near == null ? '' : 'Pakistan',
//         latitude: position.latitude,
//         longitude: position.longitude,
//       ),
//     );
//   }
//
//   void _searchCity() {
//     if (_cityWorking || _cityResolved) return;
//     showModalBottomSheet<void>(
//       context: context,
//       isScrollControlled: true,
//       useSafeArea: true,
//       backgroundColor: Colors.transparent,
//       builder: (context) => CitySearchSheet(
//         service: widget.weatherService,
//         onCitySelected: (CityResult city) => unawaited(_saveCity(city)),
//         onUseMyLocation: () => unawaited(_useCurrentLocation()),
//         onUseDefault: () => unawaited(
//           _saveCity(
//             const CityResult(
//               name: WeatherService.kharianName,
//               admin1: 'Punjab',
//               country: 'Pakistan',
//               latitude: WeatherService.kharianLatitude,
//               longitude: WeatherService.kharianLongitude,
//             ),
//           ),
//         ),
//       ),
//     );
//   }
//
//   Future<void> _keepCity() async {
//     if (_cityWorking || _cityResolved) return;
//     await widget.profile.setSetupCityPrompt('skipped');
//     if (!mounted) return;
//     setState(() {
//       _cityResolved = true;
//       _cityMessage = 'Keeping $_cityLabel.';
//     });
//   }
//
//   // -----------------------------------------------------------------
//   // Layout
//   // -----------------------------------------------------------------
//
//   @override
//   Widget build(BuildContext context) {
//     final MoodTheme theme = widget.theme;
//     final Size screenSize = MediaQuery.sizeOf(context);
//     final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
//     final double usableHeight = (screenSize.height - keyboardInset).clamp(
//       0.0,
//       screenSize.height,
//     );
//     final double maxHeight = usableHeight * 0.92 < screenSize.height * 0.88
//         ? usableHeight * 0.92
//         : screenSize.height * 0.88;
//     return PopScope(
//       // Never dismiss mid-action (permission dialog, pin prompt,
//       // GPS): the outcome flag must land before the sheet goes.
//       canPop: !_working,
//       child: SafeArea(
//         top: false,
//         child: Padding(
//           padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + keyboardInset),
//           child: ConstrainedBox(
//             constraints: BoxConstraints(maxHeight: maxHeight),
//             child: GlassCard(
//               accent: theme.accent,
//               theme: theme,
//               borderRadius: 28,
//               padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
//               child: SingleChildScrollView(
//                 physics: kLightScrollPhysics,
//                 child: Column(
//                   mainAxisSize: MainAxisSize.min,
//                   crossAxisAlignment: CrossAxisAlignment.stretch,
//                   children: [
//                     Row(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Expanded(
//                           child: Column(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               Text(
//                                 'Make Mood Weather yours',
//                                 maxLines: 2,
//                                 overflow: TextOverflow.ellipsis,
//                                 style: AppFonts.jakarta(
//                                   color: theme.textPrimary,
//                                   fontSize: 20,
//                                   fontWeight: FontWeight.w800,
//                                 ),
//                               ),
//                               const SizedBox(height: 4),
//                               Text(
//                                 'A few quick choices — each one '
//                                 'saves right away, and you can '
//                                 'change them anytime in Settings.',
//                                 maxLines: 4,
//                                 overflow: TextOverflow.ellipsis,
//                                 style: AppFonts.jakarta(
//                                   color: theme.textSecondary,
//                                   fontSize: 13,
//                                   height: 1.35,
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),
//                         IconButton(
//                           onPressed: _working
//                               ? null
//                               : () => Navigator.of(context).pop(),
//                           icon: Icon(Icons.close, color: theme.textSecondary),
//                           tooltip: 'Close',
//                         ),
//                       ],
//                     ),
//                     const SizedBox(height: 16),
//                     if (widget.showNotifications) ...[
//                       _item(
//                         icon: Icons.notifications_outlined,
//                         title: 'Daily mood reminders',
//                         subtitle:
//                             'A gentle weather-aware check-in '
//                             'every day at $_reminderTimeLabel.',
//                         message: _notificationsMessage,
//                         resolved: _notificationsResolved,
//                         child: _actionRow(
//                           primaryLabel: _notificationsWorking
//                               ? 'Asking…'
//                               : 'Allow notifications',
//                           onPrimary:
//                               _notificationsWorking || _notificationsResolved
//                               ? null
//                               : _allowNotifications,
//                           secondaryLabel: 'Not now',
//                           onSecondary:
//                               _notificationsWorking || _notificationsResolved
//                               ? null
//                               : _skipNotifications,
//                         ),
//                       ),
//                       const SizedBox(height: 12),
//                     ],
//                     if (widget.showWidget) ...[
//                       _item(
//                         icon: Icons.widgets_outlined,
//                         title: 'Add home screen widget',
//                         subtitle:
//                             'Your mood, temperature and quote '
//                             'at a glance on your home screen.',
//                         message: _widgetMessage,
//                         resolved: _widgetResolved,
//                         child: _actionRow(
//                           primaryLabel: _widgetWorking
//                               ? 'Opening…'
//                               : 'Add widget',
//                           onPrimary: _widgetWorking || _widgetResolved
//                               ? null
//                               : _addWidget,
//                           secondaryLabel: 'Later',
//                           onSecondary: _widgetWorking || _widgetResolved
//                               ? null
//                               : _skipWidget,
//                         ),
//                       ),
//                       const SizedBox(height: 12),
//                     ],
//                     if (widget.showWallpaper) ...[
//                       _item(
//                         icon: Icons.wallpaper_outlined,
//                         title: 'Wallpaper sync with mood',
//                         subtitle:
//                             'Your phone background changes '
//                             'with your mood.',
//                         message: _wallpaperMessage,
//                         resolved: _wallpaperResolved,
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.stretch,
//                           children: [
//                             _segmented<bool>(
//                               options: const <bool>[true, false],
//                               labels: const <String>['On', 'Off'],
//                               selected: _wallpaperEnabled,
//                               onSelected: _chooseWallpaperEnabled,
//                             ),
//                             const SizedBox(height: 10),
//                             Row(
//                               children: [
//                                 Flexible(
//                                   child: Text(
//                                     'Apply to',
//                                     maxLines: 1,
//                                     overflow: TextOverflow.ellipsis,
//                                     style: AppFonts.jakarta(
//                                       color: theme.textPrimary,
//                                       fontSize: 13.5,
//                                       fontWeight: FontWeight.w700,
//                                     ),
//                                   ),
//                                 ),
//                                 const SizedBox(width: 12),
//                                 Expanded(
//                                   child: _segmented<WallpaperTarget>(
//                                     options: const <WallpaperTarget>[
//                                       WallpaperTarget.home,
//                                       WallpaperTarget.lock,
//                                       WallpaperTarget.both,
//                                     ],
//                                     labels: const <String>[
//                                       'Home',
//                                       'Lock',
//                                       'Both',
//                                     ],
//                                     selected: _wallpaperTarget,
//                                     onSelected: _chooseWallpaperTarget,
//                                   ),
//                                 ),
//                               ],
//                             ),
//                           ],
//                         ),
//                       ),
//                       const SizedBox(height: 12),
//                     ],
//                     if (widget.showCity) ...[
//                       _item(
//                         icon: Icons.location_city_outlined,
//                         title: 'Your city',
//                         subtitle:
//                             'Live weather for $_cityLabel. '
//                             'Use your current location or '
//                             'search for another city.',
//                         message: _cityMessage,
//                         resolved: _cityResolved,
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.stretch,
//                           children: [
//                             _actionRow(
//                               primaryLabel: _cityWorking
//                                   ? 'Finding you…'
//                                   : 'Use current location',
//                               onPrimary: _cityWorking || _cityResolved
//                                   ? null
//                                   : _useCurrentLocation,
//                               secondaryLabel: 'Search city',
//                               onSecondary: _cityWorking || _cityResolved
//                                   ? null
//                                   : _searchCity,
//                             ),
//                             Align(
//                               alignment: Alignment.centerRight,
//                               child: TextButton(
//                                 onPressed: _cityWorking || _cityResolved
//                                     ? null
//                                     : _keepCity,
//                                 style: TextButton.styleFrom(
//                                   foregroundColor: theme.textSecondary,
//                                 ),
//                                 child: Text(
//                                   'Keep $_cityLabel',
//                                   maxLines: 2,
//                                   overflow: TextOverflow.ellipsis,
//                                   textAlign: TextAlign.end,
//                                   style: AppFonts.jakarta(
//                                     fontSize: 13.5,
//                                     fontWeight: FontWeight.w700,
//                                   ),
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                       const SizedBox(height: 12),
//                     ],
//                     FilledButton(
//                       onPressed: _allResolved && !_working
//                           ? () => Navigator.of(context).pop()
//                           : null,
//                       style: FilledButton.styleFrom(
//                         // v1.12.1 — filledAccent: white label ≥4.8:1.
//                         backgroundColor: theme.filledAccent,
//                         foregroundColor: Colors.white,
//                         disabledBackgroundColor: const Color(0xFF3A3F5C),
//                         disabledForegroundColor: Colors.white70,
//                         padding: const EdgeInsets.symmetric(vertical: 14),
//                         shape: RoundedRectangleBorder(
//                           borderRadius: BorderRadius.circular(999),
//                         ),
//                       ),
//                       child: Text(
//                         'Done',
//                         maxLines: 1,
//                         overflow: TextOverflow.ellipsis,
//                         textAlign: TextAlign.center,
//                         style: AppFonts.jakarta(
//                           fontSize: 15,
//                           fontWeight: FontWeight.w800,
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//           ),
//         ),
//       ),
//     );
//   }
//
//   Widget _item({
//     required IconData icon,
//     required String title,
//     required String subtitle,
//     required String? message,
//     required bool resolved,
//     required Widget child,
//   }) {
//     final MoodTheme theme = widget.theme;
//     return GlassCard(
//       frosted: false,
//       accent: theme.accent,
//       theme: theme,
//       borderRadius: 20,
//       padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.stretch,
//         children: [
//           Row(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Container(
//                 width: 38,
//                 height: 38,
//                 decoration: BoxDecoration(
//                   color: theme.accent.withValues(alpha: 0.22),
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//                 alignment: Alignment.center,
//                 child: Icon(
//                   icon,
//                   // v1.12.1 — deepened on light scenes so the
//                   // glyph reads on its own accent tile.
//                   color: theme.isDarkScene ? theme.accent : theme.filledAccent,
//                   size: 21,
//                 ),
//               ),
//               const SizedBox(width: 12),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       title,
//                       maxLines: 2,
//                       overflow: TextOverflow.ellipsis,
//                       style: AppFonts.jakarta(
//                         color: theme.textPrimary,
//                         fontSize: 15.5,
//                         fontWeight: FontWeight.w800,
//                       ),
//                     ),
//                     const SizedBox(height: 3),
//                     Text(
//                       subtitle,
//                       maxLines: 4,
//                       overflow: TextOverflow.ellipsis,
//                       style: AppFonts.jakarta(
//                         color: theme.textPrimary.withValues(alpha: 0.88),
//                         fontSize: 13,
//                         height: 1.35,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//               if (resolved)
//                 Icon(
//                   Icons.check_circle,
//                   color: theme.isDarkScene ? theme.accent : theme.filledAccent,
//                   size: 20,
//                 ),
//             ],
//           ),
//           const SizedBox(height: 12),
//           child,
//           if (message != null) ...[
//             const SizedBox(height: 10),
//             Text(
//               message,
//               maxLines: 4,
//               overflow: TextOverflow.ellipsis,
//               style: AppFonts.jakarta(
//                 color: theme.textPrimary.withValues(alpha: 0.88),
//                 fontSize: 12.5,
//                 height: 1.35,
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ],
//         ],
//       ),
//     );
//   }
//
//   Widget _actionRow({
//     required String primaryLabel,
//     required VoidCallback? onPrimary,
//     required String secondaryLabel,
//     required VoidCallback? onSecondary,
//   }) {
//     final MoodTheme theme = widget.theme;
//     final Widget primary = FilledButton(
//       onPressed: onPrimary,
//       style: FilledButton.styleFrom(
//         // v1.12.1 — filledAccent: white label ≥4.8:1.
//         backgroundColor: theme.filledAccent,
//         foregroundColor: Colors.white,
//         disabledBackgroundColor: const Color(0xFF3A3F5C),
//         disabledForegroundColor: Colors.white70,
//         padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
//         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
//       ),
//       child: Text(
//         primaryLabel,
//         maxLines: 1,
//         overflow: TextOverflow.ellipsis,
//         textAlign: TextAlign.center,
//         style: AppFonts.jakarta(fontSize: 13.5, fontWeight: FontWeight.w800),
//       ),
//     );
//     final Widget secondary = TextButton(
//       onPressed: onSecondary,
//       style: TextButton.styleFrom(
//         foregroundColor: theme.textSecondary,
//         padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
//       ),
//       child: Text(
//         secondaryLabel,
//         maxLines: 1,
//         overflow: TextOverflow.ellipsis,
//         textAlign: TextAlign.center,
//         style: AppFonts.jakarta(fontSize: 13.5, fontWeight: FontWeight.w700),
//       ),
//     );
//     // v1.13.2 — on narrow phones the sheet/card/item padding
//     // leaves ~256dp inside an item, too little for long label
//     // pairs ("Use current location" + "Search city") side by
//     // side: the primary label wrapped/clipped and the
//     // secondary was squeezed off. Stack full-width there;
//     // share the row by flex when there is room.
//     return LayoutBuilder(
//       builder: (context, constraints) {
//         if (constraints.maxWidth < 280) {
//           return Column(
//             crossAxisAlignment: CrossAxisAlignment.stretch,
//             children: [primary, const SizedBox(height: 4), secondary],
//           );
//         }
//         return Row(
//           children: [
//             Expanded(flex: 3, child: primary),
//             const SizedBox(width: 8),
//             Expanded(flex: 2, child: secondary),
//           ],
//         );
//       },
//     );
//   }
//
//   Widget _segmented<T>({
//     required List<T> options,
//     required List<String> labels,
//     required T selected,
//     required ValueChanged<T> onSelected,
//   }) {
//     final MoodTheme theme = widget.theme;
//     return Container(
//       padding: const EdgeInsets.all(4),
//       decoration: BoxDecoration(
//         color: theme.textPrimary.withValues(alpha: 0.08),
//         borderRadius: BorderRadius.circular(999),
//         border: Border.all(color: theme.textPrimary.withValues(alpha: 0.10)),
//       ),
//       child: Row(
//         children: [
//           for (int i = 0; i < options.length; i++)
//             Expanded(
//               child: GestureDetector(
//                 onTap: () => onSelected(options[i]),
//                 child: Container(
//                   padding: const EdgeInsets.symmetric(vertical: 9),
//                   decoration: BoxDecoration(
//                     color: options[i] == selected
//                         ? theme.filledAccent
//                         : Colors.transparent,
//                     borderRadius: BorderRadius.circular(999),
//                   ),
//                   alignment: Alignment.center,
//                   child: Text(
//                     labels[i],
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     textAlign: TextAlign.center,
//                     style: AppFonts.jakarta(
//                       color: options[i] == selected
//                           ? Colors.white
//                           : theme.textPrimary.withValues(alpha: 0.9),
//                       fontSize: 13.5,
//                       fontWeight: FontWeight.w800,
//                     ),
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