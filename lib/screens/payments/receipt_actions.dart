import 'package:flutter/material.dart';

import '../../services/contribution_service.dart';
import '../../services/export_service.dart';
import '../../services/receipt_pdf.dart';
import '../../utils/allocation_rules.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';

/// Builds and saves a receipt for a payment: a member's, or a choir's. Shows a
/// message when it could not be made.
Future<void> saveReceipt(
  BuildContext context, {
  required String paymentId,
  required bool isChoir,
  Map<String, String> memberNames = const {},
}) async {
  final service = ContributionService();
  final labels = ReceiptLabels(
    title: context.tr('rcTitle'),
    number: context.tr('rcNumber'),
    date: context.tr('date'),
    receivedFrom: context.tr('rcReceivedFrom'),
    choir: context.tr('choirLabel'),
    amount: context.tr('amount'),
    method: context.tr('ctMethod'),
    reference: context.tr('ctReference'),
    description: context.tr('description'),
    receivedBy: context.tr('rcReceivedBy'),
    countedTowards: context.tr('rcCountedTowards'),
    notCounted: context.tr('rcNotCounted'),
    reversed: context.tr('rcReversed'),
    thanks: context.tr('rcThanks'),
  );
  final failed = context.tr('rcFailed');
  final saved = context.tr('rcSaved');
  try {
    final row = isChoir
        ? await service.choirPaymentForReceipt(paymentId)
        : await service.memberPaymentForReceipt(paymentId);
    if (row == null) {
      Helpers.showErrorSnackbar(failed);
      return;
    }
    final counts = await service.receiptCounts(paymentId, isChoir: isChoir);
    final amount = ((row['amount'] ?? 0) as num).toDouble();
    final used = counts.fold<double>(0, (s, c) => s + c.paymentUsed);
    final date =
        DateTime.tryParse(
          '${isChoir ? row['paid_on'] : row['payment_date']}',
        )?.toLocal() ??
        DateTime.now();
    final choirName = '${(row['choirs'] as Map?)?['name'] ?? ''}';
    final member = (row['choir_members'] as Map?) ?? {};
    final payer = isChoir
        ? choirName
        : '${(member['users'] as Map?)?['full_name'] ?? member['registration_number'] ?? ''}';
    final reversed = isChoir
        ? row['status'] == 'voided'
        : row['status'] == 'refunded';
    final bytes = await buildReceiptPdf(
      labels: labels,
      paymentId: paymentId,
      date: date,
      payer: payer,
      choirName: choirName,
      amount: amount,
      currency: '${row['currency'] ?? 'TZS'}',
      method: '${row['method'] ?? ''}',
      reference: '${row['reference'] ?? ''}',
      description: '${row['description'] ?? ''}',
      receivedBy: '${row['received_by'] ?? ''}',
      counts: [for (final c in counts) c.line],
      unallocated: reversed ? 0 : (amount - used < 0 ? 0 : amount - used),
      reversed: reversed,
      reversalReason: '${row['reversal_reason'] ?? ''}',
    );
    final file = await ExportService().saveBytes(
      bytes,
      'receipt_${receiptNumber(paymentId, date)}.pdf',
    );
    if (file == null) {
      Helpers.showErrorSnackbar(failed);
    } else {
      Helpers.showSuccessSnackbar(saved);
    }
  } catch (_) {
    Helpers.showErrorSnackbar(failed);
  }
}
