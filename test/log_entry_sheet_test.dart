import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/screens/log_screen.dart';
import 'package:mood_weather_app/services/mood_log_service.dart';
import 'package:mood_weather_app/theme/mood_theme.dart';

import 'test_helpers.dart';

/// Regression test (v1.18.1): saving from the entry sheet used to
/// throw "A TextEditingController was used after being disposed"
/// (cascading into framework '_dependents.isEmpty', line 6286 on
/// device) because the note controller was disposed in the sheet
/// route's whenComplete — which fires at pop(), while the sheet
/// and its TextField are still mounted for the exit animation and
/// the closing keyboard rebuilds them. Covers create + edit.

void main() {
  setUpAll(disableGoogleFontsFetching);

  testWidgets('+Log Mood -> note -> Save Entry, then edit -> Save Changes', (tester) async {
    late MoodLogService service;
    late Directory dir;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('log_repro');
      Hive.init(dir.path);
      final box = await Hive.openBox<String>('mood_log_r');
      final entries = await Hive.openBox<String>('mood_entries_r');
      service = MoodLogService(box, entries);
      // Seed one existing entry so the list/calendar are populated.
      await service.addEntry(MoodLogEntry.create(
        mood: Mood.udaas,
        timestamp: DateTime.now().subtract(const Duration(days: 1)),
        intensity: 6,
        tags: const ['Work'],
        note: 'seed note that is long enough to show on the card',
      ));
    });

    final logKey = GlobalKey<LogScreenState>();
    int refreshes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setShellState) => Scaffold(
            body: IndexedStack(
              index: 2,
              children: [
                const SizedBox.shrink(),
                const SizedBox.shrink(),
                TickerMode(
                  enabled: true,
                  child: LogScreen(
                    key: logKey,
                    logService: service,
                    logUnavailable: false,
                    accent: MoodTheme.byMood[Mood.khush]!.accent,
                    theme: MoodTheme.byMood[Mood.khush],
                    onLogChanged: (_) =>
                        setShellState(() => refreshes++),
                  ),
                ),
                const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Log Mood Entry'), findsOneWidget);

    await tester.tap(find.text('Log Mood Entry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Save Entry'), findsOneWidget);

    // Pick a mood + tag, type a note (keyboard/focus path).
    await tester.tap(find.text('Udaas').last);
    await tester.pump();
    await tester.ensureVisible(find.byType(TextField).last);
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'hello note');
    await tester.pump();
    await tester.ensureVisible(find.text('Save Entry'));
    await tester.pump();

    await tester.runAsync(() async {
      await tester.tap(find.text('Save Entry'));
      // Let Hive IO complete in real async.
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final Object? ex = tester.takeException();
      if (ex != null) throw ex;
    }
    expect(find.text('Save Entry'), findsNothing);
    expect(service.allRichEntries().length, 2);

    // Edit path: tap the just-saved card, change note, save again.
    await tester.tap(find.text('hello note'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('Save Changes'), findsOneWidget);
    await tester.ensureVisible(find.byType(TextField).last);
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'edited note');
    await tester.pump();
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Save Changes'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Save Changes'), findsNothing);
    expect(
      service.allRichEntries().any((e) => e.note == 'edited note'),
      isTrue,
    );
    // Flush the deferred controller-dispose timer (v1.18.1).
    await tester.pump(const Duration(milliseconds: 700));
  });
}
