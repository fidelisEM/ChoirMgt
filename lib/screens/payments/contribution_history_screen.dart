import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_model.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/allocation_rules.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import 'allocate_payment_dialog.dart';
import 'reason_dialog.dart';
import 'receipt_actions.dart';

/// Every payment that counted towards one contribution, with a receipt for
/// each. For payment managers it is also where a payment is reversed, corrected
/// or moved to another contribution, and where a payment waiting for review is
/// allocated or marked reviewed. Each of those needs a reason, which goes into
/// the audit trail.
class ContributionHistoryScreen extends StatefulWidget {
  const ContributionHistoryScreen({
    super.key,
    required this.contribution,
    required this.names,
    required this.canManage,
  });

  final Contribution contribution;
  final Map<String, String> names;
  final bool canManage;

  @override
  State<ContributionHistoryScreen> createState() =>
      _ContributionHistoryScreenState();
}

class _ContributionHistoryScreenState extends State<ContributionHistoryScreen> {
  final _service = ContributionService();
  List<PaymentHistoryLine>? _lines;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final lines = await _service.historyFor(widget.contribution, widget.names);
    if (mounted) setState(() => _lines = lines);
  }

  void _toast(String? error, String okKey) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error == null ? AppColors.success : AppColors.error,
        content: Text(error ?? context.tr(okKey)),
      ),
    );
    if (error == null) {
      _changed = true;
      _load();
    }
  }

  Future<void> _reverse(PaymentHistoryLine l) async {
    final reason = await askReason(
      context,
      title: context.tr('histReverseTitle'),
      message: context.tr('histReverseBody'),
    );
    if (reason == null || !mounted) return;
    final error = l.isChoir
        ? await _service.voidChoirPayment(l.paymentId, reason)
        : await _service.reversePayment(l.paymentId, reason);
    if (mounted) _toast(error, 'histReversed');
  }

  Future<void> _remove(PaymentHistoryLine l) async {
    final reason = await askReason(
      context,
      title: context.tr('histRemoveTitle'),
      message: context.tr('histRemoveBody'),
    );
    if (reason == null || !mounted) return;
    final error = l.isChoir
        ? await _service.unallocateChoirPayment(l.allocationId!, reason)
        : await _service.removeAllocation(l.allocationId!, reason);
    if (mounted) _toast(error, 'histRemoved');
  }

  Future<void> _correct(PaymentHistoryLine l) async {
    final amount = TextEditingController(
      text: l.paymentAmount.round().toString(),
    );
    final reference = TextEditingController(text: l.reference);
    final reason = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(context.tr('histCorrectTitle')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '${context.tr('amount')} (${l.paymentCurrency})',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reference,
                decoration: InputDecoration(
                  labelText: context.tr('ctReference'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reason,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: context.tr('reasonLabel'),
                  errorText: error,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(context.tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                final v = double.tryParse(amount.text.trim());
                if (v == null || v <= 0) {
                  return setLocal(() => error = context.tr('ctEnterAmount'));
                }
                if (reason.text.trim().isEmpty) {
                  return setLocal(() => error = context.tr('reasonRequired'));
                }
                Navigator.pop(dialog, true);
              },
              child: Text(context.tr('save')),
            ),
          ],
        ),
      ),
    );
    final newAmount = double.tryParse(amount.text.trim());
    final newRef = reference.text.trim();
    final why = reason.text.trim();
    amount.dispose();
    reference.dispose();
    reason.dispose();
    if (ok != true || newAmount == null || !mounted) return;
    final err = l.isChoir
        ? await _service.correctChoirPayment(
            paymentId: l.paymentId,
            amount: newAmount,
            reference: newRef,
            reason: why,
          )
        : await _service.correctPayment(
            paymentId: l.paymentId,
            amount: newAmount,
            reference: newRef,
            reason: why,
          );
    if (mounted) _toast(err, 'histCorrected');
  }

  /// Moves some of what a payment counted here to another contribution of the
  /// same member (or choir). Different currencies are never converted for
  /// them: both amounts are entered.
  Future<void> _move(PaymentHistoryLine l) async {
    final owed = l.isChoir
        ? [
            for (final b
                in await _service.choirOwes(l.payerId) ??
                    <ChoirContributionBalance>[])
              if (b.active &&
                  b.outstanding > 0 &&
                  b.assignmentId != l.assignmentId)
                (b.assignmentId, b.title, b.outstanding, b.currency),
          ]
        : [
            for (final b
                in await _service.memberBalances(l.payerId) ??
                    <ContributionBalance>[])
              if (b.active &&
                  b.outstanding > 0 &&
                  b.assignmentId != l.assignmentId)
                (b.assignmentId, b.title, b.outstanding, b.currency),
          ];
    if (!mounted) return;
    if (owed.isEmpty) {
      _toast(context.tr('histNothingToMoveTo'), '');
      return;
    }
    var target = owed.first;
    final use = TextEditingController(text: l.counted.round().toString());
    final count = TextEditingController(text: l.counted.round().toString());
    final reason = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) {
          final same = target.$4 == l.paymentCurrency;
          return AlertDialog(
            title: Text(context.tr('histMoveTitle')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<(String, String, double, String)>(
                    initialValue: target,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.tr('ctContribution'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      for (final o in owed)
                        DropdownMenuItem(
                          value: o,
                          child: Text(
                            '${o.$2} · ${formatMoney(o.$3, o.$4)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (o) => setLocal(() => target = o ?? target),
                  ),
                  const SizedBox(height: 12),
                  if (!same) ...[
                    Text(
                      context.tr('ctDifferentCurrencies'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: use,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText:
                            '${context.tr('ctPaymentUsed')} (${l.paymentCurrency})',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: count,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText:
                          '${context.tr(same ? 'ctAmountToAllocate' : 'ctCountsAs')} (${target.$4})',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reason,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: context.tr('reasonLabel'),
                      errorText: error,
                      border: const OutlineInputBorder(),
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
                  final c = double.tryParse(count.text.trim());
                  final u = same ? c : double.tryParse(use.text.trim());
                  if (c == null || c <= 0 || u == null || u <= 0) {
                    return setLocal(() => error = context.tr('ctEnterAmount'));
                  }
                  if (c > target.$3 + 0.001) {
                    return setLocal(() => error = context.tr('ctTooMuch'));
                  }
                  if (reason.text.trim().isEmpty) {
                    return setLocal(() => error = context.tr('reasonRequired'));
                  }
                  Navigator.pop(dialog, true);
                },
                child: Text(context.tr('save')),
              ),
            ],
          );
        },
      ),
    );
    final c = double.tryParse(count.text.trim());
    final same = target.$4 == l.paymentCurrency;
    final u = same ? c : double.tryParse(use.text.trim());
    final why = reason.text.trim();
    use.dispose();
    count.dispose();
    reason.dispose();
    if (ok != true || c == null || u == null || !mounted) return;
    final err = l.isChoir
        ? await _service.reallocateChoirPayment(
            allocationId: l.allocationId!,
            toAssignment: target.$1,
            amount: c,
            paymentAmount: u,
            reason: why,
          )
        : await _service.reallocate(
            allocationId: l.allocationId!,
            toAssignment: target.$1,
            amount: c,
            paymentAmount: u,
            reason: why,
          );
    if (mounted) _toast(err, 'histMoved');
  }

  Future<void> _allocateUnallocated(PaymentHistoryLine l) async {
    final p = PaymentWithRoom(
      id: l.paymentId,
      amount: l.paymentAmount,
      remaining: l.unallocated,
      currency: l.paymentCurrency,
      date: l.date,
      description: '',
    );
    final done = await showAllocateDialog(
      context,
      payment: p,
      memberId: l.isChoir ? null : l.payerId,
      choirIdForPayment: l.isChoir ? l.payerId : null,
    );
    if (done && mounted) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _markReviewed(PaymentHistoryLine l) async {
    final note = await askReason(
      context,
      title: context.tr('histReviewTitle'),
      message: context.tr('histReviewBody'),
    );
    if (note == null || !mounted) return;
    final error = l.isChoir
        ? await _service.resolveChoirReview(l.paymentId, note)
        : await _service.resolveReview(l.paymentId, note);
    if (mounted) _toast(error, 'histReviewed');
  }

  @override
  Widget build(BuildContext context) {
    final lines = _lines;
    final fmt = DateFormat('d MMM y');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: Sky.bg,
        appBar: AppBar(
          title: Text(
            '${context.tr('ctPaymentHistory')}: ${widget.contribution.title}',
            overflow: TextOverflow.ellipsis,
          ),
          backgroundColor: Sky.strong,
          foregroundColor: Colors.white,
        ),
        body: PageColumn(
          child: lines == null
              ? const Center(
                  child: CircularProgressIndicator(color: Sky.strong),
                )
              : lines.isEmpty
              ? Center(child: Text(context.tr('histNone')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final l in lines)
                        SkyCard(
                          accent: l.reversed
                              ? AppColors.error
                              : l.unallocated > 0
                              ? AppColors.warning
                              : Sky.main,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    l.isChoir ? Icons.groups : Icons.person,
                                    size: 18,
                                    color: Sky.deep,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      l.payer,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: Sky.ink,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    formatMoney(l.counted, l.countedCurrency),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: l.reversed
                                          ? AppColors.error
                                          : Sky.deep,
                                      decoration: l.reversed
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  _menu(l),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  '${context.tr('histPaid')} ${formatMoney(l.paymentAmount, l.paymentCurrency)}',
                                  if (l.date != null) fmt.format(l.date!),
                                  if (l.method.isNotEmpty)
                                    context.tr('ctMethod_${l.method}'),
                                  if (l.reference.isNotEmpty) l.reference,
                                  '${context.tr('rcNumber')} ${receiptNumber(l.paymentId, l.date ?? DateTime.now())}',
                                ].join(' · '),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Sky.mute,
                                ),
                              ),
                              if (l.reversed)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '${context.tr('rcReversed')}${l.reversalReason.isEmpty ? '' : ': ${l.reversalReason}'}',
                                    style: const TextStyle(
                                      color: AppColors.error,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              if (l.unallocated > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '${context.tr('histUnallocated')}: ${formatMoney(l.unallocated, l.paymentCurrency)}',
                                    style: const TextStyle(
                                      color: Color(0xFFB45309),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _menu(PaymentHistoryLine l) {
    return PopupMenuButton<String>(
      onSelected: (v) {
        switch (v) {
          case 'receipt':
            saveReceipt(
              context,
              paymentId: l.paymentId,
              isChoir: l.isChoir,
              memberNames: widget.names,
            );
          case 'reverse':
            _reverse(l);
          case 'correct':
            _correct(l);
          case 'move':
            _move(l);
          case 'remove':
            _remove(l);
          case 'allocate':
            _allocateUnallocated(l);
          case 'reviewed':
            _markReviewed(l);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'receipt', child: Text(context.tr('histReceipt'))),
        if (widget.canManage && !l.reversed) ...[
          if (l.allocationId != null)
            PopupMenuItem(value: 'move', child: Text(context.tr('histMove'))),
          if (l.allocationId != null)
            PopupMenuItem(
              value: 'remove',
              child: Text(context.tr('histRemove')),
            ),
          PopupMenuItem(
            value: 'correct',
            child: Text(context.tr('histCorrect')),
          ),
          PopupMenuItem(
            value: 'reverse',
            child: Text(context.tr('histReverse')),
          ),
          if (l.unallocated > 0) ...[
            PopupMenuItem(
              value: 'allocate',
              child: Text(context.tr('ctAllocatePayment')),
            ),
            PopupMenuItem(
              value: 'reviewed',
              child: Text(context.tr('histMarkReviewed')),
            ),
          ],
        ],
      ],
    );
  }
}
