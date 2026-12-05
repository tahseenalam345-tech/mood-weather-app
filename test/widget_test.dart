import 'package:flutter_test/flutter_test.dart';

import 'package:mood_weather_app/main.dart';

void main() {
  testWidgets('Home screen shows title and all six moods',
      (tester) async {
    await tester.pumpWidget(const MoodWeatherApp());
    // Bounded pumps only: the weather painters run repeating
    // controllers, so pumpAndSettle would never settle.
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Mood Weather'), findsOneWidget);
    for (final label in [
      'Khush',
      'Udaas',
      'Ghussa',
      'Thaka Hua',
      'Pareshan',
      'Pur-Sukoon',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('HOW ARE YOU FEELING TODAY?'), findsOneWidget);
    expect(find.text('Share Mood & Weather Card'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
