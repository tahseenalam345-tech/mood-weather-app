// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Wallpaper sync disabled; no wallpaper is applied on launch/mood change/manual.
// The entire original implementation is preserved below as comments. Nothing was deleted;
// import 'dart:async';
//
// import 'package:flutter/foundation.dart';
// import 'package:flutter/services.dart';
//
// import '../models/mood.dart';
// import 'user_profile_service.dart';
//
// /// Outcome of one wallpaper attempt (v1.10.1). Every failure is a
// /// plain, friendly [message] for a snackbar — never a raw
// /// exception, never a crash. The distinct outcomes keep the
// /// real cause diagnosable in logs.
// enum WallpaperOutcome {
//   success,
//   partialHome,
//   partialLock,
//   missingArtwork,
//   decodeFailed,
//   systemRejected,
//   unsupported,
//   failed,
// }
//
// class WallpaperResult {
//   const WallpaperResult(this.outcome, this.message);
//
//   final WallpaperOutcome outcome;
//   final String message;
//
//   bool get isSuccess =>
//       outcome == WallpaperOutcome.success ||
//       outcome == WallpaperOutcome.partialHome ||
//       outcome == WallpaperOutcome.partialLock;
// }
//
// /// Sets a mood's background artwork as the phone wallpaper
// /// (v1.10.0 — static wallpaper sync, Android only).
// ///
// /// A small custom MethodChannel into MainActivity (Kotlin)
// /// instead of a pub package: no new dependency to break on a
// /// Flutter upgrade, and the native side decodes the WebP at
// /// screen size on a background thread, so a mood tap never
// /// janks waiting on it. iOS and web have no wallpaper API —
// /// [isSupported] is false there and Settings hides the controls
// /// behind a plain note instead.
// class WallpaperService {
//   const WallpaperService();
//
//   static const MethodChannel _channel = MethodChannel(
//     'dev.kodrift.mood_weather_app/wallpaper',
//   );
//
//   /// True only where the OS lets an app set the wallpaper:
//   /// Android. Uses [defaultTargetPlatform] (not dart:io) so the
//   /// web build compiles unchanged.
//   static bool get isSupported =>
//       !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
//
//   /// Sets [mood]'s background artwork on [target] screen(s).
//   /// Fire-and-forget safe: asset loading and the platform call
//   /// are both async, and every failure path returns a friendly
//   /// [WallpaperResult] instead of throwing.
//   Future<WallpaperResult> setWallpaper(
//     Mood mood,
//     WallpaperTarget target,
//   ) async {
//     if (!isSupported) {
//       return const WallpaperResult(
//         WallpaperOutcome.unsupported,
//         'Wallpaper sync is only available on Android.',
//       );
//     }
//     final Uint8List bytes;
//     try {
//       final ByteData data = await rootBundle.load(mood.backgroundAsset);
//       bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
//     } catch (error, stackTrace) {
//       // The bg_*.webp artwork is delivered by ZIP, not pushed to
//       // GitHub — on a fresh pull it may not be placed yet.
//       debugPrint(
//         'Wallpaper artwork missing: ${mood.backgroundAsset} '
//         '($error)\n$stackTrace',
//       );
//       return const WallpaperResult(
//         WallpaperOutcome.missingArtwork,
//         'Mood artwork file is missing — wallpaper was not changed.',
//       );
//     }
//     try {
//       final Map<Object?, Object?>? reply = await _channel
//           .invokeMapMethod<Object?, Object?>('setWallpaper', <String, Object>{
//             'bytes': bytes,
//             'target': target.id,
//           });
//       final String outcome = reply?['outcome'] as String? ?? 'failed';
//       debugPrint('Wallpaper native outcome: $outcome');
//       return switch (outcome) {
//         'success' => const WallpaperResult(
//           WallpaperOutcome.success,
//           'Wallpaper updated',
//         ),
//         'partial_home' => const WallpaperResult(
//           WallpaperOutcome.partialHome,
//           'Home wallpaper updated — lock screen is not supported '
//           'on this phone.',
//         ),
//         'partial_lock' => const WallpaperResult(
//           WallpaperOutcome.partialLock,
//           'Lock wallpaper updated — home screen could not be changed.',
//         ),
//         'decode_failed' => const WallpaperResult(
//           WallpaperOutcome.decodeFailed,
//           'Could not read the mood artwork. Please try again.',
//         ),
//         'not_allowed' => const WallpaperResult(
//           WallpaperOutcome.unsupported,
//           'This phone does not allow apps to change the wallpaper.',
//         ),
//         'system_rejected' => const WallpaperResult(
//           WallpaperOutcome.systemRejected,
//           'Could not set the wallpaper. Please try again.',
//         ),
//         _ => const WallpaperResult(
//           WallpaperOutcome.failed,
//           'Could not set the wallpaper. Please try again.',
//         ),
//       };
//     } on MissingPluginException catch (error, stackTrace) {
//       debugPrint('Wallpaper plugin missing: $error\n$stackTrace');
//       return const WallpaperResult(
//         WallpaperOutcome.unsupported,
//         'Wallpaper sync is only available on Android.',
//       );
//     } on PlatformException catch (error, stackTrace) {
//       debugPrint(
//         'Wallpaper platform error: ${error.code} ${error.message} '
//         '${error.details}\n$stackTrace',
//       );
//       return const WallpaperResult(
//         WallpaperOutcome.systemRejected,
//         'Could not set the wallpaper. Please try again.',
//       );
//     } catch (error, stackTrace) {
//       debugPrint('Wallpaper call failed: $error\n$stackTrace');
//       return const WallpaperResult(
//         WallpaperOutcome.failed,
//         'Could not set the wallpaper. Please try again.',
//       );
//     }
//   }
// }
//
// /// Debounces rapid mood taps for Wallpaper Sync (v1.10.0): only
// /// the LATEST mood is ever applied. A tap while a set is already
// /// running replaces the pending mood instead of queueing behind
// /// it, so mashing the orbs never stacks up wallpaper writes —
// /// the phone ends on the last mood picked, with one result.
// class WallpaperSyncDebouncer {
//   WallpaperSyncDebouncer({this._service = const WallpaperService()});
//
//   final WallpaperService _service;
//   Timer? _timer;
//   (Mood, WallpaperTarget)? _pending;
//   bool _running = false;
//   void Function(WallpaperResult result)? _onResult;
//
//   /// Schedules [mood] to become the wallpaper after a short
//   /// quiet period. [onResult] fires once, for the mood that
//   /// actually gets applied.
//   void schedule(
//     Mood mood,
//     WallpaperTarget target, {
//     required void Function(WallpaperResult result) onResult,
//   }) {
//     _pending = (mood, target);
//     _onResult = onResult;
//     _timer?.cancel();
//     if (_running) return; // picked up when the current set ends
//     _timer = Timer(const Duration(milliseconds: 700), _run);
//   }
//
//   Future<void> _run() async {
//     final (Mood, WallpaperTarget)? job = _pending;
//     if (job == null || _running) return;
//     _pending = null;
//     _running = true;
//     final WallpaperResult result = await _service.setWallpaper(job.$1, job.$2);
//     _running = false;
//     // A newer mood arrived while this one was applying: apply it
//     // next and report only its result (latest mood wins).
//     if (_pending != null) {
//       _timer?.cancel();
//       _timer = Timer(const Duration(milliseconds: 300), _run);
//       return;
//     }
//     _onResult?.call(result);
//   }
//
//   void dispose() {
//     _timer?.cancel();
//     _pending = null;
//     _onResult = null;
//   }
// }
//