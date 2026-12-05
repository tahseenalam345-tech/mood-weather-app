import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:mood_weather_app/widgets/weather_chip.dart';

import 'test_helpers.dart';

/// The loading chip lives in its own file (not in widget_test.dart):
/// pumping a bare MaterialApp for it after the full-app tests in that
/// file hung the suite, while the same test passes instantly alone.
/// The chip itself is a static hourglass + text — no animation — so
/// this is about test isolation, not the widget.
void main() {
  setUpAll(() {
    disableGoogleFontsFetching();
  });

  testWidgets('Loading chip shows a loading state, never a fake temperature',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: WeatherLoadingChip())),
    );
    expect(find.text('Loading weather…'), findsOneWidget);
    expect(find.textContaining('°'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
