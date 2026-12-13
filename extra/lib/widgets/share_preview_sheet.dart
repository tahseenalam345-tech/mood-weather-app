import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';

/// Live preview sheet for a shareable card (v1.4.0).
///
/// Opens a frosted-glass bottom sheet showing the EXACT card that
/// will be exported (the same widget, scaled to fit), with a
/// tactile "Share Image" button and a "Save to Gallery" option —
/// so the user sees the card before sending it.
///
/// The PNG is rendered lazily, only when Share or Save is tapped
/// (`ScreenshotController.captureFromWidget` at pixelRatio 3.0),
/// never on sheet open. Sharing goes through share_plus; saving
/// goes through `gal` (MediaStore on Android, Photos on iOS —
/// the Info.plist usage description + the Android permission are
/// declared for it). Both paths show an honest error instead of
/// pretending the card was shared or saved.
Future<void> showShareCardPreview({
  required BuildContext context,
  required Widget card,
  required Size cardSize,
  required String fileName,
  required String shareText,
  required String subject,
  required Color accent,
  MoodTheme? theme,
  String title = 'Your Card',
}) {
  final Color ink = theme?.textPrimary ?? MoodTheme.ink;
  final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
  // v1.12.1 — near-opaque sheetFill (the old cardFill gradient
  // faded to 35% of itself, washing sheet text out over bright
  // Khush/Pur-Sukoon artwork); filledAccent under the white
  // Share label, locally deepened when no theme was passed.
  final Color sheetFill = theme?.sheetFill ?? const Color(0xF5FFFFFF);
  final Color filledAccent =
      theme?.filledAccent ?? Color.lerp(accent, Colors.black, 0.45)!;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) {
      final Size screenSize = MediaQuery.sizeOf(sheetContext);
      final double keyboardInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      final double usableHeight = (screenSize.height - keyboardInset).clamp(
        0.0,
        screenSize.height,
      );
      final double maxHeight = usableHeight * 0.92 < screenSize.height * 0.88
          ? usableHeight * 0.92
          : screenSize.height * 0.88;
      return Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            // v1.13.0 faux glass: sheetFill is near-opaque, so
            // the old backdrop blur added cost, not readability.
            child: Container(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                color: sheetFill,
                border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: SafeArea(
                top: false,
                child: _SharePreviewBody(
                  card: card,
                  cardSize: cardSize,
                  fileName: fileName,
                  shareText: shareText,
                  subject: subject,
                  accent: filledAccent,
                  ink: ink,
                  inkSoft: inkSoft,
                  title: title,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

enum _Busy { none, share, save }

class _SharePreviewBody extends StatefulWidget {
  const _SharePreviewBody({
    required this.card,
    required this.cardSize,
    required this.fileName,
    required this.shareText,
    required this.subject,
    required this.accent,
    required this.ink,
    required this.inkSoft,
    required this.title,
  });

  final Widget card;
  final Size cardSize;
  final String fileName;
  final String shareText;
  final String subject;
  final Color accent;
  final Color ink;
  final Color inkSoft;
  final String title;

  @override
  State<_SharePreviewBody> createState() => _SharePreviewBodyState();
}

class _SharePreviewBodyState extends State<_SharePreviewBody> {
  _Busy _busy = _Busy.none;

  /// Renders the exact previewed card to a high-resolution PNG
  /// (1080 wide at pixelRatio 3.0).
  Future<Uint8List> _renderCard() async {
    final ScreenshotController controller = ScreenshotController();
    return controller.captureFromWidget(
      widget.card,
      context: context,
      pixelRatio: 3.0,
    );
  }

  void _showError(String action, Object e) {
    if (!mounted) return;
    // Plain language only (v1.8.0) — never the raw exception.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not $action the card. Try again.')),
    );
  }

  Future<void> _shareImage() async {
    if (_busy != _Busy.none) return;
    setState(() => _busy = _Busy.share);
    try {
      final Uint8List png = await _renderCard();
      await Share.shareXFiles(
        <XFile>[
          XFile.fromData(png, name: widget.fileName, mimeType: 'image/png'),
        ],
        text: widget.shareText,
        subject: widget.subject,
        // XFile.fromData ignores `name` on non-web platforms, so
        // the file would otherwise be shared without a name.
        fileNameOverrides: <String>[widget.fileName],
      );
    } catch (e) {
      _showError('share', e);
    } finally {
      if (mounted) setState(() => _busy = _Busy.none);
    }
  }

  Future<void> _saveToGallery() async {
    if (_busy != _Busy.none) return;
    setState(() => _busy = _Busy.save);
    try {
      final Uint8List png = await _renderCard();
      await Gal.putImageBytes(
        png,
        name: widget.fileName.replaceAll('.png', ''),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Saved to gallery.')));
    } catch (e) {
      _showError('save', e);
    } finally {
      if (mounted) setState(() => _busy = _Busy.none);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool busy = _busy != _Busy.none;
    final double previewHeight = (MediaQuery.sizeOf(context).height * 0.52)
        .clamp(300.0, 420.0);
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: widget.inkSoft.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const SizedBox(width: 40),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppFonts.jakarta(
                    color: widget.ink,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: 'Close',
                iconSize: 22,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                icon: Icon(Icons.close, color: widget.ink),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Live preview: the exact card, scaled to fit.
          SizedBox(
            height: previewHeight,
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: widget.cardSize.width,
                height: widget.cardSize.height,
                child: widget.card,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: busy ? null : _shareImage,
                  icon: _busy == _Busy.share
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.share_outlined, size: 18),
                  label: Text(
                    _busy == _Busy.share ? 'Making your card…' : 'Share Image',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppFonts.jakarta(fontWeight: FontWeight.w700),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.accent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFF3A3F5C),
                    disabledForegroundColor: Colors.white70,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : _saveToGallery,
                  icon: _busy == _Busy.save
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: widget.ink,
                          ),
                        )
                      : Icon(
                          Icons.download_outlined,
                          size: 18,
                          color: widget.ink,
                        ),
                  label: Text(
                    _busy == _Busy.save ? 'Saving…' : 'Save to Gallery',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppFonts.jakarta(
                      fontWeight: FontWeight.w700,
                      color: widget.ink,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: widget.ink,
                    disabledForegroundColor: widget.ink.withValues(alpha: 0.75),
                    side: BorderSide(color: widget.ink.withValues(alpha: 0.55)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
