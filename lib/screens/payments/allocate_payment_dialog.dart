import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_model.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';

/// Counts part or all of a payment towards a contribution. Give it either the
/// contribution ([balance]) to choose a payment for, or the payment
/// ([payment]) to choose a contribution for. Nothing is allocated unless the
/// treasurer does it here. Returns true when something was allocated.
Future<bool> showAllocateDialog(
  BuildContext context, {
  required String memberId,
  ContributionBalance? balance,
  PaymentWithRoom? payment,
}) async {
  assert(balance != null || payment != null);
  final done = await showDialog<bool>(
    context: context,
    builder: (_) =>
        _AllocateDialog(memberId: memberId, balance: balance, payment: payment),
  );
  return done == true;
}

class _AllocateDialog extends StatefulWidget {
  const _AllocateDialog({required this.memberId, this.balance, this.payment});
  final String memberId;
  final ContributionBalance? balance;
  final PaymentWithRoom? payment;

  @override
  State<_AllocateDialog> createState() => _AllocateDialogState();
}

class _AllocateDialogState extends State<_AllocateDialog> {
  final _service = ContributionService();
  final _amount = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;

  List<PaymentWithRoom> _payments = [];
  List<ContributionBalance> _balances = [];
  PaymentWithRoom? _payment;
  ContributionBalance? _balance;

  String get _currency =>
      widget.balance?.currency ?? widget.payment?.currency ?? 'TZS';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.balance != null) {
      _balance = widget.balance;
      _payments = await _service.paymentsWithRoom(widget.memberId, _currency);
      _payment = _payments.isEmpty ? null : _payments.first;
    } else {
      _payment = widget.payment;
      final all = await _service.memberBalances(widget.memberId);
      _balances = [
        for (final b in all ?? <ContributionBalance>[])
          if (b.active && b.currency == _currency && b.outstanding > 0) b,
      ];
      _balance = _balances.isEmpty ? null : _balances.first;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    _suggest();
  }

  /// The most that makes sense: what is left of the payment or of the debt,
  /// whichever is smaller.
  double get _most {
    final p = _payment?.remaining ?? 0;
    final b = _balance?.outstanding ?? 0;
    return p < b ? p : b;
  }

  void _suggest() {
    _amount.text = _most > 0 ? _most.round().toString() : '';
  }

  Future<void> _save() async {
    final value = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (value == null || value <= 0) {
      return setState(() => _error = context.tr('ctEnterAmount'));
    }
    if (value > _most + 0.001) {
      return setState(() => _error = context.tr('ctTooMuch'));
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await _service.allocate(
      paymentId: _payment!.id,
      assignmentId: _balance!.assignmentId,
      amount: value,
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
    final nothing = !_loading && (_payment == null || _balance == null);
    return AlertDialog(
      title: Text(context.tr('ctAllocatePayment')),
      content: SizedBox(
        width: 420,
        child: _loading
            ? const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              )
            : nothing
            ? Text(
                widget.balance != null
                    ? context.tr('ctNoPaymentToAllocate')
                    : context.tr('ctNoOpenContribution'),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.balance != null) ...[
                    Text(
                      '${_balance!.title}\n${context.tr('ctOutstanding')}: ${formatMoney(_balance!.outstanding, _balance!.currency)}',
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
                        for (final p in _payments)
                          DropdownMenuItem(
                            value: p,
                            child: Text(
                              _paymentLabel(p),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (p) => setState(() {
                        _payment = p;
                        _suggest();
                      }),
                    ),
                  ] else ...[
                    Text(
                      '${context.tr('ctPayment')}: ${_paymentLabel(_payment!)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<ContributionBalance>(
                      initialValue: _balance,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.tr('ctContribution'),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        for (final b in _balances)
                          DropdownMenuItem(
                            value: b,
                            child: Text(
                              '${b.title} · ${formatMoney(b.outstanding, b.currency)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (b) => setState(() {
                        _balance = b;
                        _suggest();
                      }),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amount,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText:
                          '${context.tr('ctAmountToAllocate')} ($_currency)',
                      helperText:
                          '${context.tr('ctAtMost')} ${formatMoney(_most, _currency)}',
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
