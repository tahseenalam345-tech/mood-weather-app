import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';
import '../theme/app_fonts.dart';
import '../widgets/glass_card.dart';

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
/// Full-screen LIQUID design: the orange → pink → violet gradient
/// the app is known for, with the form in a frosted glass card —
/// the same glass as the rest of the app, so the screen feels like
/// it belongs here. No asset images, so it renders identically on
/// a fresh pull.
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

class _AuthScreenState extends State<AuthScreen> {
  late AuthMode _mode;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final TextEditingController _nameController;
  late final TextEditingController _confirmController;

  bool _busy = false;
  String? _error;
  String? _info;
  bool _confirmationPending = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _nameController = TextEditingController();
    _confirmController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _confirmController.dispose();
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
      final String? resetError =
          await widget.authService.resetPassword(email);
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (resetError == null) {
          _info = 'Reset link sent to $email. Open it on this phone '
              'to set a new password.';
        } else {
          _error = resetError;
        }
      });
      return;
    }

    // setNewPassword.
    final String? updateError =
        await widget.authService.updatePassword(password);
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

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: AppFonts.jakarta(color: const Color(0x8C2D2638)),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.45),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0x402D2638)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0x402D2638)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF7B61FF), width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color ink = Color(0xFF2D2638);
    const Color inkSoft = Color(0xB32D2638);
    const Color accent = Color(0xFF7B61FF);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Color(0xFFFF9A5A),
              Color(0xFFFF6B9D),
              Color(0xFF7B61FF),
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Decorative liquid orb — pure gradient, no
                      // asset, so it renders on a fresh pull too.
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const RadialGradient(
                            center: Alignment(-0.3, -0.35),
                            colors: <Color>[
                              Color(0xFFFFFFFF),
                              Color(0xFFFFD9EC),
                              Color(0xFFB79CFF),
                            ],
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.wb_sunny,
                          color: Color(0xFF7B61FF),
                          size: 36,
                        ),
                      ),
                      const SizedBox(height: 20),
                      GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _confirmationPending
                                  ? 'Check your email'
                                  : _title,
                              textAlign: TextAlign.center,
                              style: AppFonts.jakarta(
                                color: ink,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _confirmationPending
                                  ? 'We sent a confirmation link to ${_emailController.text.trim()}. Open it, then sign in here.'
                                  : _subtitle,
                              textAlign: TextAlign.center,
                              style: AppFonts.jakarta(
                                color: inkSoft,
                                fontSize: 14,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (_confirmationPending) ...[
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  onPressed: () =>
                                      _switchMode(AuthMode.signIn),
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.9),
                                    foregroundColor: accent,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  child: Text(
                                    'Back to sign in',
                                    style: AppFonts.jakarta(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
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
                                  style:
                                      AppFonts.jakarta(color: ink, fontSize: 15),
                                  decoration:
                                      _fieldDecoration('Your name'),
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (_mode != AuthMode.setNewPassword) ...[
                                TextField(
                                  controller: _emailController,
                                  keyboardType:
                                      TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  style:
                                      AppFonts.jakarta(color: ink, fontSize: 15),
                                  decoration:
                                      _fieldDecoration('Email address'),
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (_mode != AuthMode.forgotPassword) ...[
                                TextField(
                                  controller: _passwordController,
                                  obscureText: true,
                                  textInputAction: _mode == AuthMode.signIn
                                      ? TextInputAction.done
                                      : TextInputAction.next,
                                  onSubmitted: (_) =>
                                      _busy ? null : _submit(),
                                  style: AppFonts.jakarta(
                                      color: ink, fontSize: 15),
                                  decoration: _fieldDecoration(
                                    _mode == AuthMode.setNewPassword
                                        ? 'New password (min 6 characters)'
                                        : 'Password',
                                  ),
                                ),
                              ],
                              if (_mode == AuthMode.signUp ||
                                  _mode == AuthMode.setNewPassword) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _confirmController,
                                  obscureText: true,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) =>
                                      _busy ? null : _submit(),
                                  style: AppFonts.jakarta(
                                      color: ink, fontSize: 15),
                                  decoration: _fieldDecoration(
                                      'Confirm password'),
                                ),
                              ],
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: AppFonts.jakarta(
                                    color: const Color(0xFFC62828),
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
                                  textAlign: TextAlign.center,
                                  style: AppFonts.jakarta(
                                    color: const Color(0xFF2E7D32),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  onPressed: _busy ? null : _submit,
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.9),
                                    foregroundColor: accent,
                                    disabledBackgroundColor: Colors.white
                                        .withValues(alpha: 0.5),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  child: _busy
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: Color(0xFF7B61FF),
                                          ),
                                        )
                                      : Text(
                                          _primaryLabel,
                                          style: AppFonts.jakarta(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                              ),
                              // Launch gate (v4.7): enter without an
                              // account. Shown in every mode, so
                              // there is always a way forward — even
                              // when sign-in itself is unavailable.
                              if (widget.onGuest != null) ...[
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton(
                                    onPressed: widget.onGuest,
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                        color: ink.withValues(alpha: 0.35),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(16),
                                      ),
                                    ),
                                    child: Text(
                                      'Continue as Guest',
                                      style: AppFonts.jakarta(
                                        color: ink,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              if (_mode == AuthMode.signIn) ...[
                                TextButton(
                                  onPressed: () =>
                                      _switchMode(AuthMode.forgotPassword),
                                  child: Text(
                                    'Forgot password?',
                                    style: AppFonts.jakarta(
                                      color: accent,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      _switchMode(AuthMode.signUp),
                                  child: Text(
                                    'No account yet? Create one',
                                    style: AppFonts.jakarta(
                                      color: ink,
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
                                  child: Text(
                                    'Already have an account? Sign in',
                                    style: AppFonts.jakarta(
                                      color: ink,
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
                                  child: Text(
                                    'Back to sign in',
                                    style: AppFonts.jakarta(
                                      color: ink,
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
                        textAlign: TextAlign.center,
                        style: AppFonts.jakarta(
                          color: Colors.white.withValues(alpha: 0.85),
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
      ),
    );
  }
}
