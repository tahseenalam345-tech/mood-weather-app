import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
/// (which starts the tilt subscription in WeatherCanvas).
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
