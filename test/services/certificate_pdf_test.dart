import 'dart:convert';
import 'dart:typed_data';

import 'package:choir_management_system/services/certificate_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

// A one-pixel PNG, enough to check that a logo is accepted.
final _logo = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

bool _isPdf(List<int> bytes) => String.fromCharCodes(bytes.take(5)) == '%PDF-';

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
    expect(_isPdf(bytes), isTrue);
  });

  test('accepts the choir logo', () async {
    final bytes = await buildCertificatePdf(
      holderName: 'Neema Charles',
      choirName: 'Kwaya',
      title: 'Certificate of Membership',
      note: '',
      certificateNo: 'CERT-2026-00003',
      issuedOn: DateTime(2026, 11, 20),
      logo: _logo,
    );
    expect(_isPdf(bytes), isTrue);
  });

  test('falls back to the seal when the logo cannot be read', () async {
    final bytes = await buildCertificatePdf(
      holderName: 'Neema Charles',
      choirName: 'Kwaya',
      title: 'Certificate of Membership',
      note: '',
      certificateNo: 'CERT-2026-00004',
      issuedOn: DateTime(2026, 11, 20),
      logo: Uint8List.fromList([1, 2, 3]),
    );
    expect(_isPdf(bytes), isTrue);
  });

  test('still draws with no note, a long name and Swahili wording', () async {
    final bytes = await buildCertificatePdf(
      holderName: 'Emmanuel Katambala Mwakilembe Junior',
      choirName: 'Kwaya',
      title: 'Cheti cha Uanachama',
      note: '',
      certificateNo: 'CERT-2026-00002',
      issuedOn: DateTime(2026, 1, 5),
      presentedTo: 'Cheti hiki kinatolewa kwa fahari kwa',
    );
    expect(_isPdf(bytes), isTrue);
  });

  test('names the three signatories in English and Swahili', () {
    expect(certificateSignatories.length, 3);
    expect(certificateSignatories[0].swahili, 'Mlezi wa Kwaya');
    expect(certificateSignatories[1].swahili, 'Mwenyekiti wa Kwaya');
    expect(certificateSignatories[2].swahili, 'Katibu wa Kwaya');
    expect(certificateSignatories[0].english, contains('Patron'));
  });
}
