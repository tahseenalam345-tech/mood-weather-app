import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mood_weather_app/config/supabase_config.dart';
import 'package:mood_weather_app/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// In-memory fake backend: behaves like Supabase Auth but never
/// touches the network, so no test creates a real user in the
/// project.
class FakeAuthBackend implements AuthBackend {
  FakeAuthBackend({
    this.requireConfirmation = false,
    this.failSignInWith,
  });

  final bool requireConfirmation;
  final String? failSignInWith;

  final Map<String, _FakeAccount> _accounts = <String, _FakeAccount>{};
  AppUser? _currentUser;
  final StreamController<AuthStateEvent> _events =
      StreamController<AuthStateEvent>.broadcast();

  int resetPasswordCalls = 0;
  int updatePasswordCalls = 0;
  int signOutCalls = 0;

  @override
  Future<({AppUser? user, bool needsEmailConfirmation})> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (_accounts.containsKey(email)) {
      throw const AuthException('User already registered');
    }
    final AppUser user = AppUser(
      id: 'user-${_accounts.length + 1}',
      email: email,
      displayName: displayName,
    );
    _accounts[email] = _FakeAccount(user: user, password: password);
    if (requireConfirmation) {
      // Confirmation on: account exists, but no session yet.
      return (user: user, needsEmailConfirmation: true);
    }
    _currentUser = user;
    _events.add(AuthStateEvent.signedIn);
    return (user: user, needsEmailConfirmation: false);
  }

  @override
  Future<AppUser?> signIn({
    required String email,
    required String password,
  }) async {
    if (failSignInWith != null) {
      throw AuthException(failSignInWith!);
    }
    final _FakeAccount? account = _accounts[email];
    if (account == null || account.password != password) {
      throw const AuthException('Invalid login credentials');
    }
    _currentUser = account.user;
    _events.add(AuthStateEvent.signedIn);
    return account.user;
  }

  @override
  Future<void> resetPassword(String email) async {
    resetPasswordCalls++;
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    updatePasswordCalls++;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _currentUser = null;
    _events.add(AuthStateEvent.signedOut);
  }

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Stream<AuthStateEvent> get authStateChanges => _events.stream;

  void emitPasswordRecovery() =>
      _events.add(AuthStateEvent.passwordRecovery);

  Future<void> dispose() => _events.close();
}

class _FakeAccount {
  _FakeAccount({required this.user, required this.password});

  final AppUser user;
  final String password;
}

void main() {
  group('SupabaseConfig', () {
    test('points at the real project with a publishable key', () {
      expect(SupabaseConfig.url,
          'https://gsofwewxouehasermuno.supabase.co');
      expect(Uri.tryParse(SupabaseConfig.url)?.hasScheme, isTrue);
      // Publishable keys are public by design — but the service_role
      // key must never appear in the app.
      expect(SupabaseConfig.anonKey.startsWith('sb_publishable_'), isTrue);
      expect(SupabaseConfig.anonKey.contains('service_role'), isFalse);
      expect(SupabaseConfig.passwordResetRedirect,
          'moodweather://reset-password');
    });
  });

  group('AuthService with a fake backend', () {
    late FakeAuthBackend backend;
    late AuthService service;

    setUp(() {
      backend = FakeAuthBackend();
      service = AuthService(backend: backend);
    });

    tearDown(() async {
      await backend.dispose();
    });

    test('isAvailable is true with a backend, false without one', () {
      expect(service.isAvailable, isTrue);
      expect(AuthService().isAvailable, isFalse);
      expect(AuthService().isSignedIn, isFalse);
    });

    test('sign-up creates the user and signs them in', () async {
      final AuthResult result = await service.signUp(
        email: 'test@example.com',
        password: 'secret123',
        displayName: 'Test User',
      );
      expect(result.isSuccess, isTrue);
      expect(result.needsEmailConfirmation, isFalse);
      expect(result.user?.email, 'test@example.com');
      expect(result.user?.displayLabel, 'Test User');
      expect(service.isSignedIn, isTrue);
      expect(service.currentUser?.displayName, 'Test User');
    });

    test('sign-up reports email confirmation when required', () async {
      final FakeAuthBackend confirmingBackend =
          FakeAuthBackend(requireConfirmation: true);
      final AuthService confirmingService =
          AuthService(backend: confirmingBackend);
      addTearDown(confirmingBackend.dispose);

      final AuthResult result = await confirmingService.signUp(
        email: 'confirm@example.com',
        password: 'secret123',
        displayName: 'Confirm Me',
      );
      expect(result.isSuccess, isTrue);
      expect(result.needsEmailConfirmation, isTrue);
      // No session until the confirmation link is clicked.
      expect(confirmingService.isSignedIn, isFalse);

      // After confirmation the same credentials sign in.
      final AuthResult signedIn = await confirmingService.signIn(
        email: 'confirm@example.com',
        password: 'secret123',
      );
      expect(signedIn.isSuccess, isTrue);
      expect(confirmingService.isSignedIn, isTrue);
    });

    test('sign-up with an existing email returns a friendly error',
        () async {
      await service.signUp(
        email: 'dup@example.com',
        password: 'secret123',
      );
      final AuthResult again = await service.signUp(
        email: 'dup@example.com',
        password: 'secret123',
      );
      expect(again.isSuccess, isFalse);
      expect(again.error, contains('already exists'));
      expect(again.error, contains('signing in'));
    });

    test('sign-in with the wrong password returns a friendly error',
        () async {
      await service.signUp(
        email: 'user@example.com',
        password: 'correct-horse',
      );
      await service.signOut();
      final AuthResult wrong = await service.signIn(
        email: 'user@example.com',
        password: 'wrong-password',
      );
      expect(wrong.isSuccess, isFalse);
      expect(wrong.error, 'Wrong email or password. Check both and try again.');
      expect(service.isSignedIn, isFalse);
    });

    test('sign-in with an unknown email fails the same way', () async {
      final AuthResult result = await service.signIn(
        email: 'nobody@example.com',
        password: 'whatever123',
      );
      expect(result.isSuccess, isFalse);
      expect(result.error, contains('Wrong email or password'));
    });

    test('sign-out clears the session and emits the event', () async {
      await service.signUp(
        email: 'out@example.com',
        password: 'secret123',
      );
      expect(service.isSignedIn, isTrue);

      final List<AuthStateEvent> events = <AuthStateEvent>[];
      final StreamSubscription<AuthStateEvent> sub =
          service.authStateChanges.listen(events.add);
      await service.signOut();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(service.isSignedIn, isFalse);
      expect(backend.signOutCalls, 1);
      expect(events, contains(AuthStateEvent.signedOut));
    });

    test('reset password delegates to the backend', () async {
      final String? error =
          await service.resetPassword('reset@example.com');
      expect(error, isNull);
      expect(backend.resetPasswordCalls, 1);
    });

    test('update password delegates to the backend', () async {
      final String? error = await service.updatePassword('new-secret-1');
      expect(error, isNull);
      expect(backend.updatePasswordCalls, 1);
    });

    test('password-recovery event reaches listeners', () async {
      final List<AuthStateEvent> events = <AuthStateEvent>[];
      final StreamSubscription<AuthStateEvent> sub =
          service.authStateChanges.listen(events.add);
      backend.emitPasswordRecovery();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(events, contains(AuthStateEvent.passwordRecovery));
    });

    test('unavailable backend returns a friendly error, never throws',
        () async {
      final AuthService unavailable = AuthService();
      final AuthResult up = await unavailable.signUp(
        email: 'x@example.com',
        password: 'secret123',
      );
      expect(up.isSuccess, isFalse);
      expect(up.error, contains('unavailable'));
      final AuthResult inResult = await unavailable.signIn(
        email: 'x@example.com',
        password: 'secret123',
      );
      expect(inResult.isSuccess, isFalse);
      final String? resetError =
          await unavailable.resetPassword('x@example.com');
      expect(resetError, contains('unavailable'));
      await unavailable.signOut();
    });

    test('AuthException messages are translated to plain language',
        () async {
      final FakeAuthBackend failing = FakeAuthBackend(
        failSignInWith: 'Invalid login credentials',
      );
      final AuthService failingService = AuthService(backend: failing);
      addTearDown(failing.dispose);
      final AuthResult result = await failingService.signIn(
        email: 'x@example.com',
        password: 'secret123',
      );
      expect(result.error, 'Wrong email or password. Check both and try again.');
    });

    test('display label falls back to the email prefix', () {
      const AppUser user =
          AppUser(id: 'u1', email: 'tahseen@example.com');
      expect(user.displayLabel, 'tahseen');
      const AppUser named = AppUser(
        id: 'u2',
        email: 'a@b.com',
        displayName: 'Tahseen',
      );
      expect(named.displayLabel, 'Tahseen');
    });
  });
}
