// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Home-screen widget sync/pin disabled; Dart call sites commented out, Android widget files untouched.
// The entire original implementation is preserved below as comments. Nothing was deleted;
// import 'package:flutter/foundation.dart';
// import 'package:home_widget/home_widget.dart';
//
// import '../data/mood_quotes.dart';
// import '../models/mood.dart';
//
// /// Native home-screen widget sync (v1.11.0).
// ///
// /// Pushes the active mood, live weather line and active quote to
// /// the Android AppWidgetProvider (`MoodWeatherWidgetProvider`,
// /// obsidian frosted card) through the home_widget package:
// /// [HomeWidget.saveWidgetData] writes the shared preferences the
// /// Kotlin provider reads, [HomeWidget.updateWidget] asks the
// /// launcher to redraw every placed widget.
// ///
// /// Data keys — Dart, Kotlin and the widget layout must agree:
// /// - `mood_id`       stable mood id, picks the orb drawable
// /// - `mood_name`     e.g. 'Khush'
// /// - `mood_feeling`  e.g. 'Bright & Joyful'
// /// - `weather_line`  e.g. '15° Kharian', or '' when no live
// ///                   weather is known (the provider then hides
// ///                   the weather part — weather is never faked)
// /// - `quote_text`    the active quote, one language
// /// - `quote_author`  e.g. 'Rumi'
// ///
// /// Android is the deliverable (his phone). There is no iOS
// /// WidgetKit target in this project, so every call is guarded to
// /// Android and wrapped so it can never throw into the UI — on
// /// web/iOS/tests this is a silent no-op.
// class HomeWidgetService {
//   HomeWidgetService._();
//
//   /// Fully-qualified provider class the launcher instantiates.
//   /// Must match the receiver declared in AndroidManifest.xml.
//   static const String qualifiedProviderName =
//       'dev.kodrift.mood_weather_app.MoodWeatherWidgetProvider';
//
//   static const String keyMoodId = 'mood_id';
//   static const String keyMoodName = 'mood_name';
//   static const String keyMoodFeeling = 'mood_feeling';
//   static const String keyWeatherLine = 'weather_line';
//   static const String keyQuoteText = 'quote_text';
//   static const String keyQuoteAuthor = 'quote_author';
//
//   /// True only where the native widget exists (Android).
//   static bool get isSupported =>
//       !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
//
//   /// Pushes the latest mood / weather / quote to every placed
//   /// widget. [weatherLine] is null (or empty) when no live
//   /// weather is known — the widget then shows mood + quote only.
//   /// Fire-and-forget: never throws, never blocks the caller.
//   static Future<void> sync({
//     required Mood mood,
//     required MoodQuote quote,
//     String? weatherLine,
//   }) async {
//     if (!isSupported) return;
//     try {
//       await HomeWidget.saveWidgetData<String>(keyMoodId, mood.id);
//       await HomeWidget.saveWidgetData<String>(keyMoodName, mood.labelRoman);
//       await HomeWidget.saveWidgetData<String>(keyMoodFeeling, mood.feeling);
//       await HomeWidget.saveWidgetData<String>(
//         keyWeatherLine,
//         weatherLine ?? '',
//       );
//       await HomeWidget.saveWidgetData<String>(keyQuoteText, quote.text);
//       await HomeWidget.saveWidgetData<String>(keyQuoteAuthor, quote.author);
//       await HomeWidget.updateWidget(
//         qualifiedAndroidName: qualifiedProviderName,
//       );
//     } catch (_) {
//       // No widget placed, launcher quirk, plugin unavailable —
//       // the widget simply keeps its last state.
//     }
//   }
//
//   /// Whether a Mood Weather widget is already pinned on the
//   /// home screen (v1.12.0). The first-run setup sheet seeds
//   /// itself from this instead of asking again. Never throws —
//   /// an unreadable launcher state reads as "not pinned".
//   static Future<bool> isPinned() async {
//     if (!isSupported) return false;
//     try {
//       final List<HomeWidgetInfo> installed =
//           await HomeWidget.getInstalledWidgets();
//       return installed.any(
//         (HomeWidgetInfo info) =>
//             info.androidClassName == qualifiedProviderName ||
//             (info.androidClassName?.endsWith('.MoodWeatherWidgetProvider') ??
//                 false),
//       );
//     } catch (_) {
//       return false;
//     }
//   }
//
//   /// Asks the launcher to pin (add) the widget to the home
//   /// screen (Android 8+, launcher permitting). Returns true when
//   /// the pin prompt was shown; false means the user should add
//   /// it manually (long-press home screen → Widgets → Mood
//   /// Weather). Never throws.
//   static Future<bool> requestPin() async {
//     if (!isSupported) return false;
//     try {
//       final bool supported =
//           await HomeWidget.isRequestPinWidgetSupported() ?? false;
//       if (!supported) return false;
//       await HomeWidget.requestPinWidget(
//         qualifiedAndroidName: qualifiedProviderName,
//       );
//       return true;
//     } catch (_) {
//       return false;
//     }
//   }
// }
//