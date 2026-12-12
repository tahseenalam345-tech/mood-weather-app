import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../theme/app_fonts.dart';

/// Which form the auth screen shows.
enum AuthMode {
  signIn,
  signUp,
  forgotPassword,

  /// Shown when the user opens a password-reset link: a recovery
  /// session is active and they must pick a new password.
  setNewPassword,
}

/// Sign in / sign up / forgot password / set-new-password (v4.6).
///
/// v4.8 redesign: premium 3D liquid-glass + smooth metallic —
/// the same aesthetic as the main Mood Weather app. Deep midnight
/// obsidian-indigo liquid-metallic mesh background with softly
/// blurred floating orbs, the real 3D liquid orb logo with a slow
/// float + ambient glow, "Mood Weather" in bold Plus Jakarta Sans,
/// and the form in a frosted dark-metallic glass card with a
/// specular 1.5px border. No behaviour change: every mode,
/// validation, loading state and error path is exactly as before.
///
/// The screen never navigates on its own: on a successful sign-in
/// or sign-up it calls [onClose] and the shell (which listens to
/// auth state) rebuilds.
///
/// v4.7: the screen is also the launch gate — when [onGuest] is
/// provided, the X button hides and a "Continue as Guest" button
/// appears, so the user can enter the app without signing in.
/// Guest mode is untouched either way: this screen only appears at
/// launch, when the user opens it from Settings, or when a
/// password-reset link fires.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.authService,
    this.initialMode = AuthMode.signIn,
    required this.onClose,
    this.onGuest,
  });

  final AuthService authService;
  final AuthMode initialMode;

  /// Called when the screen should close (X button, or a
  /// successful sign-in / sign-up).
  final VoidCallback onClose;

  /// When provided, the screen is the launch gate (v4.7): tapping
  /// it continues into the app as a guest, with no account. Null
  /// when opened from Settings — there the X simply closes the
  /// overlay and there is no guest button, because the user is
  /// already inside the app.
  final VoidCallback? onGuest;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late AuthMode _mode;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final TextEditingController _nameController;
  late final TextEditingController _confirmController;

  bool _busy = false;

  /// True while the native Google account picker / token exchange
  /// is in flight (v1.8.0) — spinner on the Google button, both
  /// submit paths disabled so nothing double-fires.
  bool _googleBusy = false;
  String? _error;
  String? _info;
  bool _confirmationPending = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  /// Slow float for the logo orb (and a gentle drift on the
  /// background orbs) — one controller, reversed loop.
  late final AnimationController _floatController;
  late final Animation<double> _float;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _nameController = TextEditingController();
    _confirmController = TextEditingController();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat(reverse: true);
    _float = CurvedAnimation(parent: _floatController, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _confirmController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  String get _title {
    switch (_mode) {
      case AuthMode.signIn:
        return 'Welcome back';
      case AuthMode.signUp:
        return 'Create your account';
      case AuthMode.forgotPassword:
        return 'Reset password';
      case AuthMode.setNewPassword:
        return 'Set a new password';
    }
  }

  String get _subtitle {
    switch (_mode) {
      case AuthMode.signIn:
        return 'Sign in to save your moods in the cloud and see them on any device.';
      case AuthMode.signUp:
        return 'One account for all your moods — saved in the cloud, on any device.';
      case AuthMode.forgotPassword:
        return 'Enter your email and we will send you a reset link.';
      case AuthMode.setNewPassword:
        return 'Pick a new password for your account.';
    }
  }

  String get _primaryLabel {
    switch (_mode) {
      case AuthMode.signIn:
        return 'Sign in';
      case AuthMode.signUp:
        return 'Create account';
      case AuthMode.forgotPassword:
        return 'Send reset link';
      case AuthMode.setNewPassword:
        return 'Save new password';
    }
  }

  String? _validateEmail(String email) {
    final String trimmed = email.trim();
    if (trimmed.isEmpty) return 'Enter your email address.';
    final int at = trimmed.indexOf('@');
    if (at < 1 || !trimmed.substring(at).contains('.')) {
      return 'That email address does not look valid.';
    }
    return null;
  }

  String? _validatePassword(String password) {
    if (password.isEmpty) return 'Enter your password.';
    if (password.length < 6) {
      return 'Password must be at least 6 characters long.';
    }
    return null;
  }

  Future<void> _submit() async {
    final String email = _emailController.text.trim();
    final String password = _passwordController.text;
    final String name = _nameController.text.trim();
    final String confirm = _confirmController.text;

    String? error;
    if (_mode != AuthMode.setNewPassword) {
      error = _validateEmail(email);
    }
    // Forgot-password needs no password — the reset link is sent
    // to the email alone.
    if (error == null && _mode != AuthMode.forgotPassword) {
      error = _validatePassword(password);
    }
    if (error == null && _mode == AuthMode.signUp) {
      if (name.isEmpty) {
        error = 'Tell us your name — it is how the app greets you.';
      } else if (password != confirm) {
        error = 'The two passwords do not match.';
      }
    }
    if (error == null && _mode == AuthMode.setNewPassword) {
      if (password != confirm) {
        error = 'The two passwords do not match.';
      }
    }
    if (error != null) {
      setState(() {
        _error = error;
        _info = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });

    if (_mode == AuthMode.signIn) {
      final AuthResult result = await widget.authService.signIn(
        email: email,
        password: password,
      );
      if (!mounted) return;
      if (result.isSuccess) {
        widget.onClose();
        return;
      }
      setState(() {
        _busy = false;
        _error = result.error;
      });
      return;
    }

    if (_mode == AuthMode.signUp) {
      final AuthResult result = await widget.authService.signUp(
        email: email,
        password: password,
        displayName: name,
      );
      if (!mounted) return;
      if (result.isSuccess) {
        if (result.needsEmailConfirmation) {
          setState(() {
            _busy = false;
            _confirmationPending = true;
          });
          return;
        }
        widget.onClose();
        return;
      }
      setState(() {
        _busy = false;
        _error = result.error;
      });
      return;
    }

    if (_mode == AuthMode.forgotPassword) {
      final String? resetError = await widget.authService.resetPassword(email);
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (resetError == null) {
          _info =
              'Reset link sent to $email. Open it on this phone '
              'to set a new password.';
        } else {
          _error = resetError;
        }
      });
      return;
    }

    // setNewPassword.
    final String? updateError = await widget.authService.updatePassword(
      password,
    );
    if (!mounted) return;
    if (updateError == null) {
      widget.onClose();
      return;
    }
    setState(() {
      _busy = false;
      _error = updateError;
    });
  }

  void _switchMode(AuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _info = null;
      _confirmationPending = false;
    });
  }

  /// "Continue with Google" (v1.8.0): native account picker,
  /// then a Supabase session — creates the account on first use.
  /// Cancelling the picker is silent; missing dashboard setup
  /// shows a friendly info line; success closes like email
  /// sign-in (the shell's auth listener routes new accounts to
  /// onboarding).
  Future<void> _signInWithGoogle() async {
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _googleBusy = true;
      _error = null;
      _info = null;
    });
    final AuthResult result = await widget.authService.signInWithGoogle();
    if (!mounted) return;
    if (result.isSuccess) {
      widget.onClose();
      return;
    }
    setState(() {
      _googleBusy = false;
      // Cancelled: no message at all — the user chose to back out.
      _error = result.cancelled ? null : result.error;
      _info = result.info;
    });
  }

  /// The official multicolour Google "G" mark (v1.8.0), drawn
  /// from Google's standard 4-path logo as an inline SVG — the
  /// real brand mark, never an emoji or a lookalike icon.
  Widget _googleMark() {
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
      '<path fill="#FFC107" d="M43.611 20.083H42V20H24v8h11.303c-1.649 '
      '4.657-6.08 8-11.303 8-6.627 0-12-5.373-12-12s5.373-12 12-12c3.059 '
      '0 5.842 1.154 7.961 3.039l5.657-5.657C34.046 6.053 29.268 4 24 4 '
      '12.955 4 4 12.955 4 24s8.955 20 20 20 20-8.955 20-20c0-1.341-.138'
      '-2.65-.389-3.917z"/>'
      '<path fill="#FF3D00" d="M6.306 14.691l6.571 4.819C14.655 15.108 '
      '18.961 12 24 12c3.059 0 5.842 1.154 7.961 3.039l5.657-5.657C34.046 '
      '6.053 29.268 4 24 4 16.318 4 9.656 8.337 6.306 14.691z"/>'
      '<path fill="#4CAF50" d="M24 44c5.166 0 9.86-1.977 13.409-5.192'
      'l-6.19-5.238C29.211 35.091 26.715 36 24 36c-5.202 0-9.619-3.317'
      '-11.283-7.946l-6.522 5.025C9.505 39.556 16.227 44 24 44z"/>'
      '<path fill="#1976D2" d="M43.611 20.083H42V20H24v8h11.303c-1.324 '
      '3.735-4.245 6.591-7.83 7.931l6.19 5.238C36.971 39.205 44 34 44 '
      '24c0-1.341-.138-2.65-.389-3.917z"/>'
      '</svg>',
      width: 20,
      height: 20,
    );
  }

  /// "Continue with Google" (v1.8.0): frosted-glass outline
  /// button matching the guest button, real G mark + label,
  /// spinner while the picker / token exchange runs.
  Widget _googleButton() {
    return _TactileButton(
      height: 50,
      onPressed: (_busy || _googleBusy) ? null : _signInWithGoogle,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        color: Colors.white.withValues(alpha: 0.10),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      child: _googleBusy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _googleMark(),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'Continue with Google',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppFonts.jakarta(
                      color: const Color(0xFFFFFFFF),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// Dark-frosted glass input: translucent fill, subtle metallic
  /// inner border, glowing lavender focus border. [suffix] is the
  /// password visibility eye; [prefix] a small silver icon.
  InputDecoration _fieldDecoration(
    String hint, {
    IconData? prefix,
    Widget? suffix,
  }) {
    const Color silver = Color(0xFFD4CEE3);
    return InputDecoration(
      hintText: hint,
      hintStyle: AppFonts.jakarta(
        color: silver.withValues(alpha: 0.85),
        fontSize: 15,
      ),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.08),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      prefixIcon: prefix == null
          ? null
          : Icon(prefix, color: silver.withValues(alpha: 0.95), size: 20),
      suffixIcon: suffix,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFC8B6FF), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: const Color(0xFFFF9E9E).withValues(alpha: 0.85),
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFFF9E9E), width: 1.5),
      ),
    );
  }

  /// Password visibility eye (v4.8): soft silver, toggles the
  /// matching obscure flag.
  Widget _visibilityToggle(bool obscured, VoidCallback onToggle) {
    return IconButton(
      icon: Icon(
        obscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        color: const Color(0xFFD4CEE3),
        size: 22,
      ),
      tooltip: obscured ? 'Show password' : 'Hide password',
      onPressed: onToggle,
    );
  }

  /// The real 3D liquid orb logo (assets/images/hero_liquid_orb.webp
  /// — the same orb the home screen uses). Falls back to a pure
  /// gradient orb on a fresh pull, where the PNG is not in the
  /// repo yet. Slow float + soft ambient glow.
  Widget _logoOrb() {
    final Size screenSize = MediaQuery.sizeOf(context);
    final double size = (math.min(screenSize.width, screenSize.height) * 0.24)
        .clamp(72.0, 88.0)
        .toDouble();
    return AnimatedBuilder(
      animation: _float,
      builder: (BuildContext context, Widget? child) {
        return Transform.translate(
          offset: Offset(0, -8 * _float.value),
          child: child,
        );
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF7B61FF).withValues(alpha: 0.45),
              blurRadius: 36,
              spreadRadius: 6,
            ),
          ],
        ),
        child: ClipOval(
          child: Image.asset(
            'assets/images/hero_liquid_orb.webp',
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
            cacheHeight: (size * MediaQuery.devicePixelRatioOf(context))
                .round(),
            filterQuality: FilterQuality.medium,
            errorBuilder:
                (BuildContext context, Object error, StackTrace? stack) {
                  return Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        center: Alignment(-0.3, -0.35),
                        colors: <Color>[
                          Color(0xFFFFFFFF),
                          Color(0xFFFFD9EC),
                          Color(0xFFB79CFF),
                        ],
                      ),
                    ),
                  );
                },
          ),
        ),
      ),
    );
  }

  /// One softly blurred floating metallic sphere in a background
  /// corner — gives the glass card real depth behind it.
  Widget _backgroundOrb({
    required double top,
    required double left,
    required double size,
    required List<Color> colors,
    required double drift,
  }) {
    return Positioned(
      top: top,
      left: left,
      child: AnimatedBuilder(
        animation: _float,
        builder: (BuildContext context, Widget? child) {
          return Transform.translate(
            offset: Offset(0, drift * _float.value),
            child: child,
          );
        },
        // v1.9.1 perf: boundary so the sigma-42 blur
        // rasterizes once; the float transform composites it.
        child: RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 42, sigmaY: 42),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: colors),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Frosted 3D liquid-glass card (v4.8): 28px radius, backdrop
  /// blur 10 (v1.9.1, was 25), translucent dark-metallic fill,
  /// crisp 1.5px specular
  /// metallic border (bright top-left → faint bottom-right).
  Widget _glassCard({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Colors.white.withValues(alpha: 0.45),
            Colors.white.withValues(alpha: 0.08),
          ],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      padding: const EdgeInsets.all(1.5),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26.5),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            color: Colors.white.withValues(alpha: 0.10),
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color white = Color(0xFFFFFFFF);
    const Color silver = Color(0xFFD4CEE3);
    const Color lavenderLink = Color(0xFFC8B6FF);

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // Deep, smooth liquid-metallic 3D background (v4.8):
          // midnight obsidian-indigo → liquid slate-violet →
          // brushed metallic lavender-plum → warm pearlescent
          // highlights, with a soft specular sheen from the top.
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color(0xFF0E0C1D),
                  Color(0xFF1E193B),
                  Color(0xFF362B5C),
                  Color(0xFF6E4E7E),
                ],
                stops: <double>[0.0, 0.38, 0.72, 1.0],
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.0, -0.75),
                radius: 1.1,
                colors: <Color>[
                  Colors.white.withValues(alpha: 0.10),
                  Colors.white.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          _backgroundOrb(
            top: -70,
            left: -70,
            size: 240,
            colors: <Color>[
              const Color(0xFF6C5CE7).withValues(alpha: 0.55),
              const Color(0xFF6C5CE7).withValues(alpha: 0.0),
            ],
            drift: 10,
          ),
          _backgroundOrb(
            top: 320,
            left: 260,
            size: 260,
            colors: <Color>[
              const Color(0xFF6E4E7E).withValues(alpha: 0.5),
              const Color(0xFF6E4E7E).withValues(alpha: 0.0),
            ],
            drift: -12,
          ),
          _backgroundOrb(
            top: 620,
            left: -90,
            size: 220,
            colors: <Color>[
              const Color(0xFFA29BFE).withValues(alpha: 0.35),
              const Color(0xFFA29BFE).withValues(alpha: 0.0),
            ],
            drift: 8,
          ),
          SafeArea(
            child: Stack(
              children: [
                Center(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      24,
                      32,
                      24,
                      32 + MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Real app logo + name above the card.
                        _logoOrb(),
                        const SizedBox(height: 16),
                        Text(
                          'Mood Weather',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppFonts.jakarta(
                            color: white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 22),
                        _glassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                _confirmationPending
                                    ? 'Check your email'
                                    : _title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: AppFonts.jakarta(
                                  color: white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _confirmationPending
                                    ? 'We sent a confirmation link to ${_emailController.text.trim()}. Open it, then sign in here.'
                                    : _subtitle,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: AppFonts.jakarta(
                                  color: silver,
                                  fontSize: 14,
                                  height: 1.45,
                                ),
                              ),
                              const SizedBox(height: 20),
                              if (_confirmationPending) ...[
                                _TactileButton(
                                  height: 52,
                                  onPressed: () => _switchMode(AuthMode.signIn),
                                  decoration: const BoxDecoration(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(16),
                                    ),
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: <Color>[
                                        Color(0xFF6C5CE7),
                                        // v1.12.1 — deepened light
                                        // end under the white label.
                                        Color(0xFF7C6CF0),
                                      ],
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x736C5CE7),
                                        blurRadius: 18,
                                        offset: Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    'Back to sign in',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: AppFonts.jakarta(
                                      color: white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ] else ...[
                                if (_mode == AuthMode.signUp) ...[
                                  TextField(
                                    controller: _nameController,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    style: AppFonts.jakarta(
                                      color: white,
                                      fontSize: 15,
                                    ),
                                    cursorColor: lavenderLink,
                                    decoration: _fieldDecoration(
                                      'Your name',
                                      prefix: Icons.person_outlined,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (_mode != AuthMode.setNewPassword) ...[
                                  TextField(
                                    controller: _emailController,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    style: AppFonts.jakarta(
                                      color: white,
                                      fontSize: 15,
                                    ),
                                    cursorColor: lavenderLink,
                                    decoration: _fieldDecoration(
                                      'Email address',
                                      prefix: Icons.email_outlined,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (_mode != AuthMode.forgotPassword) ...[
                                  TextField(
                                    controller: _passwordController,
                                    obscureText: _obscurePassword,
                                    textInputAction: _mode == AuthMode.signIn
                                        ? TextInputAction.done
                                        : TextInputAction.next,
                                    onSubmitted: (_) =>
                                        _busy ? null : _submit(),
                                    style: AppFonts.jakarta(
                                      color: white,
                                      fontSize: 15,
                                    ),
                                    cursorColor: lavenderLink,
                                    decoration: _fieldDecoration(
                                      _mode == AuthMode.setNewPassword
                                          ? 'New password (min 6 characters)'
                                          : 'Password',
                                      prefix: Icons.lock_outlined,
                                      suffix: _visibilityToggle(
                                        _obscurePassword,
                                        () => setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        }),
                                      ),
                                    ),
                                  ),
                                ],
                                if (_mode == AuthMode.signUp ||
                                    _mode == AuthMode.setNewPassword) ...[
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _confirmController,
                                    obscureText: _obscureConfirm,
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) =>
                                        _busy ? null : _submit(),
                                    style: AppFonts.jakarta(
                                      color: white,
                                      fontSize: 15,
                                    ),
                                    cursorColor: lavenderLink,
                                    decoration: _fieldDecoration(
                                      'Confirm password',
                                      prefix: Icons.lock_outlined,
                                      suffix: _visibilityToggle(
                                        _obscureConfirm,
                                        () => setState(() {
                                          _obscureConfirm = !_obscureConfirm;
                                        }),
                                      ),
                                    ),
                                  ),
                                ],
                                if (_error != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    _error!,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: AppFonts.jakarta(
                                      color: const Color(0xFFFF9E9E),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                                if (_info != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    _info!,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: AppFonts.jakarta(
                                      color: const Color(0xFFA5D6A7),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                _TactileButton(
                                  height: 52,
                                  onPressed: (_busy || _googleBusy)
                                      ? null
                                      : _submit,
                                  decoration: const BoxDecoration(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(16),
                                    ),
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: <Color>[
                                        Color(0xFF6C5CE7),
                                        // v1.12.1 — deepened light
                                        // end under the white label.
                                        Color(0xFF7C6CF0),
                                      ],
                                    ),
                                    boxShadow: <BoxShadow>[
                                      BoxShadow(
                                        color: Color(0x736C5CE7),
                                        blurRadius: 18,
                                        offset: Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: _busy
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: Colors.white,
                                          ),
                                        )
                                      : Text(
                                          _primaryLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: AppFonts.jakarta(
                                            color: white,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                                // "Continue with Google" (v1.8.0):
                                // one tap creates the account or
                                // signs in, on both the sign-in and
                                // sign-up forms. Hidden on the
                                // password-reset forms, where it
                                // makes no sense.
                                if (_mode == AuthMode.signIn ||
                                    _mode == AuthMode.signUp) ...[
                                  const SizedBox(height: 10),
                                  _googleButton(),
                                ],
                                // Launch gate (v4.7): enter without an
                                // account. Shown in every mode, so
                                // there is always a way forward — even
                                // when sign-in itself is unavailable.
                                if (widget.onGuest != null) ...[
                                  const SizedBox(height: 10),
                                  _TactileButton(
                                    height: 50,
                                    onPressed: widget.onGuest,
                                    decoration: BoxDecoration(
                                      borderRadius: const BorderRadius.all(
                                        Radius.circular(16),
                                      ),
                                      color: Colors.white.withValues(
                                        alpha: 0.06,
                                      ),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.55,
                                        ),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Text(
                                      'Continue as Guest',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: AppFonts.jakarta(
                                        color: white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                if (_mode == AuthMode.signIn) ...[
                                  TextButton(
                                    onPressed: () =>
                                        _switchMode(AuthMode.forgotPassword),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                    ),
                                    child: Text(
                                      'Forgot password?',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: AppFonts.jakarta(
                                        color: lavenderLink,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        _switchMode(AuthMode.signUp),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                    ),
                                    child: Text(
                                      'No account yet? Create one',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: AppFonts.jakarta(
                                        color: lavenderLink,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                                if (_mode == AuthMode.signUp) ...[
                                  TextButton(
                                    onPressed: () =>
                                        _switchMode(AuthMode.signIn),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                    ),
                                    child: Text(
                                      'Already have an account? Sign in',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: AppFonts.jakarta(
                                        color: lavenderLink,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                                if (_mode == AuthMode.forgotPassword) ...[
                                  TextButton(
                                    onPressed: () =>
                                        _switchMode(AuthMode.signIn),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                    ),
                                    child: Text(
                                      'Back to sign in',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: AppFonts.jakarta(
                                        color: lavenderLink,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Your moods stay private — only you can see them.',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppFonts.jakarta(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // No X at the launch gate (v4.7): "Continue as Guest"
                // is the way out there. From Settings the X closes the
                // overlay as before.
                if (widget.onGuest == null)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      tooltip: 'Close',
                      onPressed: widget.onClose,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tactile button (v4.8): press-scale feedback (0.97 while held)
/// plus a visible InkWell ripple, so the button reads as clearly
/// clickable. The caller supplies the decoration (metallic
/// gradient primary, or frosted-glass outline secondary).
class _TactileButton extends StatefulWidget {
  const _TactileButton({
    required this.height,
    required this.decoration,
    required this.child,
    required this.onPressed,
  });

  final double height;
  final BoxDecoration decoration;
  final Widget child;
  final VoidCallback? onPressed;

  @override
  State<_TactileButton> createState() => _TactileButtonState();
}

class _TactileButtonState extends State<_TactileButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onPressed != null;
    return AnimatedScale(
      scale: _pressed && enabled ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: widget.decoration,
          child: InkWell(
            borderRadius: const BorderRadius.all(Radius.circular(16)),
            onHighlightChanged: (bool value) =>
                setState(() => _pressed = value),
            onTap: widget.onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.height),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Center(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
