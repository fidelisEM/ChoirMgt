import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_model.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/allocation_rules.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';

/// Counts part or all of a payment towards a contribution. Nothing is counted
/// unless a treasurer does it here (or a payment was recorded for that
/// contribution).
///
/// It works for a member's payment and for a choir's payment alike, which stay
/// separate kinds of transaction. Give it the obligation to choose a payment
/// for, or the payment to choose an obligation for:
///  - a member's obligation: [memberId] and [balance]; or [memberId] and
///    [payment];
///  - a choir's obligation: [choirBalance]; or [payment] with
///    [choirIdForPayment].
///
/// When the payment and the contribution use different currencies nothing is
/// converted automatically: the person says how much of the payment is used
/// and what it counts as. Returns true when something was allocated.
Future<bool> showAllocateDialog(
  BuildContext context, {
  String? memberId,
  ContributionBalance? balance,
  ChoirContributionBalance? choirBalance,
  PaymentWithRoom? payment,
  String? choirIdForPayment,
}) async {
  assert(balance != null || choirBalance != null || payment != null);
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => _AllocateDialog(
      memberId: memberId,
      balance: balance,
      choirBalance: choirBalance,
      payment: payment,
      choirIdForPayment: choirIdForPayment,
    ),
  );
  return done == true;
}

/// What a payment can be counted towards.
class _Target {
  const _Target({
    required this.assignmentId,
    required this.title,
    required this.outstanding,
    required this.currency,
  });

  final String assignmentId;
  final String title;
  final double outstanding;
  final String currency;
}

class _AllocateDialog extends StatefulWidget {
  const _AllocateDialog({
    this.memberId,
    this.balance,
    this.choirBalance,
    this.payment,
    this.choirIdForPayment,
  });

  final String? memberId;
  final ContributionBalance? balance;
  final ChoirContributionBalance? choirBalance;
  final PaymentWithRoom? payment;
  final String? choirIdForPayment;

  @override
  State<_AllocateDialog> createState() => _AllocateDialogState();
}

class _AllocateDialogState extends State<_AllocateDialog> {
  final _service = ContributionService();
  final _count = TextEditingController();
  final _use = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;

  List<PaymentWithRoom> _payments = [];
  List<_Target> _targets = [];
  PaymentWithRoom? _payment;
  _Target? _target;

  bool get _isChoir =>
      widget.choirBalance != null || widget.choirIdForPayment != null;

  bool get _sameCurrency =>
      _payment != null &&
      _target != null &&
      _payment!.currency == _target!.currency;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _count.dispose();
    _use.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.balance != null || widget.choirBalance != null) {
      final b = widget.balance;
      final cb = widget.choirBalance;
      _target = b != null
          ? _Target(
              assignmentId: b.assignmentId,
              title: b.title,
              outstanding: b.outstanding,
              currency: b.currency,
            )
          : _Target(
              assignmentId: cb!.assignmentId,
              title: cb.title,
              outstanding: cb.outstanding,
              currency: cb.currency,
            );
      _payments = _isChoir
          ? await _service.choirPaymentsWithRoom(cb!.choirId)
          : await _service.paymentsWithRoom(widget.memberId!);
      _payment = _payments.isEmpty ? null : _payments.first;
    } else {
      _payment = widget.payment;
      if (_isChoir) {
        final owed = await _service.choirOwes(widget.choirIdForPayment!);
        _targets = [
          for (final b in owed ?? <ChoirContributionBalance>[])
            if (b.active && b.outstanding > 0)
              _Target(
                assignmentId: b.assignmentId,
                title: b.title,
                outstanding: b.outstanding,
                currency: b.currency,
              ),
        ];
      } else {
        final owed = await _service.memberBalances(widget.memberId!);
        _targets = [
          for (final b in owed ?? <ContributionBalance>[])
            if (b.active && b.outstanding > 0)
              _Target(
                assignmentId: b.assignmentId,
                title: b.title,
                outstanding: b.outstanding,
                currency: b.currency,
              ),
        ];
      }
      _target = _targets.isEmpty ? null : _targets.first;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    _suggest();
  }

  /// The most that makes sense when the currency is the same; with different
  /// currencies the whole payment is offered and the person says what it
  /// counts as, because nothing is converted for them.
  void _suggest() {
    final p = _payment;
    final t = _target;
    if (p == null || t == null) return;
    if (_sameCurrency) {
      final most = p.remaining < t.outstanding ? p.remaining : t.outstanding;
      _count.text = most > 0 ? most.round().toString() : '';
      _use.text = '';
    } else {
      _use.text = p.remaining.round().toString();
      _count.text = '';
    }
  }

  Future<void> _save() async {
    final p = _payment!;
    final t = _target!;
    final counts = double.tryParse(_count.text.trim().replaceAll(',', ''));
    final uses = _sameCurrency
        ? counts
        : double.tryParse(_use.text.trim().replaceAll(',', ''));
    final problem = checkAllocation(
      paymentUsed: uses ?? 0,
      paymentUnallocated: p.remaining,
      amount: counts ?? 0,
      outstanding: t.outstanding,
    );
    if (problem == 'amount') {
      return setState(() => _error = context.tr('ctEnterAmount'));
    }
    if (problem == 'payment') {
      return setState(() => _error = context.tr('ctPaymentHoldsLess'));
    }
    if (problem == 'owed') {
      return setState(() => _error = context.tr('ctTooMuch'));
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = _isChoir
        ? await _service.allocateChoirPayment(
            paymentId: p.id,
            assignmentId: t.assignmentId,
            amount: counts!,
            paymentAmount: uses!,
          )
        : await _service.allocate(
            paymentId: p.id,
            assignmentId: t.assignmentId,
            amount: counts!,
            paymentAmount: _sameCurrency ? null : uses,
          );
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  String _paymentLabel(PaymentWithRoom p) {
    final date = p.date == null
        ? ''
        : '${DateFormat('d MMM y').format(p.date!)} · ';
    return '$date${formatMoney(p.remaining, p.currency)} ${context.tr('ctLeft')}';
  }

  @override
  Widget build(BuildContext context) {
    final nothing = !_loading && (_payment == null || _target == null);
    final p = _payment;
    final t = _target;
    return AlertDialog(
      title: Text(context.tr('ctAllocatePayment')),
      content: SizedBox(
        width: 440,
        child: _loading
            ? const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              )
            : nothing
            ? Text(
                widget.balance != null || widget.choirBalance != null
                    ? context.tr('ctNoPaymentToAllocate')
                    : context.tr('ctNoOpenContribution'),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.balance != null ||
                        widget.choirBalance != null) ...[
                      Text(
                        '${t!.title}\n${context.tr('ctOutstanding')}: ${formatMoney(t.outstanding, t.currency)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<PaymentWithRoom>(
                        initialValue: _payment,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.tr('ctPayment'),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          for (final x in _payments)
                            DropdownMenuItem(
                              value: x,
                              child: Text(
                                _paymentLabel(x),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (x) => setState(() {
                          _payment = x;
                          _suggest();
                        }),
                      ),
                    ] else ...[
                      Text(
                        '${context.tr('ctPayment')}: ${_paymentLabel(p!)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<_Target>(
                        initialValue: _target,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.tr('ctContribution'),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          for (final x in _targets)
                            DropdownMenuItem(
                              value: x,
                              child: Text(
                                '${x.title} · ${formatMoney(x.outstanding, x.currency)}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (x) => setState(() {
                          _target = x;
                          _suggest();
                        }),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (!_sameCurrency) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${context.tr('ctDifferentCurrencies')} (${p!.currency} / ${t!.currency})',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _use,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText:
                              '${context.tr('ctPaymentUsed')} (${p.currency})',
                          helperText:
                              '${context.tr('ctAtMost')} ${formatMoney(p.remaining, p.currency)}',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _count,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText:
                            '${context.tr(_sameCurrency ? 'ctAmountToAllocate' : 'ctCountsAs')} (${t!.currency})',
                        helperText:
                            '${context.tr('ctAtMost')} ${formatMoney(_sameCurrency && p!.remaining < t.outstanding ? p.remaining : t.outstanding, t.currency)}',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(context.tr('cancel')),
        ),
        if (!nothing)
          ElevatedButton(
            onPressed: _loading || _saving ? null : _save,
            child: Text(context.tr('ctAllocate')),
          ),
      ],
    );
  }
}
