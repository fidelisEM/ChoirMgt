import 'package:choir_management_system/utils/number_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('English amounts', () {
    expect(amountInWordsEnglish(0), 'zero');
    expect(amountInWordsEnglish(21), 'twenty-one');
    expect(amountInWordsEnglish(100), 'one hundred');
    expect(amountInWordsEnglish(2000), 'two thousand');
    expect(amountInWordsEnglish(1250), 'one thousand two hundred fifty');
    expect(amountInWordsEnglish(100000), 'one hundred thousand');
    expect(amountInWordsEnglish(2500000), 'two million five hundred thousand');
  });

  test('Swahili amounts', () {
    expect(amountInWordsSwahili(0), 'sifuri');
    expect(amountInWordsSwahili(5), 'tano');
    expect(amountInWordsSwahili(12), 'kumi na mbili');
    expect(amountInWordsSwahili(25), 'ishirini na tano');
    expect(amountInWordsSwahili(100), 'mia moja');
    expect(amountInWordsSwahili(125), 'mia moja na ishirini na tano');
    expect(amountInWordsSwahili(1000), 'elfu moja');
    expect(amountInWordsSwahili(2000), 'elfu mbili');
    expect(amountInWordsSwahili(1500), 'elfu moja na mia tano');
    expect(amountInWordsSwahili(1000000), 'milioni moja');
  });

  test('an amount with cents or a negative amount is not written in words', () {
    expect(amountInWordsEnglish(10.5), isNull);
    expect(amountInWordsSwahili(10.5), isNull);
    expect(amountInWordsEnglish(-3), isNull);
  });

  test('the whole line names the currency', () {
    expect(
      amountLine(2000, 'TZS', swahili: false),
      'Two thousand Tanzanian shillings only',
    );
    expect(
      amountLine(2000, 'TZS', swahili: true),
      'Elfu mbili shilingi za Kitanzania tu',
    );
    expect(amountLine(2000, 'XYZ', swahili: false), 'Two thousand XYZ only');
  });
}
