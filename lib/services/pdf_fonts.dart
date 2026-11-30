import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

/// The fonts every PDF uses. The standard PDF fonts only cover basic Latin,
/// so names with other letters print wrongly; Roboto covers Latin extended,
/// Greek and Cyrillic.
class PdfFonts {
  PdfFonts._(this.regular, this.bold);

  final pw.Font regular;
  final pw.Font bold;

  /// The standard fonts, used until [load] has run or if it fails.
  static final PdfFonts fallback = PdfFonts._(
    pw.Font.helvetica(),
    pw.Font.helveticaBold(),
  );

  static PdfFonts? _loaded;

  /// Loads the fonts once. If they cannot be read the standard fonts are used,
  /// so a PDF is still produced.
  static Future<PdfFonts> load() async {
    final cached = _loaded;
    if (cached != null) return cached;
    try {
      final regular = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
      );
      final bold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
      );
      return _loaded = PdfFonts._(regular, bold);
    } catch (_) {
      return fallback;
    }
  }

  /// The theme to give a `pw.Document` so that all its text uses these fonts.
  pw.ThemeData get theme =>
      pw.ThemeData.withFont(base: regular, bold: bold, italic: regular);
}
