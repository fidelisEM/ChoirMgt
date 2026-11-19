import 'package:choir_management_system/services/certificate_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('draws a certificate as a PDF', () async {
    final bytes = await buildCertificatePdf(
      holderName: 'Neema Charles',
      choirName: 'Kwaya ya Mtakatifu Aloyce - Burka',
      title: 'Certificate of Appreciation',
      note: 'For faithful service to the choir.',
      certificateNo: 'CERT-2026-00001',
      issuedOn: DateTime(2026, 11, 20),
    );
    expect(bytes.length, greaterThan(1000));
    // Every PDF starts with this header.
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('still draws with no note and a long name', () async {
    final bytes = await buildCertificatePdf(
      holderName: 'Emmanuel Katambala Mwakilembe Junior',
      choirName: 'Kwaya',
      title: 'Cheti cha Uanachama',
      note: '',
      certificateNo: 'CERT-2026-00002',
      issuedOn: DateTime(2026, 1, 5),
      presentedTo: 'Cheti hiki kinatolewa kwa fahari kwa',
      signatureLeft: 'Mwenyekiti',
      signatureRight: 'Katibu',
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
