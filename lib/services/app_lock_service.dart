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
  static Future<bool> authenticate() async {
    try {
      return await _auth.authenticate(
        localizedReason:
            'Unlock Mood Weather to see your private mood journal.',
        // biometricOnly: false — no biometrics or nothing
        // enrolled falls back to the device PIN / pattern.
        biometricOnly: false,
        // Sticky auth: the prompt survives the app briefly
        // backgrounding (e.g. the device-credential activity).
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
