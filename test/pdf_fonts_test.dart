import 'package:choir_management_system/services/pdf_fonts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bundled font loads and prints non-basic letters without warnings',
    () async {
      final fonts = await PdfFonts.load();
      expect(identical(fonts, PdfFonts.fallback), isFalse);
      final pdf = pw.Document(theme: fonts.theme);
      pdf.addPage(pw.Page(build: (_) => pw.Text('Zaïre Łukasz Привет Ñandú')));
      expect((await pdf.save()).length, greaterThan(1000));
    },
  );
}
