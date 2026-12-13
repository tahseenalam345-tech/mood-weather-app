// DISABLED 2026-12-13 (commented out per request; restore by uncommenting): Quick Tour disabled; never shown.
// The entire original implementation is preserved below as comments. Nothing was deleted;
// import 'dart:math' as math;
//
// import 'package:material_ui/material_ui.dart';
//
// import '../theme/app_fonts.dart';
// import '../theme/mood_theme.dart';
// import 'glass_card.dart';
//
// /// Quick feature tour spotlight overlay (v1.9.0).
// ///
// /// A custom lightweight walkthrough — no third-party coach-mark
// /// package, so the tooltip is the app's own frosted [GlassCard]
// /// (blur sigma 22, same as every other card) and the spotlight
// /// ring carries the active mood's accent. The shell measures the
// /// four targets (audio pill, centre orb, Weather tab, Log +
// /// Report tabs) and hands this overlay one target rect at a
// /// time; the cutout glides between steps and the tooltip card
// /// sits below the target on the top half of the screen, above
// /// it on the bottom half, always clamped inside the safe area
// /// so small screens never clip it.
// ///
// /// The overlay absorbs every touch: while the tour runs, the
// /// only way forward is Next / Skip, so a stray tap can never
// /// switch moods or tabs underneath the spotlight.
// class AppTourOverlay extends StatelessWidget {
//   const AppTourOverlay({
//     super.key,
//     required this.step,
//     required this.total,
//     required this.targetRect,
//     required this.text,
//     required this.accent,
//     required this.theme,
//     required this.onNext,
//     required this.onSkip,
//   });
//
//   /// Zero-based current step.
//   final int step;
//
//   /// Total number of steps.
//   final int total;
//
//   /// The spotlight target, in global (screen) coordinates.
//   final Rect targetRect;
//
//   /// Tooltip copy for this step.
//   final String text;
//
//   /// Active mood accent — spotlight ring, dots and Next pill.
//   final Color accent;
//
//   /// Active mood theme — tooltip glass + text colours.
//   final MoodTheme theme;
//
//   /// Next button (on the last step this finishes the tour).
//   final VoidCallback onNext;
//
//   /// Skip button (ends the tour from any step).
//   final VoidCallback onSkip;
//
//   @override
//   Widget build(BuildContext context) {
//     final Size screen = MediaQuery.sizeOf(context);
//     final EdgeInsets safe = MediaQuery.paddingOf(context);
//     // Reserve enough room for wrapped copy (including the
//     // longer eye-icon instruction) + the button row when
//     // clamping on compact screens.
//     final double textScale = MediaQuery.textScalerOf(context).scale(1);
//     final double cardReserve = 170 + 50 * textScale;
//     const double gap = 18;
//
//     return TweenAnimationBuilder<double>(
//       tween: Tween<double>(begin: 0, end: 1),
//       duration: const Duration(milliseconds: 300),
//       curve: Curves.easeOut,
//       builder: (context, fade, child) => Opacity(opacity: fade, child: child),
//       child: TweenAnimationBuilder<Rect?>(
//         // begin stays null: the first frame lands on the first
//         // target, and every step change glides from the current
//         // rect to the new one.
//         tween: RectTween(end: targetRect),
//         duration: const Duration(milliseconds: 380),
//         curve: Curves.easeInOut,
//         builder: (context, rect, _) {
//           final Rect spot = (rect ?? targetRect).inflate(6);
//           final bool cardBelow = spot.center.dy < screen.height * 0.55;
//           final double? top = cardBelow
//               ? math.min(
//                   spot.bottom + gap,
//                   screen.height - safe.bottom - cardReserve - 16,
//                 )
//               : null;
//           final double? bottom = cardBelow
//               ? null
//               : math.min(
//                   screen.height - spot.top + gap,
//                   screen.height - safe.top - cardReserve - 16,
//                 );
//           return Stack(
//             children: [
//               // Dim + spotlight cutout. The GestureDetector
//               // absorbs every touch so nothing under the tour
//               // can be tapped by accident.
//               Positioned.fill(
//                 child: GestureDetector(
//                   behavior: HitTestBehavior.opaque,
//                   onTap: () {},
//                   child: CustomPaint(
//                     painter: _SpotlightPainter(
//                       spot: spot,
//                       // v1.12.1 — deepened ring on light scenes.
//                       accent: theme.isDarkScene ? accent : theme.filledAccent,
//                     ),
//                   ),
//                 ),
//               ),
//               // Frosted-glass tooltip card.
//               Positioned(
//                 left: 20,
//                 right: 20,
//                 top: top == null ? null : math.max(top, safe.top + 12),
//                 bottom: bottom == null
//                     ? null
//                     : math.max(bottom, safe.bottom + 12),
//                 // v1.11.1 — transparent Material: this overlay sits
//                 // in a Stack OUTSIDE the Scaffold, so without a
//                 // Material ancestor the tooltip Text inherits the
//                 // debug error style (yellow double underlines).
//                 child: Material(
//                   type: MaterialType.transparency,
//                   child: GlassCard(
//                     accent: accent,
//                     theme: theme,
//                     padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
//                     child: Column(
//                       mainAxisSize: MainAxisSize.min,
//                       crossAxisAlignment: CrossAxisAlignment.stretch,
//                       children: [
//                         AnimatedSwitcher(
//                           duration: const Duration(milliseconds: 250),
//                           transitionBuilder: (child, animation) =>
//                               FadeTransition(opacity: animation, child: child),
//                           child: Text(
//                             text,
//                             key: ValueKey<int>(step),
//                             maxLines: 6,
//                             overflow: TextOverflow.ellipsis,
//                             style: AppFonts.jakarta(
//                               color: theme.textPrimary,
//                               fontSize: 15,
//                               fontWeight: FontWeight.w600,
//                               height: 1.35,
//                             ),
//                           ),
//                         ),
//                         const SizedBox(height: 14),
//                         Row(
//                           children: [
//                             // Step dots.
//                             for (int i = 0; i < total; i++) ...[
//                               Container(
//                                 width: i == step ? 18 : 7,
//                                 height: 7,
//                                 decoration: BoxDecoration(
//                                   color: i == step
//                                       ? (theme.isDarkScene
//                                             ? accent
//                                             : theme.filledAccent)
//                                       : theme.textPrimary.withValues(
//                                           alpha: 0.30,
//                                         ),
//                                   borderRadius: BorderRadius.circular(4),
//                                 ),
//                               ),
//                               if (i < total - 1) const SizedBox(width: 6),
//                             ],
//                             const Spacer(),
//                             TextButton(
//                               onPressed: onSkip,
//                               style: TextButton.styleFrom(
//                                 foregroundColor: theme.textSecondary,
//                                 padding: const EdgeInsets.symmetric(
//                                   horizontal: 14,
//                                   vertical: 8,
//                                 ),
//                               ),
//                               child: Text(
//                                 'Skip',
//                                 maxLines: 1,
//                                 overflow: TextOverflow.ellipsis,
//                                 style: AppFonts.jakarta(
//                                   fontSize: 14,
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                             ),
//                             const SizedBox(width: 6),
//                             FilledButton(
//                               onPressed: onNext,
//                               style: FilledButton.styleFrom(
//                                 // v1.12.1 — deepened accent so the
//                                 // white label keeps contrast.
//                                 backgroundColor: theme.filledAccent,
//                                 foregroundColor: Colors.white,
//                                 padding: const EdgeInsets.symmetric(
//                                   horizontal: 22,
//                                   vertical: 10,
//                                 ),
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(999),
//                                 ),
//                               ),
//                               child: Text(
//                                 'Next',
//                                 maxLines: 1,
//                                 overflow: TextOverflow.ellipsis,
//                                 style: AppFonts.jakarta(
//                                   fontSize: 14,
//                                   fontWeight: FontWeight.w700,
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ],
//                     ),
//                   ),
//                 ),
//               ),
//             ],
//           );
//         },
//       ),
//     );
//   }
// }
//
// /// Paints the dim layer with a rounded-rect spotlight cutout
// /// (even-odd fill) and an accent ring around the target.
// class _SpotlightPainter extends CustomPainter {
//   _SpotlightPainter({required this.spot, required this.accent});
//
//   final Rect spot;
//   final Color accent;
//
//   /// Pre-allocated (v1.9.1): the spotlight glides between steps,
//   /// repainting every frame — no Paint/Path allocation per frame.
//   final Paint _dimPaint = Paint()..color = Colors.black.withValues(alpha: 0.55);
//   final Paint _ringPaint = Paint()
//     ..style = PaintingStyle.stroke
//     ..strokeWidth = 2;
//   final Path _dimPath = Path();
//
//   @override
//   void paint(Canvas canvas, Size size) {
//     final RRect cutout = RRect.fromRectAndRadius(
//       spot,
//       const Radius.circular(20),
//     );
//     final Path dim = _dimPath
//       ..reset()
//       ..addRect(Offset.zero & size)
//       ..addRRect(cutout)
//       ..fillType = PathFillType.evenOdd;
//     canvas.drawPath(dim, _dimPaint);
//     _ringPaint.color = accent.withValues(alpha: 0.9);
//     canvas.drawRRect(cutout, _ringPaint);
//   }
//
//   @override
//   bool shouldRepaint(_SpotlightPainter oldDelegate) =>
//       oldDelegate.spot != spot || oldDelegate.accent != accent;
// }
//