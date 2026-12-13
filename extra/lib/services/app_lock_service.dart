// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): App lock (mobile lock) disabled; app opens straight to the auth/home flow.
// The entire original implementation is preserved below as comments. Nothing was deleted;
// import 'package:local_auth/local_auth.dart';
//
// import 'user_profile_service.dart';
//
// /// What this device reports about biometric unlock (v1.15.0).
// ///
// /// Android's local_auth implementation reports only `strong` /
// /// `weak` classifications — never whether the enrolled sensor is
// /// fingerprint or face. [sensorIdentityKnown] is therefore false
// /// on Android, and Settings must not invent hardware presence:
// /// it shows both biometric toggles with a plain note instead.
// class AppLockAvailability {
//   const AppLockAvailability({
//     required this.deviceSupported,
//     required this.canCheckBiometrics,
//     required this.biometricTypes,
//   });
//
//   /// Biometrics or device credentials can authenticate at all.
//   final bool deviceSupported;
//
//   /// Device is capable of checking biometrics.
//   final bool canCheckBiometrics;
//
//   /// Enrolled/available types as reported by the platform.
//   final List<BiometricType> biometricTypes;
//
//   bool get hasFingerprint => biometricTypes.contains(BiometricType.fingerprint);
//
//   bool get hasFace => biometricTypes.contains(BiometricType.face);
//
//   /// Any enrolled biometric, including Android's generic
//   /// strong/weak classifications.
//   bool get hasAnyBiometric => biometricTypes.isNotEmpty;
//
//   /// Platform named the actual sensor(s) (not Android today).
//   bool get sensorIdentityKnown => hasFingerprint || hasFace;
// }
//
// /// Outcome of one auth prompt (v1.15.1). [biometricUnavailable]
// /// is the lockout-recovery trigger: biometricOnly was requested
// /// but biometrics cannot answer (none enrolled, no/broken
// /// hardware, Android biometric lockout after failed attempts,
// /// or the user asked for the fallback) — the caller falls back
// /// to the device credential instead of retrying a dead prompt
// /// forever. Ordinary failure/cancel stays [failed].
// enum AppLockAuthResult { success, failed, biometricUnavailable }
//
// /// Biometric / device-PIN App Lock (v1.6.0).
// ///
// /// The lock protects the local mood journal and voice notes: when
// /// it is on, the app shows the frosted lock screen on launch (and
// /// again when it comes back from the background) and only lets the
// /// user in after a successful authentication.
// ///
// /// Honest real-world behaviour:
// /// - Unlock methods (v1.15.0): PIN/pattern off + a biometric on
// ///   maps to `biometricOnly: true`; PIN/pattern on maps to
// ///   `biometricOnly: false` (device credential fallback allowed).
// ///   Android cannot select fingerprint-vs-face individually, and
// ///   may offer an enrolled biometric even when both biometric
// ///   toggles are off but PIN/pattern is on — the system prompt is
// ///   Android's, and Settings discloses this.
// /// - [isAvailable] is false when the device supports neither
// ///   biometrics nor device credentials: Settings then keeps the
// ///   toggle off and says so plainly.
// /// - A failed or cancelled auth returns false and the app stays
// ///   locked — there is no path in without auth.
// /// - Every call is best-effort and never throws: on web (where
// ///   local_auth has no implementation) the lock simply reports
// ///   itself unavailable and the app keeps working.
// class AppLockService {
//   AppLockService._();
//
//   static final LocalAuthentication _auth = LocalAuthentication();
//
//   /// The one system prompt currently in flight, if any. Sharing
//   /// it prevents stacked biometric/PIN prompts if a second
//   /// caller asks while the first prompt is still showing.
//   static Future<AppLockAuthResult>? _inFlight;
//
//   /// Lifecycle transitions caused by the system auth UI must not
//   /// be mistaken for the user backgrounding the app. The prompt
//   /// (especially the device-PIN fallback) can deliver
//   /// inactive/paused/hidden and resumed events around dismissal;
//   /// on some phones a trailing paused/hidden arrives AFTER the
//   /// authenticate future has completed and the app has unlocked.
//   /// Guarding only while the future is pending therefore caused
//   /// an unlock → immediate re-lock → prompt loop.
//   ///
//   /// v1.15.1 — the guard is now a short, fixed trailing window:
//   /// prompt-caused events arrive during the prompt or in the
//   /// same dismissal batch (tens of ms), so paused/hidden within
//   /// [trailingGuard] of dismissal is ignored, and anything
//   /// later is a GENUINE backgrounding that records/locks per
//   /// the lock-after setting. The old 1500 ms window (+750 ms
//   /// resume extension) was fail-open: unlock → Home inside
//   /// ~1.5 s was ignored and the app stayed unlocked
//   /// indefinitely even on "Immediately". 500 ms is a generous
//   /// multiple of dismissal-batch delivery, yet shorter than a
//   /// human unlock-then-Home gesture sequence, so:
//   /// - normal unlock: trailing events land inside 500 ms,
//   ///   ignored — no re-lock loop;
//   /// - unlock → Home after 500 ms: genuine — locks (or starts
//   ///   the grace clock) exactly per the setting;
//   /// - grace timings measure from that genuine event, as
//   ///   before. Residual: a Home press inside 500 ms of
//   ///   dismissal is still treated as prompt-caused.
//   static const Duration trailingGuard = Duration(milliseconds: 500);
//   static DateTime? _authDismissedAt;
//
//   static bool get lifecycleGuardActive {
//     if (_inFlight != null) return true;
//     final DateTime? dismissedAt = _authDismissedAt;
//     return dismissedAt != null &&
//         DateTime.now().difference(dismissedAt) < trailingGuard;
//   }
//
//   /// Called by the root lifecycle observer when the app resumes.
//   /// Deliberately does NOT extend the guard (v1.15.1): the
//   /// trailing window is anchored at dismissal, and extending it
//   /// on resume was half of the fail-open window above.
//   static void noteAppResumed() {}
//
//   /// True when this device can authenticate at all — biometrics
//   /// or device credentials. False on web / unsupported devices.
//   static Future<bool> get isAvailable async {
//     try {
//       return await _auth.isDeviceSupported();
//     } catch (_) {
//       return false;
//     }
//   }
//
//   /// True when at least one biometric is enrolled on the device.
//   static Future<bool> get hasBiometrics async {
//     try {
//       return await _auth.canCheckBiometrics;
//     } catch (_) {
//       return false;
//     }
//   }
//
//   /// Full availability snapshot for the Settings App Lock
//   /// section. Each platform call fails independently to a safe
//   /// "not available" value; never throws.
//   static Future<AppLockAvailability> availability() async {
//     bool deviceSupported = false;
//     bool canCheck = false;
//     List<BiometricType> types = const <BiometricType>[];
//     try {
//       deviceSupported = await _auth.isDeviceSupported();
//     } catch (_) {
//       deviceSupported = false;
//     }
//     try {
//       canCheck = await _auth.canCheckBiometrics;
//     } catch (_) {
//       canCheck = false;
//     }
//     try {
//       types = await _auth.getAvailableBiometrics();
//     } catch (_) {
//       types = const <BiometricType>[];
//     }
//     return AppLockAvailability(
//       deviceSupported: deviceSupported,
//       canCheckBiometrics: canCheck,
//       biometricTypes: types,
//     );
//   }
//
//   /// Runs the system auth prompt under [options] (defaults:
//   /// every method allowed, exactly the pre-v1.15.0 behaviour).
//   /// [biometricOnlyOverride] forces the mapping for the Settings
//   /// proof-auth when PIN/pattern is being turned off, and for
//   /// the no-biometrics-enrolled recovery path. Returns true only
//   /// on a successful authentication. Never throws.
//   static Future<bool> authenticate({
//     AppLockOptions options = const AppLockOptions(),
//     bool? biometricOnlyOverride,
//   }) async {
//     final AppLockAuthResult result = await authenticateDetailed(
//       options: options,
//       biometricOnlyOverride: biometricOnlyOverride,
//     );
//     return result == AppLockAuthResult.success;
//   }
//
//   /// [authenticate] with the failure kind preserved, for the
//   /// biometricOnly lockout-recovery paths (lock screen +
//   /// Settings): [AppLockAuthResult.biometricUnavailable] means
//   /// retrying the same biometric prompt can never succeed, so
//   /// the caller falls back to the device credential and
//   /// re-enables PIN/pattern in the saved options. When
//   /// biometrics work, the biometricOnly path is unchanged.
//   static Future<AppLockAuthResult> authenticateDetailed({
//     AppLockOptions options = const AppLockOptions(),
//     bool? biometricOnlyOverride,
//   }) {
//     final Future<AppLockAuthResult>? existing = _inFlight;
//     if (existing != null) return existing;
//     final bool biometricOnly = biometricOnlyOverride ?? options.biometricOnly;
//
//     late final Future<AppLockAuthResult> prompt;
//     prompt = () async {
//       try {
//         final bool ok = await _auth.authenticate(
//           localizedReason: biometricOnly
//               ? 'Unlock with your biometrics'
//               : 'Unlock your private Mood Weather journal',
//           biometricOnly: biometricOnly,
//           // Sticky auth: the prompt survives the app briefly
//           // backgrounding (e.g. the device-credential activity).
//           persistAcrossBackgrounding: true,
//         );
//         return ok ? AppLockAuthResult.success : AppLockAuthResult.failed;
//       } on LocalAuthException catch (e) {
//         if (biometricOnly && _isBiometricUnavailable(e.code)) {
//           return AppLockAuthResult.biometricUnavailable;
//         }
//         return AppLockAuthResult.failed;
//       } catch (_) {
//         return AppLockAuthResult.failed;
//       } finally {
//         if (identical(_inFlight, prompt)) _inFlight = null;
//         // Anchor the trailing guard at dismissal, not just
//         // while the future is pending: lifecycle callbacks from
//         // the auth activity can land after a successful unlock
//         // has already been applied (see [trailingGuard]).
//         _authDismissedAt = DateTime.now();
//       }
//     }();
//     _inFlight = prompt;
//     return prompt;
//   }
//
//   /// Error codes where a biometricOnly prompt cannot succeed
//   /// and the device credential is the only way in (v1.15.1):
//   /// nothing enrolled, no/temporarily-unavailable hardware,
//   /// Android biometric lockout (temporary or until credential),
//   /// the user asking for the fallback, or a device-level error
//   /// (broken sensor). Cancel/timeout/system-cancel are ordinary
//   /// failures — the biometric prompt may simply be retried.
//   static bool _isBiometricUnavailable(LocalAuthExceptionCode code) {
//     switch (code) {
//       case LocalAuthExceptionCode.noBiometricsEnrolled:
//       case LocalAuthExceptionCode.noBiometricHardware:
//       case LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable:
//       case LocalAuthExceptionCode.temporaryLockout:
//       case LocalAuthExceptionCode.biometricLockout:
//       case LocalAuthExceptionCode.userRequestedFallback:
//       case LocalAuthExceptionCode.deviceError:
//         return true;
//       case LocalAuthExceptionCode.authInProgress:
//       case LocalAuthExceptionCode.uiUnavailable:
//       case LocalAuthExceptionCode.userCanceled:
//       case LocalAuthExceptionCode.timeout:
//       case LocalAuthExceptionCode.systemCanceled:
//       case LocalAuthExceptionCode.noCredentialsSet:
//       case LocalAuthExceptionCode.unknownError:
//         return false;
//     }
//   }
// }
//