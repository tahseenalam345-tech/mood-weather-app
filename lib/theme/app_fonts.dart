import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Fonts for the v3 liquid-glass UI (user spec).
///
/// 'Plus Jakarta Sans' for UI labels, 'Playfair Display' (italic)
/// for the quote. google_fonts fetches the files once at runtime
/// (then caches them); if the fetch fails the text falls back to the
/// platform default, so the app never breaks offline.
abstract final class AppFonts {
  static TextStyle jakarta({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
    List<Shadow>? shadows,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      shadows: shadows,
    );
  }

  static TextStyle playfairItalic({
    double? fontSize,
    Color? color,
    double? height,
    List<Shadow>? shadows,
  }) {
    return GoogleFonts.playfairDisplay(
      fontSize: fontSize,
      fontStyle: FontStyle.italic,
      color: color,
      height: height,
      shadows: shadows,
    );
  }
}
