import 'package:choir_management_system/models/receipt_assets.dart';
import 'package:choir_management_system/models/receipt_model.dart';
import 'package:choir_management_system/services/receipt_pdf.dart';
import 'package:flutter_test/flutter_test.dart';

ReceiptLabels labels() => ReceiptLabels(
  title: 'OFFICIAL PAYMENT RECEIPT',
  number: 'Receipt no.',
  dateTime: 'Date and time',
  paid: 'PAID',
  void_: 'VOID',
  receivedFrom: 'Received from',
  memberId: 'Member ID',
  choir: 'Choir',
  phone: 'Phone',
  description: 'Description',
  amount: 'Amount',
  totalReceived: 'Total amount received',
  method: 'Method',
  reference: 'Reference',
  receivedBy: 'Received by',
  inWords: 'Amount in words',
  notCounted: 'Not counted towards any contribution',
  treasurer: 'Treasurer',
  signature: 'Signature',
  stamp: 'Official choir stamp',
  thanks: 'Thank you.',
  verifyHow: 'To verify:',
  scanToVerify: 'Scan to verify',
  computerGenerated: 'This is a computer-generated receipt',
  reissued: 'Reissued copy no.',
  countsAs: 'counts as',
  swahili: false,
  methodName: (m) => m,
);

ReceiptData data({
  List<ReceiptItem> items = const [],
  double amount = 3000,
  String currency = 'TZS',
  double unallocated = 0,
  String description = '',
  bool voided = false,
  int reissue = 0,
}) => ReceiptData(
  receiptNo: 'KTB-001-2026-00007',
  verifyCode: 'abc123def456',
  isChoir: false,
  voided: voided,
  voidReason: voided ? 'The payment was reversed' : '',
  reissueCount: reissue,
  paymentId: 'p1',
  amount: amount,
  currency: currency,
  paidAt: DateTime(2026, 11, 26, 14, 30),
  method: 'cash',
  reference: 'MP123',
  description: description,
  receivedBy: 'Treasurer Name',
  payerName: 'Asha Mushi',
  payerId: 'KTB-001-0004',
  payerPhone: '0712 000 000',
  choirName: 'KWAYA YA TOKEO LA BWANA – BURKA',
  parish: 'Burka',
  diocese: 'Arusha',
  country: 'Tanzania',
  logoUrl: '',
  contactPhone: '',
  contactEmail: '',
  items: items,
  unallocated: unallocated,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the lines of a receipt are the real transaction', () {
    test('only what was paid is listed, with the real amounts', () {
      final rows = receiptRows(
        data(
          items: const [
            ReceiptItem(
              title: 'Annual Membership Fee',
              amount: 2000,
              countedAmount: 2000,
              countedCurrency: 'TZS',
            ),
            ReceiptItem(
              title: 'System Maintenance Fee',
              amount: 1000,
              countedAmount: 1000,
              countedCurrency: 'TZS',
            ),
          ],
        ),
        labels(),
      );
      expect(rows, [
        ['Annual Membership Fee', 'TZS 2,000'],
        ['System Maintenance Fee', 'TZS 1,000'],
      ]);
    });

    test('a fee that was not paid never appears', () {
      final rows = receiptRows(
        data(
          amount: 2000,
          items: const [
            ReceiptItem(
              title: 'Annual Membership Fee',
              amount: 2000,
              countedAmount: 2000,
              countedCurrency: 'TZS',
            ),
          ],
        ),
        labels(),
      );
      expect(rows, hasLength(1));
      expect(rows.expand((r) => r).join(), isNot(contains('Maintenance')));
    });

    test('a payment counted towards nothing shows its own description', () {
      final rows = receiptRows(
        data(amount: 5000, description: 'Donation', unallocated: 5000),
        labels(),
      );
      expect(rows, [
        ['Donation', 'TZS 5,000'],
      ]);
    });

    test('money that counted towards nothing is shown as such', () {
      final rows = receiptRows(
        data(
          amount: 8000,
          unallocated: 3000,
          items: const [
            ReceiptItem(
              title: 'Monthly dues',
              amount: 5000,
              countedAmount: 5000,
              countedCurrency: 'TZS',
            ),
          ],
        ),
        labels(),
      );
      expect(rows[0], ['Monthly dues', 'TZS 5,000']);
      expect(rows[1], ['Not counted towards any contribution', 'TZS 3,000']);
    });

    test('a payment in another currency shows what it counted as', () {
      final rows = receiptRows(
        data(
          amount: 10,
          currency: 'USD',
          items: const [
            ReceiptItem(
              title: 'Monthly dues',
              amount: 10,
              countedAmount: 25000,
              countedCurrency: 'TZS',
            ),
          ],
        ),
        labels(),
      );
      expect(rows.single[0], contains('Monthly dues'));
      expect(rows.single[0], contains('counts as TZS 25,000'));
      expect(rows.single[1], 'USD 10');
    });
  });

  group('the receipt PDF is produced for every paper size', () {
    for (final format in ReceiptFormat.values) {
      test('${format.name}', () async {
        final bytes = await buildReceiptPdf(
          data: data(
            items: const [
              ReceiptItem(
                title: 'Annual Membership Fee',
                amount: 3000,
                countedAmount: 3000,
                countedCurrency: 'TZS',
              ),
            ],
          ),
          labels: labels(),
          verifyUrl: 'https://example.org/?receipt=abc123def456',
          format: format,
        );
        expect(bytes.length, greaterThan(2000));
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      });
    }

    test(
      'a void, reissued receipt without a logo or link still builds',
      () async {
        final bytes = await buildReceiptPdf(
          data: data(voided: true, reissue: 2),
          labels: labels(),
        );
        expect(bytes.length, greaterThan(2000));
      },
    );
  });

  group('signature and stamp', () {
    const onePixel =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
    final assets = ReceiptAssets.fromJson({
      'signature': onePixel,
      'stamp': onePixel,
      'signer_name': 'Asha Mwita',
      'signer_title': 'Treasurer',
    });

    test('the pictures and the signatory are read', () {
      expect(assets.signature, isNotNull);
      expect(assets.stamp, isNotNull);
      expect(assets.signerName, 'Asha Mwita');
      expect(assets.isEmpty, isFalse);
      expect(const ReceiptAssets().isEmpty, isTrue);
    });

    test('a damaged picture is ignored instead of breaking the receipt', () {
      final bad = ReceiptAssets.fromJson({'signature': '***not base64***'});
      expect(bad.signature, isNull);
    });

    for (final format in ReceiptFormat.values) {
      test('${format.name} builds with a signature and a stamp', () async {
        final bytes = await buildReceiptPdf(
          data: data(),
          labels: labels(),
          format: format,
          assets: assets,
        );
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        expect(bytes.length, greaterThan(2000));
      });
    }

    test('a receipt without them still builds', () async {
      final bytes = await buildReceiptPdf(
        data: data(),
        labels: labels(),
        assets: const ReceiptAssets(),
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });
}
