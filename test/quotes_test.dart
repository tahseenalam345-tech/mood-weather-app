import 'package:flutter_test/flutter_test.dart';
import 'package:mood_weather_app/data/quotes.dart';
import 'package:mood_weather_app/models/mood.dart';

void main() {
  test('every mood has exactly four short, unique, non-empty quotes', () {
    for (final Mood mood in Mood.values) {
      final List<String>? quotes = moodQuotes[mood];
      expect(quotes, isNotNull, reason: '${mood.name} has no quotes');
      expect(quotes!.length, 4, reason: '${mood.name} should have 4 quotes');
      expect(quotes.toSet().length, 4,
          reason: '${mood.name} quotes must be unique');
      for (final String quote in quotes) {
        expect(quote.trim(), isNotEmpty);
        expect(quote.length, lessThanOrEqualTo(90),
            reason: '"$quote" is too long for the quote line');
      }
    }
  });
}
