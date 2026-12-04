/// One line of a receipt: what part of the payment counted towards what.
class ReceiptItem {
  const ReceiptItem({
    required this.title,
    required this.amount,
    required this.countedAmount,
    required this.countedCurrency,
  });

  factory ReceiptItem.fromJson(Map<String, dynamic> json) => ReceiptItem(
    title: '${json['title'] ?? ''}',
    amount: ((json['amount'] ?? 0) as num).toDouble(),
    countedAmount: ((json['counted_amount'] ?? 0) as num).toDouble(),
    countedCurrency: '${json['counted_currency'] ?? ''}',
  );

  final String title;

  /// Taken from the payment, in the currency it was paid in.
  final double amount;

  /// What it counted as, in the contribution's currency.
  final double countedAmount;
  final String countedCurrency;
}

/// Everything on an official receipt, taken from the actual payment records.
/// Nothing here is invented or filled in with a default amount.
class ReceiptData {
  const ReceiptData({
    required this.receiptNo,
    required this.verifyCode,
    required this.isChoir,
    required this.voided,
    required this.voidReason,
    required this.reissueCount,
    required this.paymentId,
    required this.amount,
    required this.currency,
    required this.paidAt,
    required this.method,
    required this.reference,
    required this.description,
    required this.receivedBy,
    required this.payerName,
    required this.payerId,
    required this.payerPhone,
    required this.choirName,
    required this.parish,
    required this.diocese,
    required this.country,
    required this.logoUrl,
    required this.contactPhone,
    required this.contactEmail,
    required this.items,
    required this.unallocated,
  });

  factory ReceiptData.fromJson(Map<String, dynamic> j) => ReceiptData(
    receiptNo: '${j['receipt_no'] ?? ''}',
    verifyCode: '${j['verify_code'] ?? ''}',
    isChoir: j['kind'] == 'choir',
    voided: j['status'] == 'void',
    voidReason: '${j['void_reason'] ?? ''}',
    reissueCount: ((j['reissue_count'] ?? 0) as num).toInt(),
    paymentId: '${j['payment_id'] ?? ''}',
    amount: ((j['amount'] ?? 0) as num).toDouble(),
    currency: '${j['currency'] ?? ''}',
    paidAt: DateTime.tryParse('${j['paid_at'] ?? ''}')?.toLocal(),
    method: '${j['method'] ?? ''}',
    reference: '${j['reference'] ?? ''}',
    description: '${j['description'] ?? ''}',
    receivedBy: '${j['received_by'] ?? ''}',
    payerName: '${j['payer_name'] ?? ''}',
    payerId: '${j['payer_id'] ?? ''}',
    payerPhone: '${j['payer_phone'] ?? ''}',
    choirName: '${j['choir_name'] ?? ''}',
    parish: '${j['parish'] ?? ''}',
    diocese: '${j['diocese'] ?? ''}',
    country: '${j['country'] ?? ''}',
    logoUrl: '${j['logo_url'] ?? ''}',
    contactPhone: '${j['contact_phone'] ?? ''}',
    contactEmail: '${j['contact_email'] ?? ''}',
    items: [
      for (final i in (j['items'] as List? ?? const []))
        ReceiptItem.fromJson(Map<String, dynamic>.from(i as Map)),
    ],
    unallocated: ((j['unallocated'] ?? 0) as num).toDouble(),
  );

  final String receiptNo;
  final String verifyCode;
  final bool isChoir;
  final bool voided;
  final String voidReason;
  final int reissueCount;
  final String paymentId;
  final double amount;
  final String currency;
  final DateTime? paidAt;
  final String method;
  final String reference;
  final String description;
  final String receivedBy;
  final String payerName;
  final String payerId;
  final String payerPhone;
  final String choirName;
  final String parish;
  final String diocese;
  final String country;
  final String logoUrl;
  final String contactPhone;
  final String contactEmail;
  final List<ReceiptItem> items;

  /// Money from this payment that counted towards nothing.
  final double unallocated;

  /// The place line under the choir's name: parish and diocese.
  String get place =>
      [parish, diocese].where((p) => p.trim().isNotEmpty).join(' · ');
}
