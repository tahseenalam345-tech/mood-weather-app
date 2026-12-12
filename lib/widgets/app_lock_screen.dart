import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../services/app_lock_service.dart';
import '../theme/app_fonts.dart';

/// Frosted-glass App Lock screen (v1.6.0).
///
/// Shown instead of the whole app while the lock is engaged: the
/// user authenticates with fingerprint / face / device PIN and
/// only then does [onUnlocked] fire. A failed or cancelled auth
/// leaves the screen exactly where it is — there is no way past
/// it without authenticating.
///
/// The prompt opens once, automatically, when the screen first
/// appears; the Unlock button re-opens it after a failure or a
/// cancel. [onAuthStarted] / [onAuthEnded] bracket the system
/// prompt so the launch gate knows an auth is in flight (the
/// device-credential fallback briefly backgrounds the app, and
/// the gate must not re-lock underneath it).
class AppLockScreen extends StatefulWidget {
  const AppLockScreen({
    super.key,
    required this.onUnlocked,
    this.onAuthStarted,
    this.onAuthEnded,
  });

  final VoidCallback onUnlocked;
  final VoidCallback? onAuthStarted;
  final VoidCallback? onAuthEnded;

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  bool _authenticating = false;
  bool _autoPrompted = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_autoPrompted) {
        _autoPrompted = true;
        _authenticate();
      }
    });
  }

  Future<void> _authenticate() async {
    if (_authenticating) return;
    setState(() {
      _authenticating = true;
      _failed = false;
    });
    widget.onAuthStarted?.call();
    final bool ok = await AppLockService.authenticate();
    widget.onAuthEnded?.call();
    if (!mounted) return;
    setState(() => _authenticating = false);
    if (ok) {
      widget.onUnlocked();
    } else {
      // Failed / cancelled: stay locked, say so plainly, and let
      // the user try again. Never let anyone in without auth.
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    // v1.11.1 — transparent Material: the lock screen replaces
    // the whole app (no Scaffold above it), so its Text needs a
    // Material ancestor or debug builds underline it yellow.
    return Material(
      type: MaterialType.transparency,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF11131F), Color(0xFF1B1F32), Color(0xFF151828)],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // v1.11.0 — the real 3D liquid-orb logo on the
                  // frosted tile (decoded at display size, per the
                  // v1.9.1 perf rules); the lock glyph remains as
                  // the fallback if the asset is ever missing.
                  ClipRRect(
                    borderRadius: BorderRadius.circular(32),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(32),
                        ),
                        alignment: Alignment.center,
                        child: Image.asset(
                          'assets/icon/app_icon.png',
                          width: 72,
                          height: 72,
                          cacheWidth: 216,
                          cacheHeight: 216,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.lock_outline,
                                color: Color(0xFFB7C3F5),
                                size: 40,
                              ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Mood Weather is Locked',
                    textAlign: TextAlign.center,
                    style: AppFonts.jakarta(
                      color: const Color(0xFFF5F7FA),
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Your mood journal and voice notes are private. '
                    'Unlock with your fingerprint, face or device PIN.',
                    textAlign: TextAlign.center,
                    style: AppFonts.jakarta(
                      color: const Color(0xFF9AA3B8),
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  if (_failed) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Couldn’t unlock — try again.',
                      textAlign: TextAlign.center,
                      style: AppFonts.jakarta(
                        color: const Color(0xFFFF9AA2),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _authenticating ? null : _authenticate,
                      icon: _authenticating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                // v1.12.1 — spinner sits on the
                                // disabled fill, not the white one.
                                color: Colors.white70,
                              ),
                            )
                          : const Icon(
                              Icons.fingerprint,
                              color: Color(0xFF11131F),
                            ),
                      label: Text(
                        _authenticating
                            ? 'Waiting for unlock…'
                            : 'Unlock with Biometrics',
                        style: AppFonts.jakarta(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.92),
                        foregroundColor: const Color(0xFF11131F),
                        disabledBackgroundColor: const Color(0xFF3A3F5C),
                        disabledForegroundColor: Colors.white70,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
