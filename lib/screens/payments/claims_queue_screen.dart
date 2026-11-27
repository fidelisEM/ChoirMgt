import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/choir_payment_claim_model.dart';
import '../../models/payment_claim_model.dart';
import '../../services/claim_service.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/claim_rules.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import 'statement_match_screen.dart';

/// Payments members say they made, waiting for the treasurer. Confirming
/// records an ordinary payment, counts it towards the contribution the member
/// named, and issues the receipt; rejecting needs a reason the member is told.
class ClaimsQueueScreen extends StatefulWidget {
  const ClaimsQueueScreen({super.key});

  @override
  State<ClaimsQueueScreen> createState() => _ClaimsQueueScreenState();
}

class _ClaimsQueueScreenState extends State<ClaimsQueueScreen> {
  final _service = ClaimService();
  List<PaymentClaim> _claims = [];
  List<ChoirPaymentClaim> _choirClaims = [];
  Map<String, String> _names = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final claims = await _service.waiting();
    final choirClaims = await _service.waitingChoir();
    final names = await ContributionService().userNames([
      for (final c in claims) c.userId,
    ]);
    if (!mounted) return;
    setState(() {
      _claims = claims;
      _choirClaims = choirClaims;
      _names = names;
      _loading = false;
    });
  }

  void _say(String? error, String okKey) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error == null ? AppColors.success : AppColors.error,
        content: Text(error ?? context.tr(okKey)),
      ),
    );
  }

  /// Asks how much was actually received and, if it differs from what was
  /// reported, why. Returns null when cancelled.
  Future<({double amount, String note})?> _confirmDialog({
    required double reported,
    required String currency,
  }) async {
    final amount = TextEditingController(text: _plain(reported));
    final note = TextEditingController();
    String? problem;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(context.tr('clConfirmTitle')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('clConfirmBody')),
                const SizedBox(height: 12),
                TextField(
                  controller: amount,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: '${context.tr('clAmountReceived')} ($currency)',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: note,
                  decoration: InputDecoration(
                    labelText: context.tr('clNoteIfDifferent'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (problem != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      problem!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(context.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                final v = double.tryParse(
                  amount.text.trim().replaceAll(',', ''),
                );
                if (v == null || v <= 0) {
                  setLocal(() => problem = context.tr('clErrAmount'));
                } else if (needsNoteForAmount(
                      reported: reported,
                      confirmed: v,
                    ) &&
                    note.text.trim().isEmpty) {
                  setLocal(() => problem = context.tr('clNeedNote'));
                } else {
                  Navigator.pop(dialog, true);
                }
              },
              child: Text(context.tr('clConfirm')),
            ),
          ],
        ),
      ),
    );
    final value = double.tryParse(amount.text.trim().replaceAll(',', ''));
    final text = note.text.trim();
    amount.dispose();
    note.dispose();
    if (ok != true || value == null) return null;
    return (amount: value, note: text);
  }

  /// Asks for the reason a report is rejected. Returns null when cancelled.
  Future<String?> _rejectDialog() async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.tr('clRejectTitle')),
        content: TextField(
          controller: note,
          autofocus: true,
          decoration: InputDecoration(
            labelText: context.tr('clRejectReason'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.tr('clReject')),
          ),
        ],
      ),
    );
    final reason = note.text.trim();
    note.dispose();
    return ok == true && reason.isNotEmpty ? reason : null;
  }

  Future<void> _confirm(PaymentClaim c) async {
    final r = await _confirmDialog(reported: c.amount, currency: c.currency);
    if (r == null || !mounted) return;
    final error = await _service.decide(
      claimId: c.id,
      confirm: true,
      amount: r.amount,
      note: r.note.isEmpty ? null : r.note,
    );
    if (!mounted) return;
    _say(error, 'clConfirmed');
    if (error == null) await _load();
  }

  Future<void> _reject(PaymentClaim c) async {
    final reason = await _rejectDialog();
    if (reason == null || !mounted) return;
    final error = await _service.decide(
      claimId: c.id,
      confirm: false,
      note: reason,
    );
    if (!mounted) return;
    _say(error, 'clRejected');
    if (error == null) await _load();
  }

  Future<void> _confirmChoir(ChoirPaymentClaim c) async {
    final r = await _confirmDialog(reported: c.amount, currency: c.currency);
    if (r == null || !mounted) return;
    final error = await _service.decideChoir(
      claimId: c.id,
      confirm: true,
      amount: r.amount,
      note: r.note.isEmpty ? null : r.note,
    );
    if (!mounted) return;
    _say(error, 'clConfirmed');
    if (error == null) await _load();
  }

  Future<void> _rejectChoir(ChoirPaymentClaim c) async {
    final reason = await _rejectDialog();
    if (reason == null || !mounted) return;
    final error = await _service.decideChoir(
      claimId: c.id,
      confirm: false,
      note: reason,
    );
    if (!mounted) return;
    _say(error, 'clRejected');
    if (error == null) await _load();
  }

  Future<void> _openChoirProof(ChoirPaymentClaim c) async {
    final url = await _service.proofUrl(c.proofPath);
    if (url != null) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openProof(PaymentClaim c) async {
    final url = await _service.proofUrl(c.proofPath);
    if (url != null) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  String _plain(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toString();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('clQueue')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: context.tr('smTitle'),
            icon: const Icon(Icons.fact_check_outlined),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StatementMatchScreen(),
                ),
              );
              await _load();
            },
          ),
        ],
      ),
      body: PageColumn(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_claims.isEmpty && _choirClaims.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(child: Text(context.tr('clQueueEmpty'))),
                      ),
                    for (final c in _claims)
                      SkyCard(
                        accent: AppColors.warning,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _names[c.userId]?.isNotEmpty == true
                                        ? _names[c.userId]!
                                        : context.tr('ysMember'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Sky.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  formatMoney(c.amount, c.currency),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              [
                                c.choirName,
                                DateFormat('d MMM y').format(c.paidOn),
                                context.tr('ctMethod_${c.method}'),
                                if (c.reference.isNotEmpty) '#${c.reference}',
                              ].where((x) => x.isNotEmpty).join(' · '),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Sky.mute,
                              ),
                            ),
                            if (c.assignmentId.isNotEmpty)
                              Text(
                                context.tr('clNamedContribution'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Sky.mute,
                                ),
                              ),
                            if (c.note.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(c.note),
                              ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                SkyButton(
                                  icon: Icons.check,
                                  label: context.tr('clConfirm'),
                                  onPressed: () => _confirm(c),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _reject(c),
                                  icon: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: AppColors.error,
                                  ),
                                  label: Text(
                                    context.tr('clReject'),
                                    style: const TextStyle(
                                      color: AppColors.error,
                                    ),
                                  ),
                                ),
                                if (c.proofPath.isNotEmpty)
                                  TextButton.icon(
                                    onPressed: () => _openProof(c),
                                    icon: const Icon(
                                      Icons.image_outlined,
                                      size: 18,
                                    ),
                                    label: Text(context.tr('clSeeProof')),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    if (_choirClaims.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 14, bottom: 6),
                        child: Text(
                          context.tr('ccQueueHeading'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Sky.ink,
                          ),
                        ),
                      ),
                    for (final c in _choirClaims)
                      SkyCard(
                        accent: AppColors.warning,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.groups_2_outlined,
                                  color: Sky.deep,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    c.choirName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Sky.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  formatMoney(c.amount, c.currency),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              [
                                c.contributionTitle,
                                DateFormat('d MMM y').format(c.paidOn),
                                context.tr('ctMethod_${c.method}'),
                                if (c.reference.isNotEmpty) '#${c.reference}',
                              ].where((x) => x.isNotEmpty).join(' · '),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Sky.mute,
                              ),
                            ),
                            if (c.note.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(c.note),
                              ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                SkyButton(
                                  icon: Icons.check,
                                  label: context.tr('clConfirm'),
                                  onPressed: () => _confirmChoir(c),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _rejectChoir(c),
                                  icon: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: AppColors.error,
                                  ),
                                  label: Text(
                                    context.tr('clReject'),
                                    style: const TextStyle(
                                      color: AppColors.error,
                                    ),
                                  ),
                                ),
                                if (c.proofPath.isNotEmpty)
                                  TextButton.icon(
                                    onPressed: () => _openChoirProof(c),
                                    icon: const Icon(
                                      Icons.image_outlined,
                                      size: 18,
                                    ),
                                    label: Text(context.tr('clSeeProof')),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}
