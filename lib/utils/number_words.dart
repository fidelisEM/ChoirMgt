/// A whole amount written in words, for the "amount in words" line of a
/// receipt. Only whole numbers are supported; for anything else the receipt
/// leaves the line out rather than guess.

const _enUnits = [
  'zero',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
  'thirteen',
  'fourteen',
  'fifteen',
  'sixteen',
  'seventeen',
  'eighteen',
  'nineteen',
];
const _enTens = [
  '',
  '',
  'twenty',
  'thirty',
  'forty',
  'fifty',
  'sixty',
  'seventy',
  'eighty',
  'ninety',
];

String _enBelowThousand(int n) {
  final parts = <String>[];
  if (n >= 100) {
    parts.add('${_enUnits[n ~/ 100]} hundred');
    n %= 100;
  }
  if (n >= 20) {
    final t = _enTens[n ~/ 10];
    parts.add(n % 10 == 0 ? t : '$t-${_enUnits[n % 10]}');
  } else if (n > 0) {
    parts.add(_enUnits[n]);
  }
  return parts.join(' ');
}

/// "two thousand five hundred", or null when [amount] is not a whole number
/// below a trillion.
String? amountInWordsEnglish(double amount) {
  if (amount < 0 || amount != amount.roundToDouble() || amount >= 1e12) {
    return null;
  }
  var n = amount.round();
  if (n == 0) return 'zero';
  final groups = <(int, String)>[
    (n ~/ 1000000000, 'billion'),
    (n % 1000000000 ~/ 1000000, 'million'),
    (n % 1000000 ~/ 1000, 'thousand'),
    (n % 1000, ''),
  ];
  return [
    for (final g in groups)
      if (g.$1 > 0)
        g.$2.isEmpty
            ? _enBelowThousand(g.$1)
            : '${_enBelowThousand(g.$1)} ${g.$2}',
  ].join(' ');
}

const _swUnits = [
  'sifuri',
  'moja',
  'mbili',
  'tatu',
  'nne',
  'tano',
  'sita',
  'saba',
  'nane',
  'tisa',
];
const _swTens = [
  '',
  'kumi',
  'ishirini',
  'thelathini',
  'arobaini',
  'hamsini',
  'sitini',
  'sabini',
  'themanini',
  'tisini',
];

String _swBelowThousand(int n) {
  final parts = <String>[];
  if (n >= 100) {
    parts.add('mia ${_swUnits[n ~/ 100]}');
    n %= 100;
  }
  if (n >= 10) {
    parts.add(_swTens[n ~/ 10]);
    n %= 10;
  }
  if (n > 0) parts.add(_swUnits[n]);
  return parts.join(' na ');
}

/// "elfu mbili na mia tano", or null when [amount] is not a whole number
/// below a trillion.
String? amountInWordsSwahili(double amount) {
  if (amount < 0 || amount != amount.roundToDouble() || amount >= 1e12) {
    return null;
  }
  final n = amount.round();
  if (n == 0) return 'sifuri';
  final groups = <(int, String)>[
    (n ~/ 1000000000, 'bilioni'),
    (n % 1000000000 ~/ 1000000, 'milioni'),
    (n % 1000000 ~/ 1000, 'elfu'),
    (n % 1000, ''),
  ];
  return [
    for (final g in groups)
      if (g.$1 > 0)
        g.$2.isEmpty
            ? _swBelowThousand(g.$1)
            : '${g.$2} ${_swBelowThousand(g.$1)}',
  ].join(' na ');
}

/// The name of a currency in words, for "Two thousand Tanzanian shillings".
String currencyWords(String code, {required bool swahili}) {
  const en = {
    'TZS': 'Tanzanian shillings',
    'KES': 'Kenyan shillings',
    'UGX': 'Ugandan shillings',
    'USD': 'US dollars',
    'EUR': 'euros',
    'GBP': 'British pounds',
    'RWF': 'Rwandan francs',
  };
  const sw = {
    'TZS': 'shilingi za Kitanzania',
    'KES': 'shilingi za Kenya',
    'UGX': 'shilingi za Uganda',
    'USD': 'dola za Marekani',
    'EUR': 'euro',
    'GBP': 'paundi za Uingereza',
    'RWF': 'faranga za Rwanda',
  };
  return (swahili ? sw : en)[code] ?? code;
}

/// The whole line: "Two thousand Tanzanian shillings only", or null when the
/// amount cannot be written in words.
String? amountLine(double amount, String currency, {required bool swahili}) {
  final words = swahili
      ? amountInWordsSwahili(amount)
      : amountInWordsEnglish(amount);
  if (words == null) return null;
  final first = words[0].toUpperCase() + words.substring(1);
  final name = currencyWords(currency, swahili: swahili);
  return swahili ? '$first $name tu' : '$first $name only';
}
