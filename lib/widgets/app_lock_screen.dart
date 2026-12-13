// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): App lock screen disabled; never shown.
// The entire original implementation is preserved below as comments. Nothing was deleted;
// import 'dart:ui';
//
// import 'package:material_ui/material_ui.dart';
//
// import '../services/app_lock_service.dart';
// import '../services/user_profile_service.dart';
// import '../theme/app_fonts.dart';
//
// /// Frosted-glass App Lock screen (v1.6.0).
// ///
// /// Shown instead of the whole app while the lock is engaged: the
// /// user authenticates with fingerprint / face / device PIN and
// /// only then does [onUnlocked] fire. A failed or cancelled auth
// /// leaves the screen exactly where it is — there is no way past
// /// it without authenticating.
// ///
// /// The prompt opens once, automatically, when the screen first
// /// appears; the Unlock button re-opens it after a failure or a
// /// cancel. The shared [AppLockService] lifecycle guard covers
// /// the prompt and its dismissal so the launch gate never
// /// re-locks underneath a successful unlock.
// class AppLockScreen extends StatefulWidget {
//   const AppLockScreen({
//     super.key,
//     required this.onUnlocked,
//     this.options = const AppLockOptions(),
//     this.onBiometricRecovery,
//   });
//
//   final VoidCallback onUnlocked;
//
//   /// Fired when a biometricOnly lock had to fall back to the
//   /// device credential (v1.15.1 lockout recovery): the caller
//   /// re-enables PIN/pattern in the saved options so the next
//   /// unlock is not a dead biometric prompt again.
//   final VoidCallback? onBiometricRecovery;
//
//   /// Unlock methods chosen in Settings (v1.15.0).
//   final AppLockOptions options;
//
//   @override
//   State<AppLockScreen> createState() => _AppLockScreenState();
// }
//
// class _AppLockScreenState extends State<AppLockScreen> {
//   bool _authenticating = false;
//   bool _autoPrompted = false;
//   bool _failed = false;
//
//   /// Device biometric snapshot (v1.15.1): drives sensor-honest
//   /// copy and the biometricOnly availability pre-check.
//   AppLockAvailability? _availability;
//
//   /// Biometrics cannot answer (none enrolled / broken / Android
//   /// lockout): the prompt falls back to the device credential
//   /// and a success re-enables PIN/pattern in saved options, so
//   /// clear-data is never the only escape (v1.15.1).
//   bool _recoveryMode = false;
//
//   @override
//   void initState() {
//     super.initState();
//     WidgetsBinding.instance.addPostFrameCallback((_) {
//       if (mounted && !_autoPrompted) {
//         _autoPrompted = true;
//         _authenticate();
//       }
//     });
//   }
//
//   Future<void> _authenticate() async {
//     if (_authenticating) return;
//     setState(() {
//       _authenticating = true;
//       _failed = false;
//     });
//     bool ok = false;
//     bool recovered = false;
//     if (widget.options.biometricOnly && !_recoveryMode) {
//       // Availability pre-check: a biometricOnly lock with no
//       // biometric enrolled/available can never open — go
//       // straight to the device credential. When biometrics are
//       // enrolled this changes nothing: the normal biometricOnly
//       // prompt below runs exactly as before.
//       final AppLockAvailability availability =
//           await AppLockService.availability();
//       if (!mounted) return;
//       _availability = availability;
//       if (!availability.hasAnyBiometric ||
//           !availability.canCheckBiometrics) {
//         setState(() => _recoveryMode = true);
//       }
//     } else if (_availability == null) {
//       // Copy only (sensor-honest wording); never blocks unlock.
//       AppLockService.availability().then((AppLockAvailability a) {
//         if (mounted) setState(() => _availability = a);
//       });
//     }
//     if (_recoveryMode) {
//       ok = await AppLockService.authenticate(
//         options: widget.options,
//         biometricOnlyOverride: false,
//       );
//       recovered = ok;
//     } else {
//       final AppLockAuthResult result =
//           await AppLockService.authenticateDetailed(options: widget.options);
//       if (result == AppLockAuthResult.biometricUnavailable &&
//           widget.options.biometricOnly) {
//         // Permanent biometric failure (lockout / broken sensor):
//         // same-tap fallback to the device credential instead of
//         // retrying a dead prompt forever.
//         if (!mounted) return;
//         setState(() => _recoveryMode = true);
//         ok = await AppLockService.authenticate(
//           options: widget.options,
//           biometricOnlyOverride: false,
//         );
//         recovered = ok;
//       } else {
//         ok = result == AppLockAuthResult.success;
//       }
//     }
//     if (!mounted) return;
//     setState(() => _authenticating = false);
//     if (ok) {
//       if (recovered) widget.onBiometricRecovery?.call();
//       widget.onUnlocked();
//     } else {
//       // Failed / cancelled: stay locked, say so plainly, and let
//       // the user try again. Never let anyone in without auth.
//       setState(() => _failed = true);
//     }
//   }
//
//   /// Sensor-honest unlock copy (v1.15.1): names fingerprint/face
//   /// only where the platform actually reports that sensor and
//   /// the method is enabled; Android (strong/weak only) gets
//   /// plain "biometrics" — no "fingerprint or face" overpromise.
//   String get _unlockCopy {
//     const String prefix =
//         'Your mood journal and voice notes are private. ';
//     if (_recoveryMode) {
//       return '${prefix}Biometrics aren’t available on this '
//           'device right now. Unlock with your device PIN or '
//           'pattern.';
//     }
//     final AppLockAvailability? availability = _availability;
//     final bool fingerprint = widget.options.fingerprint &&
//         (availability == null ||
//             !availability.sensorIdentityKnown ||
//             availability.hasFingerprint);
//     final bool face = widget.options.face &&
//         (availability == null ||
//             !availability.sensorIdentityKnown ||
//             availability.hasFace);
//     final bool named = availability?.sensorIdentityKnown ?? false;
//     final String biometric = !widget.options.anyBiometric
//         ? ''
//         : named && fingerprint && face
//         ? 'your fingerprint or face'
//         : named && fingerprint
//         ? 'your fingerprint'
//         : named && face
//         ? 'your face'
//         : 'your biometrics';
//     if (widget.options.biometricOnly) {
//       return '${prefix}Unlock with $biometric.';
//     }
//     if (widget.options.anyBiometric) {
//       return '${prefix}Unlock with $biometric or your device '
//           'PIN.';
//     }
//     return '${prefix}Unlock with your device PIN or pattern.';
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     // v1.11.1 — transparent Material: the lock screen replaces
//     // the whole app (no Scaffold above it), so its Text needs a
//     // Material ancestor or debug builds underline it yellow.
//     return Material(
//       type: MaterialType.transparency,
//       child: Container(
//         decoration: const BoxDecoration(
//           gradient: LinearGradient(
//             begin: Alignment.topCenter,
//             end: Alignment.bottomCenter,
//             colors: [Color(0xFF11131F), Color(0xFF1B1F32), Color(0xFF151828)],
//             stops: [0.0, 0.55, 1.0],
//           ),
//         ),
//         child: SafeArea(
//           child: Center(
//             child: SingleChildScrollView(
//               padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
//               child: Column(
//                 mainAxisSize: MainAxisSize.min,
//                 children: [
//                   // v1.11.0 — the real 3D liquid-orb logo on the
//                   // frosted tile (decoded at display size, per the
//                   // v1.9.1 perf rules); the lock glyph remains as
//                   // the fallback if the asset is ever missing.
//                   ClipRRect(
//                     borderRadius: BorderRadius.circular(32),
//                     child: BackdropFilter(
//                       filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
//                       child: Container(
//                         width: 88,
//                         height: 88,
//                         decoration: BoxDecoration(
//                           color: Colors.white.withValues(alpha: 0.08),
//                           borderRadius: BorderRadius.circular(32),
//                         ),
//                         alignment: Alignment.center,
//                         child: Image.asset(
//                           'assets/icon/app_icon.png',
//                           width: 72,
//                           height: 72,
//                           cacheWidth: 216,
//                           cacheHeight: 216,
//                           filterQuality: FilterQuality.medium,
//                           errorBuilder: (context, error, stackTrace) =>
//                               const Icon(
//                                 Icons.lock_outline,
//                                 color: Color(0xFFB7C3F5),
//                                 size: 40,
//                               ),
//                         ),
//                       ),
//                     ),
//                   ),
//                   const SizedBox(height: 28),
//                   Text(
//                     'Mood Weather is Locked',
//                     maxLines: 2,
//                     overflow: TextOverflow.ellipsis,
//                     textAlign: TextAlign.center,
//                     style: AppFonts.jakarta(
//                       color: const Color(0xFFF5F7FA),
//                       fontSize: 22,
//                       fontWeight: FontWeight.w700,
//                     ),
//                   ),
//                   const SizedBox(height: 10),
//                   Text(
//                     _unlockCopy,
//                     maxLines: 4,
//                     overflow: TextOverflow.ellipsis,
//                     textAlign: TextAlign.center,
//                     style: AppFonts.jakarta(
//                       color: const Color(0xFF9AA3B8),
//                       fontSize: 14,
//                       height: 1.5,
//                     ),
//                   ),
//                   if (_failed) ...[
//                     const SizedBox(height: 16),
//                     Text(
//                       'Couldn’t unlock — try again.',
//                       maxLines: 2,
//                       overflow: TextOverflow.ellipsis,
//                       textAlign: TextAlign.center,
//                       style: AppFonts.jakarta(
//                         color: const Color(0xFFFF9AA2),
//                         fontSize: 13,
//                         fontWeight: FontWeight.w600,
//                       ),
//                     ),
//                   ],
//                   const SizedBox(height: 32),
//                   SizedBox(
//                     width: double.infinity,
//                     child: ElevatedButton.icon(
//                       onPressed: _authenticating ? null : _authenticate,
//                       icon: _authenticating
//                           ? const SizedBox(
//                               width: 18,
//                               height: 18,
//                               child: CircularProgressIndicator(
//                                 strokeWidth: 2,
//                                 // v1.12.1 — spinner sits on the
//                                 // disabled fill, not the white one.
//                                 color: Colors.white70,
//                               ),
//                             )
//                           : Icon(
//                               widget.options.anyBiometric && !_recoveryMode
//                                   ? Icons.fingerprint
//                                   : Icons.lock_outline,
//                               color: const Color(0xFF11131F),
//                             ),
//                       label: Text(
//                         _authenticating
//                             ? 'Waiting for unlock…'
//                             : _recoveryMode
//                             ? 'Unlock with PIN / Pattern'
//                             : widget.options.biometricOnly
//                             ? 'Unlock with Biometrics'
//                             : 'Unlock',
//                         maxLines: 1,
//                         overflow: TextOverflow.ellipsis,
//                         textAlign: TextAlign.center,
//                         style: AppFonts.jakarta(
//                           fontSize: 16,
//                           fontWeight: FontWeight.w700,
//                         ),
//                       ),
//                       style: ElevatedButton.styleFrom(
//                         backgroundColor: Colors.white.withValues(alpha: 0.92),
//                         foregroundColor: const Color(0xFF11131F),
//                         disabledBackgroundColor: const Color(0xFF3A3F5C),
//                         disabledForegroundColor: Colors.white70,
//                         padding: const EdgeInsets.symmetric(
//                           horizontal: 16,
//                           vertical: 15,
//                         ),
//                         shape: RoundedRectangleBorder(
//                           borderRadius: BorderRadius.circular(16),
//                         ),
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }
//