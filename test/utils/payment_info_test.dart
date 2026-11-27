import 'package:choir_management_system/models/payment_method_model.dart';
import 'package:choir_management_system/models/receipt_assets.dart';
import 'package:choir_management_system/utils/app_translations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a mobile money entry is read with its number to copy', () {
    final m = PaymentMethodInfo.fromJson({
      'id': 'm1',
      'choir_id': 'c',
      'kind': 'mobile',
      'provider': 'M-Pesa',
      'account_number': '0755 123 456',
      'account_name': 'Burka Choir',
      'note': 'Use your name as the reference',
      'active': true,
    });
    expect(m.title, 'M-Pesa');
    expect(m.hasNumber, isTrue);
    expect(m.number, '0755 123 456');
  });

  test('cash has nothing to copy', () {
    final m = PaymentMethodInfo.fromJson({
      'id': 'm2',
      'choir_id': 'c',
      'kind': 'cash',
      'provider': '',
      'account_number': '',
      'account_name': '',
      'note': 'Give it to the treasurer',
    });
    expect(m.hasNumber, isFalse);
    expect(m.title, 'cash');
    expect(m.active, isTrue);
  });

  test('a hidden entry is read as hidden', () {
    final m = PaymentMethodInfo.fromJson({
      'id': 'm3',
      'choir_id': 'c',
      'kind': 'bank',
      'provider': 'CRDB',
      'account_number': '0150',
      'active': false,
    });
    expect(m.active, isFalse);
  });

  test(
    'the receipt language comes from the choir only when it is a known one',
    () {
      expect(ReceiptAssets.fromJson({'language': 'sw'}).language, 'sw');
      expect(ReceiptAssets.fromJson({'language': 'en'}).language, 'en');
      expect(ReceiptAssets.fromJson({'language': 'fr'}).language, isNull);
      expect(ReceiptAssets.fromJson({}).language, isNull);
    },
  );

  test(
    'words can be looked up in a chosen language whatever the app speaks',
    () {
      final en = AppTranslations.lookup('rcTitle', 'en');
      final sw = AppTranslations.lookup('rcTitle', 'sw');
      expect(en, isNot(sw));
      expect(en, isNot('rcTitle'));
    },
  );

  test('a word with no translation falls back to English, then to the key', () {
    expect(
      AppTranslations.lookup('rcTitle', 'xx'),
      AppTranslations.lookup('rcTitle', 'en'),
    );
    expect(
      AppTranslations.lookup('noSuchKeyAnywhere', 'sw'),
      'noSuchKeyAnywhere',
    );
  });
}
