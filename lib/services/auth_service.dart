import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';

/// A signed-in user, as the app sees them. Deliberately small and
/// UI-friendly — the Supabase `User` type stays inside the backend.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    this.displayName,
  });

  factory AppUser.fromSupabase(User user) {
    final String? name = user.userMetadata?['display_name'] as String?;
    return AppUser(
      id: user.id,
      email: user.email ?? '',
      displayName: name?.trim().isEmpty == true ? null : name?.trim(),
    );
  }

  /// Supabase auth user id (uuid). Matches `profiles.id` and
  /// `mood_logs.user_id` in the database.
  final String id;

  final String email;

  /// From the `display_name` stored in user metadata at sign-up.
  final String? displayName;

  /// Display name, falling back to the email prefix when none was
  /// set. Never empty when the email is non-empty.
  String get displayLabel {
    if (displayName != null && displayName!.isNotEmpty) {
      return displayName!;
    }
    final String at = email.split('@').first;
    return at.isEmpty ? 'Mood Weather user' : at;
  }
}

/// The auth events the app reacts to. Mapped from Supabase's
/// `AuthChangeEvent` inside the backend, so the rest of the app
/// never imports gotrue directly.
enum AuthStateEvent {
  signedIn,
  signedOut,

  /// Fired when the user opens a password-reset link: a recovery
  /// session is active and the app must show the "set a new
  /// password" screen.
  passwordRecovery,
}

/// Result of a sign-up / sign-in attempt. Never throws — failures
/// come back as [error] with a human-readable message, so the UI
/// can show it directly.
class AuthResult {
  const AuthResult({
    this.user,
    this.needsEmailConfirmation = false,
    this.error,
    this.info,
    this.cancelled = false,
  });

  factory AuthResult.failure(String error) => AuthResult(error: error);

  final AppUser? user;

  /// True when sign-up succeeded but Supabase requires email
  /// confirmation before the first sign-in (the project default).
  /// The UI shows a "check your email" state instead of an error.
  final bool needsEmailConfirmation;

  /// Human-readable failure, or null on success.
  final String? error;

  /// Human-readable notice that is not a failure (v1.8.0 — e.g.
  /// "Google sign-in is being set up"). The UI shows it as info,
  /// not as an error, and stays on the auth screen.
  final String? info;

  /// True when the user backed out of the Google account picker
  /// (v1.8.0). The UI stays silent — cancelling is not an error.
  final bool cancelled;

  bool get isSuccess => error == null && info == null && !cancelled;
}

/// Thrown by the backend when the user cancels the native Google
/// account picker (v1.8.0). Mapped to [AuthResult.cancelled].
class GoogleSignInCancelled implements Exception {
  const GoogleSignInCancelled();
}

/// Thrown by the backend when Google sign-in has not been
/// configured yet — no Web Client ID in
/// [SupabaseConfig.googleWebClientId] (v1.8.0). Mapped to a
/// friendly "being set up" info message, never a crash.
class GoogleSignInNotConfigured implements Exception {
  const GoogleSignInNotConfigured();
}

/// The auth backend contract. [SupabaseAuthBackend] is the real one;
/// tests use a fake. [AuthService] only ever talks to this
/// interface, so no test touches the live Supabase project.
abstract class AuthBackend {
  Future<({AppUser? user, bool needsEmailConfirmation})> signUp({
    required String email,
    required String password,
    String? displayName,
  });

  Future<AppUser?> signIn({
    required String email,
    required String password,
  });

  /// Native Google sign-in / sign-up (v1.8.0): the Google account
  /// picker runs in-app, then the ID token is exchanged for a
  /// Supabase session. Throws [GoogleSignInCancelled] when the
  /// user backs out of the picker and
  /// [GoogleSignInNotConfigured] when no Web Client ID has been
  /// pasted into the config yet.
  Future<AppUser?> signInWithGoogle();

  Future<void> resetPassword(String email);

  Future<void> updatePassword(String newPassword);

  Future<void> signOut();

  AppUser? get currentUser;

  Stream<AuthStateEvent> get authStateChanges;
}

/// Real backend over the Supabase client.
class SupabaseAuthBackend implements AuthBackend {
  SupabaseAuthBackend(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  @override
  Future<({AppUser? user, bool needsEmailConfirmation})> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final AuthResponse res = await _auth.signUp(
      email: email,
      password: password,
      data: displayName == null || displayName.trim().isEmpty
          ? null
          : <String, dynamic>{'display_name': displayName.trim()},
    );
    final AppUser? user =
        res.user == null ? null : AppUser.fromSupabase(res.user!);
    // Email confirmation is on by default: Supabase returns a user
    // but no session until the confirmation link is clicked.
    final bool needsConfirmation = res.session == null && user != null;
    return (user: user, needsEmailConfirmation: needsConfirmation);
  }

  @override
  Future<AppUser?> signIn({
    required String email,
    required String password,
  }) async {
    final AuthResponse res = await _auth.signInWithPassword(
      email: email,
      password: password,
    );
    return res.user == null ? null : AppUser.fromSupabase(res.user!);
  }

  /// True once the GoogleSignIn plugin has been initialised with
  /// the Web Client ID. Initialised lazily on the first Google
  /// tap, so app startup never depends on Google configuration.
  bool _googleInitialized = false;

  @override
  Future<AppUser?> signInWithGoogle() async {
    final String webClientId = SupabaseConfig.googleWebClientId.trim();
    if (webClientId.isEmpty) {
      // Dashboard setup not done yet — the UI shows a friendly
      // "being set up" message instead of crashing.
      throw const GoogleSignInNotConfigured();
    }
    final GoogleSignIn googleSignIn = GoogleSignIn.instance;
    if (!_googleInitialized) {
      // serverClientId is the OAuth *Web* Client ID: it makes the
      // ID token's audience the Web client, which is what
      // Supabase verifies. The Android OAuth client (package
      // name + signing SHA-1) must exist in the same Google
      // Cloud project or the picker fails with a configuration
      // error.
      await googleSignIn.initialize(serverClientId: webClientId);
      _googleInitialized = true;
    }
    final GoogleSignInAccount account;
    try {
      account = await googleSignIn.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const GoogleSignInCancelled();
      }
      rethrow;
    }
    final String? idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const AuthException(
        'Google did not return an ID token. Try again.',
      );
    }
    // Best-effort access token, silently (no second prompt): only
    // needed if the ID token carries an at_hash claim. When no
    // authorization exists yet, the ID token alone signs in.
    String? accessToken;
    try {
      final GoogleSignInClientAuthorization? authorization = await account
          .authorizationClient
          .authorizationForScopes(const <String>['email', 'profile']);
      accessToken = authorization?.accessToken;
    } catch (_) {
      accessToken = null;
    }
    final AuthResponse res = await _auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: accessToken,
    );
    return res.user == null ? null : AppUser.fromSupabase(res.user!);
  }

  @override
  Future<void> resetPassword(String email) async {
    await _auth.resetPasswordForEmail(
      email,
      redirectTo: SupabaseConfig.passwordResetRedirect,
    );
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _auth.updateUser(UserAttributes(password: newPassword));
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
  }

  @override
  AppUser? get currentUser {
    final User? user = _auth.currentUser;
    return user == null ? null : AppUser.fromSupabase(user);
  }

  @override
  Stream<AuthStateEvent> get authStateChanges =>
      _auth.onAuthStateChange.where((AuthState data) {
        return data.event == AuthChangeEvent.signedIn ||
            data.event == AuthChangeEvent.signedOut ||
            data.event == AuthChangeEvent.passwordRecovery;
      }).map((AuthState data) {
        switch (data.event) {
          case AuthChangeEvent.signedIn:
            return AuthStateEvent.signedIn;
          case AuthChangeEvent.signedOut:
            return AuthStateEvent.signedOut;
          case AuthChangeEvent.passwordRecovery:
            return AuthStateEvent.passwordRecovery;
          default:
            // Filtered out above; unreachable.
            return AuthStateEvent.signedOut;
        }
      });
}

/// Email + password auth for the app (v4.6).
///
/// Wraps an [AuthBackend]. Constructed with `backend: null` when
/// Supabase init failed — then [isAvailable] is false and every
/// auth call returns a friendly "unavailable" result instead of
/// crashing, so the app works in guest mode.
///
/// Session persistence is handled by supabase_flutter itself (the
/// session is stored on-device and restored at startup), so a
/// signed-in user stays signed in across restarts.
class AuthService {
  // The field is private and the named parameter must stay public
  // (`backend:`) for call sites in main.dart, so the assignment
  // cannot be an initializing formal.
  // ignore: prefer_initializing_formals
  AuthService({AuthBackend? backend}) : _backend = backend;

  final AuthBackend? _backend;

  /// False when Supabase could not be initialised (no network at
  /// startup, bad config). The UI shows sign-in as unavailable.
  bool get isAvailable => _backend != null;

  AppUser? get currentUser => _backend?.currentUser;

  bool get isSignedIn => currentUser != null;

  Stream<AuthStateEvent> get authStateChanges =>
      _backend?.authStateChanges ?? const Stream<AuthStateEvent>.empty();

  static const String _unavailableMessage =
      'Sign-in is unavailable right now. Check your connection and '
      'restart the app.';

  Future<AuthResult> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final AuthBackend? backend = _backend;
    if (backend == null) return AuthResult.failure(_unavailableMessage);
    try {
      final result = await backend.signUp(
        email: email,
        password: password,
        displayName: displayName,
      );
      return AuthResult(
        user: result.user,
        needsEmailConfirmation: result.needsEmailConfirmation,
      );
    } on AuthException catch (e) {
      return AuthResult.failure(_friendlyMessage(e.message));
    } catch (_) {
      return AuthResult.failure(
        'Something went wrong. Check your connection and try again.',
      );
    }
  }

  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    final AuthBackend? backend = _backend;
    if (backend == null) return AuthResult.failure(_unavailableMessage);
    try {
      final AppUser? user = await backend.signIn(
        email: email,
        password: password,
      );
      return AuthResult(user: user);
    } on AuthException catch (e) {
      return AuthResult.failure(_friendlyMessage(e.message));
    } catch (_) {
      return AuthResult.failure(
        'Something went wrong. Check your connection and try again.',
      );
    }
  }

  /// "Continue with Google" (v1.8.0): native Google account
  /// picker, then a Supabase session — creates the account on
  /// first use, signs in on later uses. Never throws: cancelling
  /// the picker is silent, missing dashboard setup is a friendly
  /// info message, everything else is a plain-language error.
  Future<AuthResult> signInWithGoogle() async {
    final AuthBackend? backend = _backend;
    if (backend == null) return AuthResult.failure(_unavailableMessage);
    try {
      final AppUser? user = await backend.signInWithGoogle();
      return AuthResult(user: user);
    } on GoogleSignInCancelled {
      return const AuthResult(cancelled: true);
    } on GoogleSignInNotConfigured {
      return const AuthResult(
        info: 'Google sign-in is being set up. '
            'Please use email sign-in for now.',
      );
    } on GoogleSignInException catch (e) {
      return AuthResult.failure(_friendlyGoogleMessage(e));
    } on AuthException catch (e) {
      return AuthResult.failure(_friendlyMessage(e.message));
    } catch (_) {
      return AuthResult.failure(
        'Something went wrong. Check your connection and try again.',
      );
    }
  }

  /// Sends the password-reset email. Returns null on success, or a
  /// human-readable error.
  Future<String?> resetPassword(String email) async {
    final AuthBackend? backend = _backend;
    if (backend == null) return _unavailableMessage;
    try {
      await backend.resetPassword(email);
      return null;
    } on AuthException catch (e) {
      return _friendlyMessage(e.message);
    } catch (_) {
      return 'Something went wrong. Check your connection and try again.';
    }
  }

  /// Sets the new password during a password-recovery session.
  /// Returns null on success, or a human-readable error.
  Future<String?> updatePassword(String newPassword) async {
    final AuthBackend? backend = _backend;
    if (backend == null) return _unavailableMessage;
    try {
      await backend.updatePassword(newPassword);
      return null;
    } on AuthException catch (e) {
      return _friendlyMessage(e.message);
    } catch (_) {
      return 'Something went wrong. Check your connection and try again.';
    }
  }

  Future<void> signOut() async {
    try {
      await _backend?.signOut();
    } catch (_) {
      // Signing out is best-effort: the local session is cleared by
      // the backend even when the network call fails, and the UI
      // treats the user as signed out either way.
    }
  }

  /// Google picker failures (v1.8.0) in plain language. A
  /// configuration error almost always means the dashboard setup
  /// is incomplete (missing Android OAuth client / SHA-1, or the
  /// Google provider not enabled in Supabase) — the user just
  /// needs to know email sign-in still works.
  static String _friendlyGoogleMessage(GoogleSignInException e) {
    switch (e.code) {
      case GoogleSignInExceptionCode.clientConfigurationError:
      case GoogleSignInExceptionCode.providerConfigurationError:
        return 'Google sign-in is not set up correctly yet. '
            'Please use email sign-in for now.';
      case GoogleSignInExceptionCode.interrupted:
      case GoogleSignInExceptionCode.uiUnavailable:
        return 'Google sign-in was interrupted. Try again.';
      default:
        return 'Google sign-in failed. Check your connection and try again.';
    }
  }

  /// Supabase's raw messages are technical ("Invalid login
  /// credentials", "User already registered"). Translate the common
  /// ones into plain language the user can act on.
  static String _friendlyMessage(String message) {
    final String lower = message.toLowerCase();
    if (lower.contains('provider is not enabled') ||
        lower.contains('unsupported provider')) {
      // Google provider not switched on in the Supabase dashboard
      // yet (v1.8.0) — same friendly line as the unconfigured
      // client-ID path.
      return 'Google sign-in is being set up. '
          'Please use email sign-in for now.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Wrong email or password. Check both and try again.';
    }
    if (lower.contains('user already registered') ||
        lower.contains('already registered')) {
      return 'An account with this email already exists. Try signing in instead.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Please confirm your email first — check your inbox for the confirmation link.';
    }
    if (lower.contains('password should be at least')) {
      return 'Password must be at least 6 characters long.';
    }
    if (lower.contains('unable to validate email address') ||
        lower.contains('invalid email')) {
      return 'That email address does not look valid.';
    }
    if (lower.contains('email rate limit') ||
        lower.contains('too many requests')) {
      return 'Too many attempts. Wait a few minutes and try again.';
    }
    // Network failures arrive wrapped in an AuthException whose
    // message is the raw ClientException/SocketException dump
    // ("Failed host lookup: ...supabase.co (errno = 7)") — never
    // show that to the user.
    if (lower.contains('failed host lookup') ||
        lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('connection') ||
        lower.contains('network') ||
        lower.contains('timed out') ||
        lower.contains('timeout')) {
      return 'No internet connection. Check your connection and try again.';
    }
    // Any other technical-looking dump gets a plain message too;
    // short plain-language Supabase messages pass through as-is.
    if (lower.contains('exception') || message.length > 120) {
      return 'Something went wrong. Check your connection and try again.';
    }
    return message;
  }
}
