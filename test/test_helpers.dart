import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// google_fonts tries to fetch font files over HTTP at runtime. In
/// widget tests the HttpClient is mocked (400) and the pending fetch
/// leaves a Timer behind, failing the test harness invariant ("A
/// Timer is still pending even after the widget tree was disposed").
/// Turn runtime fetching off so tests render with the fallback font;
/// `find.text` matchers work the same either way.
///
/// Call in `setUpAll` of any test file that pumps a widget using
/// [AppFonts] (the home screen, the weather chip, the app shell).
void disableGoogleFontsFetching() {
  GoogleFonts.config.allowRuntimeFetching = false;
}

/// Flushes the zero-duration `Future.delayed(Duration.zero)` timers that
/// flutter_animate's `Animate` widget schedules in `_restart` (initState).
/// The timers are created during a pump's frame, after that pump's clock
/// elapse, so they stay pending at test end unless the clock advances
/// once more. A short pump fires them (they are scheduled for the
/// current fake time). Call at the end of any pump sequence that builds
/// the home screen (hero orb + 6 mood orbs all use flutter_animate).
Future<void> flushAnimateTimers(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 100));
}

/// The sensors plugin has no implementation in widget tests. Two
/// fire-and-forget calls would otherwise surface as unhandled
/// MissingPluginExceptions that no try/catch or stream onError can
/// reach:
///  * the method channel's `setAccelerationSamplingPeriod`, and
///  * the accelerometer event channel's `listen`.
///
/// Pretend the platform accepts the sampling period and that the
/// sensor stream opens but never emits — tilt stays zero in tests.
///
/// Call in `setUpAll` of any test file that pumps the home screen
/// (which starts the tilt subscription in LiveAtmosphereBackground).
void mockSensorsMethodChannel() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final TestDefaultBinaryMessengerBinding binding =
      TestDefaultBinaryMessengerBinding.instance;
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/sensors/method'),
    (MethodCall call) async => null,
  );
  binding.defaultBinaryMessenger.setMockStreamHandler(
    const EventChannel('dev.fluttercommunity.plus/sensors/accelerometer'),
    MockStreamHandler.inline(
      onListen: (_, _) {},
      onCancel: (_) {},
    ),
  );
}
