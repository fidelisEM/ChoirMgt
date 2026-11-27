import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/language_controller.dart';
import '../../models/receipt_model.dart';
import '../../services/export_service.dart';
import '../../services/receipt_pdf.dart';
import '../../services/receipt_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/certificate_verify.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import 'reason_dialog.dart';

/// Opens the receipt of a payment. Kept under its old name so every place that
/// offers a receipt uses the same official one.
Future<void> saveReceipt(
  BuildContext context, {
  required String paymentId,
  required bool isChoir,
  Map<String, String> memberNames = const {},
}) => showReceiptSheet(context, paymentId: paymentId, isChoir: isChoir);

/// Issues the official receipt for a confirmed payment (or finds the one
/// already issued) and offers to download, print or share it. A payment that
/// is not confirmed gets no receipt. Managers can also reissue or void one,
/// each with a reason that is recorded.
Future<void> showReceiptSheet(
  BuildContext context, {
  required String paymentId,
  required bool isChoir,
}) async {
  final service = ReceiptService();
  var canManage = true;
  var result = await service.issue(paymentId, isChoir: isChoir);
  if (result.data == null) {
    // Not allowed to issue (a payer asking for their own), or not confirmed.
    final existing = await service.get(paymentId, isChoir: isChoir);
    if (existing.data != null) {
      canManage = false;
      result = existing;
    }
  }
  if (!context.mounted) return;
  final data = result.data;
  if (data == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.error,
        content: Text(result.error ?? context.tr('rcFailed')),
      ),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ReceiptSheet(
      initial: data,
      paymentId: paymentId,
      isChoir: isChoir,
      canManage: canManage,
    ),
  );
}

class _ReceiptSheet extends StatefulWidget {
  const _ReceiptSheet({
    required this.initial,
    required this.paymentId,
    required this.isChoir,
    required this.canManage,
  });

  final ReceiptData initial;
  final String paymentId;
  final bool isChoir;
  final bool canManage;

  @override
  State<_ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends State<_ReceiptSheet> {
  final _service = ReceiptService();
  late ReceiptData _data = widget.initial;
  ReceiptFormat _format = ReceiptFormat.a5;
  bool _busy = false;

  ReceiptLabels _labels(BuildContext context) {
    final swahili =
        context.read<LanguageController>().locale.languageCode == 'sw';
    return ReceiptLabels(
      title: context.tr('rcTitle'),
      number: context.tr('rcNumber'),
      dateTime: context.tr('rcDateTime'),
      paid: context.tr('rcPaid'),
      void_: context.tr('rcVoid'),
      receivedFrom: context.tr('rcReceivedFrom'),
      memberId: context.tr('memberIdLabel'),
      choir: context.tr('choirLabel'),
      phone: context.tr('rcPhone'),
      description: context.tr('description'),
      amount: context.tr('amount'),
      totalReceived: context.tr('rcTotalReceived'),
      method: context.tr('ctMethod'),
      reference: context.tr('ctReference'),
      receivedBy: context.tr('rcReceivedBy'),
      inWords: context.tr('rcInWords'),
      notCounted: context.tr('rcNotCounted'),
      treasurer: context.tr('rcTreasurer'),
      signature: context.tr('rcSignature'),
      stamp: context.tr('rcStamp'),
      thanks: context.tr('rcThanks'),
      verifyHow: context.tr('rcVerifyHow'),
      scanToVerify: context.tr('rcScanToVerify'),
      computerGenerated: context.tr('rcComputerGenerated'),
      reissued: context.tr('rcReissued'),
      countsAs: context.tr('rcCountsAs'),
      swahili: swahili,
      methodName: (m) => switch (m) {
        'cash' => context.tr('payCash'),
        'bankTransfer' => context.tr('payBankTransfer'),
        'mobilePayment' => context.tr('payMobilePayment'),
        '' => '',
        _ => context.tr('payOther'),
      },
    );
  }

  Future<Uint8List?> _logo() async {
    if (_data.logoUrl.isEmpty) return null;
    try {
      final r = await http.get(Uri.parse(_data.logoUrl));
      return r.statusCode == 200 ? r.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> _pdf() async => buildReceiptPdf(
    data: _data,
    labels: _labels(context),
    logo: await _logo(),
    verifyUrl: receiptVerifyUrl(_data.verifyCode),
    format: _format,
    assets: await ReceiptService().assets(
      widget.paymentId,
      isChoir: widget.isChoir,
    ),
  );

  void _say(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error ? AppColors.error : AppColors.success,
        content: Text(message),
      ),
    );
  }

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final bytes = await _pdf();
      final saved = await ExportService().saveBytes(
        bytes,
        'receipt_${_data.receiptNo}.pdf',
      );
      if (mounted) {
        _say(
          saved == null ? context.tr('rcFailed') : context.tr('rcSaved'),
          error: saved == null,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _print() async {
    setState(() => _busy = true);
    try {
      final bytes = await _pdf();
      await Printing.layoutPdf(
        name: 'receipt_${_data.receiptNo}',
        onLayout: (_) async => bytes,
      );
    } catch (_) {
      if (mounted) _say(context.tr('rcPrintFailed'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// WhatsApp carries text, not a file, so the message has the receipt's
  /// number, amount and its verification link; the PDF can be attached from
  /// the downloaded copy.
  Future<void> _whatsApp() async {
    final url = receiptVerifyUrl(_data.verifyCode);
    final text = [
      '${_data.choirName}',
      '${context.tr('rcTitle')}: ${_data.receiptNo}',
      '${context.tr('rcTotalReceived')}: ${formatMoney(_data.amount, _data.currency)}',
      '${context.tr('rcReceivedFrom')}: ${_data.payerName}',
      if (url != null) '${context.tr('rcVerifyHow')} $url',
    ].join('\n');
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) _say(context.tr('rcFailed'), error: true);
  }

  Future<void> _reissue() async {
    final reason = await askReason(
      context,
      title: context.tr('rcReissueTitle'),
      message: context.tr('rcReissueBody'),
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    final r = await _service.reissue(
      widget.paymentId,
      isChoir: widget.isChoir,
      reason: reason,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r.data != null) _data = r.data!;
    });
    _say(r.error ?? context.tr('rcReissueDone'), error: r.error != null);
  }

  Future<void> _void() async {
    final reason = await askReason(
      context,
      title: context.tr('rcVoidTitle'),
      message: context.tr('rcVoidBody'),
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    final error = await _service.voidReceipt(
      widget.paymentId,
      isChoir: widget.isChoir,
      reason: reason,
    );
    if (!mounted) return;
    if (error == null) {
      final r = await _service.get(widget.paymentId, isChoir: widget.isChoir);
      if (r.data != null) _data = r.data!;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _say(error ?? context.tr('rcVoided'), error: error != null);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final when = d.paidAt == null
        ? ''
        : DateFormat('d MMM y, HH:mm').format(d.paidAt!);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long, color: Sky.deep),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    d.receiptNo,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Sky.ink,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (d.voided ? AppColors.error : AppColors.success)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    d.voided ? context.tr('rcVoid') : context.tr('rcPaid'),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: d.voided ? AppColors.error : AppColors.success,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${formatMoney(d.amount, d.currency)} · ${d.payerName} · $when',
            ),
            if (d.reissueCount > 0)
              Text(
                '${context.tr('rcReissued')} ${d.reissueCount}',
                style: const TextStyle(fontSize: 12, color: Sky.mute),
              ),
            if (d.voided && d.voidReason.isNotEmpty)
              Text(
                d.voidReason,
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            const SizedBox(height: 14),
            DropdownButtonFormField<ReceiptFormat>(
              initialValue: _format,
              decoration: InputDecoration(
                labelText: context.tr('rcPaper'),
                border: const OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem(
                  value: ReceiptFormat.a5,
                  child: Text(context.tr('rcPaperA5')),
                ),
                DropdownMenuItem(
                  value: ReceiptFormat.a4,
                  child: Text(context.tr('rcPaperA4')),
                ),
                DropdownMenuItem(
                  value: ReceiptFormat.thermal,
                  child: Text(context.tr('rcPaperThermal')),
                ),
              ],
              onChanged: (v) => setState(() => _format = v ?? _format),
            ),
            const SizedBox(height: 14),
            if (_busy)
              const Center(child: CircularProgressIndicator(color: Sky.strong))
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SkyButton(
                    label: context.tr('rcDownload'),
                    icon: Icons.download,
                    onPressed: _download,
                  ),
                  OutlinedButton.icon(
                    onPressed: _print,
                    icon: const Icon(Icons.print),
                    label: Text(context.tr('rcPrint')),
                  ),
                  OutlinedButton.icon(
                    onPressed: _whatsApp,
                    icon: const Icon(Icons.share),
                    label: Text(context.tr('rcWhatsApp')),
                  ),
                ],
              ),
            if (widget.canManage && !d.voided) ...[
              const Divider(height: 28),
              Wrap(
                spacing: 10,
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : _reissue,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr('rcReissue')),
                  ),
                  TextButton.icon(
                    onPressed: _busy ? null : _void,
                    icon: const Icon(Icons.block, color: AppColors.error),
                    label: Text(
                      context.tr('rcVoidIt'),
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
