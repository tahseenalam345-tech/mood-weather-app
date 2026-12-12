import 'package:local_auth/local_auth.dart';

import 'user_profile_service.dart';

/// What this device reports about biometric unlock (v1.15.0).
///
/// Android's local_auth implementation reports only `strong` /
/// `weak` classifications — never whether the enrolled sensor is
/// fingerprint or face. [sensorIdentityKnown] is therefore false
/// on Android, and Settings must not invent hardware presence:
/// it shows both biometric toggles with a plain note instead.
class AppLockAvailability {
  const AppLockAvailability({
    required this.deviceSupported,
    required this.canCheckBiometrics,
    required this.biometricTypes,
  });

  /// Biometrics or device credentials can authenticate at all.
  final bool deviceSupported;

  /// Device is capable of checking biometrics.
  final bool canCheckBiometrics;

  /// Enrolled/available types as reported by the platform.
  final List<BiometricType> biometricTypes;

  bool get hasFingerprint => biometricTypes.contains(BiometricType.fingerprint);

  bool get hasFace => biometricTypes.contains(BiometricType.face);

  /// Any enrolled biometric, including Android's generic
  /// strong/weak classifications.
  bool get hasAnyBiometric => biometricTypes.isNotEmpty;

  /// Platform named the actual sensor(s) (not Android today).
  bool get sensorIdentityKnown => hasFingerprint || hasFace;
}

/// Biometric / device-PIN App Lock (v1.6.0).
///
/// The lock protects the local mood journal and voice notes: when
/// it is on, the app shows the frosted lock screen on launch (and
/// again when it comes back from the background) and only lets the
/// user in after a successful authentication.
///
/// Honest real-world behaviour:
/// - Unlock methods (v1.15.0): PIN/pattern off + a biometric on
///   maps to `biometricOnly: true`; PIN/pattern on maps to
///   `biometricOnly: false` (device credential fallback allowed).
///   Android cannot select fingerprint-vs-face individually, and
///   may offer an enrolled biometric even when both biometric
///   toggles are off but PIN/pattern is on — the system prompt is
///   Android's, and Settings discloses this.
/// - [isAvailable] is false when the device supports neither
///   biometrics nor device credentials: Settings then keeps the
///   toggle off and says so plainly.
/// - A failed or cancelled auth returns false and the app stays
///   locked — there is no path in without auth.
/// - Every call is best-effort and never throws: on web (where
///   local_auth has no implementation) the lock simply reports
///   itself unavailable and the app keeps working.
class AppLockService {
  AppLockService._();

  static final LocalAuthentication _auth = LocalAuthentication();

  /// The one system prompt currently in flight, if any. Sharing
  /// it prevents stacked biometric/PIN prompts if a second
  /// caller asks while the first prompt is still showing.
  static Future<bool>? _inFlight;

  /// Lifecycle transitions caused by the system auth UI must not
  /// be mistaken for the user backgrounding the app. The prompt
  /// (especially the device-PIN fallback) can deliver
  /// inactive/paused/hidden and resumed events around dismissal;
  /// on some phones a trailing paused/hidden arrives AFTER the
  /// authenticate future has completed and the app has unlocked.
  /// Guarding only while the future is pending therefore caused
  /// an unlock → immediate re-lock → prompt loop. The guard now
  /// stays armed through dismissal and a short grace window.
  static DateTime? _lifecycleGuardUntil;

  static bool get lifecycleGuardActive {
    if (_inFlight != null) return true;
    final DateTime? until = _lifecycleGuardUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  /// Called by the root lifecycle observer when the app resumes.
  /// If that resume is the auth prompt dismissing, keep ignoring
  /// any trailing paused/hidden event for a brief moment; a
  /// genuine backgrounding after that still re-locks normally.
  static void noteAppResumed() {
    // Only extend a guard that is still armed. Extending after it
    // expired would re-arm a fail-open window on every resume for
    // the rest of the process lifetime, ignoring a genuine
    // backgrounding/screen-lock that lands inside it (v1.14.1).
    if (_inFlight != null || !lifecycleGuardActive) return;
    final DateTime trailingGuard = DateTime.now().add(
      const Duration(milliseconds: 750),
    );
    if (trailingGuard.isAfter(_lifecycleGuardUntil!)) {
      _lifecycleGuardUntil = trailingGuard;
    }
  }

  /// True when this device can authenticate at all — biometrics
  /// or device credentials. False on web / unsupported devices.
  static Future<bool> get isAvailable async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// True when at least one biometric is enrolled on the device.
  static Future<bool> get hasBiometrics async {
    try {
      return await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  /// Full availability snapshot for the Settings App Lock
  /// section. Each platform call fails independently to a safe
  /// "not available" value; never throws.
  static Future<AppLockAvailability> availability() async {
    bool deviceSupported = false;
    bool canCheck = false;
    List<BiometricType> types = const <BiometricType>[];
    try {
      deviceSupported = await _auth.isDeviceSupported();
    } catch (_) {
      deviceSupported = false;
    }
    try {
      canCheck = await _auth.canCheckBiometrics;
    } catch (_) {
      canCheck = false;
    }
    try {
      types = await _auth.getAvailableBiometrics();
    } catch (_) {
      types = const <BiometricType>[];
    }
    return AppLockAvailability(
      deviceSupported: deviceSupported,
      canCheckBiometrics: canCheck,
      biometricTypes: types,
    );
  }

  /// Runs the system auth prompt under [options] (defaults:
  /// every method allowed, exactly the pre-v1.15.0 behaviour).
  /// [biometricOnlyOverride] forces the mapping for the Settings
  /// proof-auth when PIN/pattern is being turned off, and for
  /// the no-biometrics-enrolled recovery path. Returns true only
  /// on a successful authentication. Never throws.
  static Future<bool> authenticate({
    AppLockOptions options = const AppLockOptions(),
    bool? biometricOnlyOverride,
  }) {
    final Future<bool>? existing = _inFlight;
    if (existing != null) return existing;
    final bool biometricOnly = biometricOnlyOverride ?? options.biometricOnly;

    late final Future<bool> prompt;
    prompt = () async {
      try {
        return await _auth.authenticate(
          localizedReason: biometricOnly
              ? 'Unlock with your fingerprint or face'
              : 'Unlock your private Mood Weather journal',
          biometricOnly: biometricOnly,
          // Sticky auth: the prompt survives the app briefly
          // backgrounding (e.g. the device-credential activity).
          persistAcrossBackgrounding: true,
        );
      } catch (_) {
        return false;
      } finally {
        if (identical(_inFlight, prompt)) _inFlight = null;
        // Arm the grace window at dismissal, not just while the
        // future is pending: lifecycle callbacks from the auth
        // activity can land after a successful unlock has
        // already been applied.
        _lifecycleGuardUntil = DateTime.now().add(
          const Duration(milliseconds: 1500),
        );
      }
    }();
    _inFlight = prompt;
    return prompt;
  }
}
