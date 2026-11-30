/// A way members can pay their choir: a mobile money number, a bank account,
/// cash, or something else (migration 071).
class PaymentMethodInfo {
  const PaymentMethodInfo({
    required this.id,
    required this.choirId,
    required this.kind,
    required this.provider,
    required this.number,
    required this.name,
    required this.note,
    required this.active,
  });

  factory PaymentMethodInfo.fromJson(Map<String, dynamic> j) =>
      PaymentMethodInfo(
        id: '${j['id']}',
        choirId: '${j['choir_id']}',
        kind: '${j['kind']}',
        provider: '${j['provider'] ?? ''}',
        number: '${j['account_number'] ?? ''}',
        name: '${j['account_name'] ?? ''}',
        note: '${j['note'] ?? ''}',
        active: j['active'] != false,
      );

  final String id;
  final String choirId;

  /// 'mobile', 'bank', 'cash' or 'other'.
  final String kind;
  final String provider;
  final String number;
  final String name;
  final String note;
  final bool active;

  /// The line members read first: "M-Pesa" or "CRDB Bank".
  String get title => provider.isNotEmpty ? provider : kind;

  /// Whether there is a number or account to copy.
  bool get hasNumber => number.isNotEmpty;
}

/// Network and bank names offered as suggestions when adding one.
const paymentProviderSuggestions = {
  'mobile': ['M-Pesa', 'Tigo Pesa', 'Airtel Money', 'HaloPesa', 'T-Pesa'],
  'bank': ['CRDB', 'NMB', 'NBC', 'Stanbic', 'Equity'],
};
