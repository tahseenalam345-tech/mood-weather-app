import 'package:local_auth/local_auth.dart';

/// Biometric / device-PIN App Lock (v1.6.0).
///
/// The lock protects the local mood journal and voice notes: when
/// it is on, the app shows the frosted lock screen on launch (and
/// again when it comes back from the background) and only lets the
/// user in after a successful authentication.
///
/// Honest real-world behaviour:
/// - `biometricOnly: false` — a device with no biometric hardware
///   or nothing enrolled falls back to the device PIN / pattern,
///   so the lock still works there.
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
  /// Informational only — the lock never requires biometrics, the
  /// device PIN / pattern is always an accepted fallback.
  static Future<bool> get hasBiometrics async {
    try {
      return await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  /// Runs the system auth prompt (fingerprint / face, falling
  /// back to device PIN / pattern). Returns true only on a
  /// successful authentication. Never throws.
  static Future<bool> authenticate() {
    final Future<bool>? existing = _inFlight;
    if (existing != null) return existing;

    late final Future<bool> prompt;
    prompt = () async {
      try {
        return await _auth.authenticate(
          localizedReason: 'Unlock your private Mood Weather journal',
          // biometricOnly: false — no biometrics or nothing
          // enrolled falls back to the device PIN / pattern.
          biometricOnly: false,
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
