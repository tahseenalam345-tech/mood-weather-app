import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mood_weather_app/screens/auth_screen.dart';
import 'package:mood_weather_app/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'test_helpers.dart';

/// Minimal fake backend for the screen tests: never touches the
/// network, so no test creates a real user in the project.
class _ScreenFakeBackend implements AuthBackend {
  _ScreenFakeBackend({this.requireConfirmation = false});

  final bool requireConfirmation;

  final Map<String, String> _passwords = <String, String>{};
  AppUser? _currentUser;
  final StreamController<AuthStateEvent> _events =
      StreamController<AuthStateEvent>.broadcast();

  @override
  Future<({AppUser? user, bool needsEmailConfirmation})> signUp({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (_passwords.containsKey(email)) {
      throw const AuthException('User already registered');
    }
    final AppUser user = AppUser(
      id: 'u-${_passwords.length + 1}',
      email: email,
      displayName: displayName,
    );
    _passwords[email] = password;
    if (requireConfirmation) {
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
    if (_passwords[email] != password) {
      throw const AuthException('Invalid login credentials');
    }
    _currentUser = AppUser(id: 'u-1', email: email);
    _events.add(AuthStateEvent.signedIn);
    return _currentUser;
  }

  @override
  Future<void> resetPassword(String email) async {}

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _events.add(AuthStateEvent.signedOut);
  }

  @override
  AppUser? get currentUser => _currentUser;

  @override
  Stream<AuthStateEvent> get authStateChanges => _events.stream;

  Future<void> dispose() => _events.close();
}

void main() {
  setUpAll(() {
    disableGoogleFontsFetching();
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    AuthService service, {
    AuthMode mode = AuthMode.signIn,
    required VoidCallback onClose,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthScreen(
          authService: service,
          initialMode: mode,
          onClose: onClose,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('sign-in succeeds and closes the screen', (tester) async {
    final _ScreenFakeBackend backend = _ScreenFakeBackend();
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);
    await service.signUp(
      email: 'user@example.com',
      password: 'secret123',
      displayName: 'User',
    );
    await service.signOut();

    bool closed = false;
    await pumpScreen(
      tester,
      service,
      onClose: () => closed = true,
    );

    expect(find.text('Welcome back'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).at(0),
      'user@example.com',
    );
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(closed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wrong password shows a friendly error', (tester) async {
    final _ScreenFakeBackend backend = _ScreenFakeBackend();
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);
    await service.signUp(
      email: 'user@example.com',
      password: 'secret123',
    );

    bool closed = false;
    await pumpScreen(
      tester,
      service,
      onClose: () => closed = true,
    );

    await tester.enterText(
      find.byType(TextField).at(0),
      'user@example.com',
    );
    await tester.enterText(find.byType(TextField).at(1), 'nope-nope-nope');
    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(closed, isFalse);
    expect(
      find.text('Wrong email or password. Check both and try again.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty fields are validated before any network call',
      (tester) async {
    final _ScreenFakeBackend backend = _ScreenFakeBackend();
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);

    bool closed = false;
    await pumpScreen(
      tester,
      service,
      onClose: () => closed = true,
    );

    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(closed, isFalse);
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-up with confirmation shows the check-email state',
      (tester) async {
    final _ScreenFakeBackend backend =
        _ScreenFakeBackend(requireConfirmation: true);
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);

    bool closed = false;
    await pumpScreen(
      tester,
      service,
      mode: AuthMode.signUp,
      onClose: () => closed = true,
    );

    expect(find.text('Create your account'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'New User');
    await tester.enterText(
      find.byType(TextField).at(1),
      'new@example.com',
    );
    await tester.enterText(find.byType(TextField).at(2), 'secret123');
    await tester.enterText(find.byType(TextField).at(3), 'secret123');
    await tester.tap(find.text('Create account'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(closed, isFalse);
    expect(find.text('Check your email'), findsOneWidget);
    expect(find.textContaining('new@example.com'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('forgot password sends the link and shows confirmation',
      (tester) async {
    final _ScreenFakeBackend backend = _ScreenFakeBackend();
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);

    bool closed = false;
    await pumpScreen(
      tester,
      service,
      mode: AuthMode.forgotPassword,
      onClose: () => closed = true,
    );

    expect(find.text('Reset password'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).at(0),
      'reset@example.com',
    );
    await tester.tap(find.text('Send reset link'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(closed, isFalse);
    expect(find.textContaining('Reset link sent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('close button calls onClose', (tester) async {
    final _ScreenFakeBackend backend = _ScreenFakeBackend();
    final AuthService service = AuthService(backend: backend);
    addTearDown(backend.dispose);

    bool closed = false;
    await pumpScreen(
      tester,
      service,
      onClose: () => closed = true,
    );

    await tester.tap(find.byIcon(Icons.close));
    expect(closed, isTrue);
    expect(tester.takeException(), isNull);
  });
}
