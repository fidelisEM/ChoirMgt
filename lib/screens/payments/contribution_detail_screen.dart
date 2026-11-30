import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../models/contribution_model.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/contribution_summary.dart';
import '../../utils/currency_utils.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/page_column.dart';
import '../../widgets/contribution_ui.dart';
import '../../services/export_service.dart';
import '../../utils/spreadsheet_io.dart';
import 'add_assignees_dialog.dart';
import 'add_payment_screen.dart';
import '../../models/waiver_model.dart';
import '../../utils/writeoff_rules.dart';
import 'choir_claim_form_screen.dart';
import 'reason_dialog.dart';
import 'allocate_payment_dialog.dart';
import 'contribution_history_screen.dart';

/// One contribution: who owes what, how much is paid, and (for payment
/// managers) allocating payments to it.
class ContributionDetailScreen extends StatefulWidget {
  const ContributionDetailScreen({
    super.key,
    required this.contribution,
    required this.names,
    required this.canManage,
    this.canAllocate = false,
  });

  final Contribution contribution;

  /// Member names by choir member id.
  final Map<String, String> names;

  /// May change the contribution, what is owed, and record choir payments.
  final bool canManage;

  /// May allocate members' payments to it (the collecting Treasurer, or the
  /// Treasurer of the member's own choir).
  final bool canAllocate;

  @override
  State<ContributionDetailScreen> createState() =>
      _ContributionDetailScreenState();
}

class _ContributionDetailScreenState extends State<ContributionDetailScreen> {
  final _service = ContributionService();
  late Contribution _contribution = widget.contribution;
  List<ContributionBalance>? _balances;
  List<ChoirContributionBalance>? _choirBalances;
  List<Waiver> _waivers = [];
  ContributionFilter _filter = ContributionFilter.all;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final waivers = await _service.waivers(_contribution.id);
    if (mounted) setState(() => _waivers = waivers);
    if (_contribution.target == ContributionTarget.choirs) {
      final choirs = await _service.choirBalancesFor([_contribution.id]);
      if (!mounted) return;
      setState(() => _choirBalances = choirs);
      return;
    }
    final all = await _service.balancesFor([_contribution.id]);
    if (!mounted) return;
    setState(() => _balances = all);
  }

  String _name(String memberId) => widget.names[memberId] ?? '-';

  /// Opens Record payment already filled in for this member and contribution;
  /// the payment is allocated to it as soon as it is saved.
  Future<void> _recordPayment(ContributionBalance b) async {
    final done = await Get.to<bool>(
      () => AddPaymentScreen(
        choirId: b.choirId,
        memberId: b.memberId,
        forContribution: b,
      ),
    );
    if (done == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _allocate(ContributionBalance b) async {
    final done = await showAllocateDialog(
      context,
      memberId: b.memberId,
      balance: b,
    );
    if (done) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _editAmount(ContributionBalance b) async {
    final ctrl = TextEditingController(text: b.due.round().toString());
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('ctEditAmountDue')),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: '${context.tr('ctDue')} (${b.currency})',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(context, double.tryParse(ctrl.text.trim())),
            child: Text(context.tr('save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (value == null || value <= 0 || !mounted) return;
    if (value < b.due) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('woUseWriteOff')),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    final error = await _service.setAmountDue(b.assignmentId, value);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    } else {
      _changed = true;
      await _load();
    }
  }

  /// Forgives all or part of what is still owed, with a reason that is kept.
  Future<void> _writeOff({
    required bool isChoir,
    required String assignmentId,
    required String name,
    required double outstanding,
    required String currency,
  }) async {
    final amount = TextEditingController(text: outstanding.round().toString());
    final reason = TextEditingController();
    String? problem;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('${context.tr('woTitle')}: $name'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('woHelp')),
                const SizedBox(height: 8),
                Text(
                  '${context.tr('ctOutstanding')}: ${formatMoney(outstanding, currency)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amount,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: '${context.tr('woAmount')} ($currency)',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reason,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: context.tr('woReason'),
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
                final key = writeOffProblem(
                  amount: double.tryParse(
                    amount.text.trim().replaceAll(',', ''),
                  ),
                  outstanding: outstanding,
                  reason: reason.text,
                );
                if (key != null) {
                  setLocal(() => problem = context.tr(key));
                } else {
                  Navigator.pop(dialog, true);
                }
              },
              child: Text(context.tr('woConfirm')),
            ),
          ],
        ),
      ),
    );
    final value = double.tryParse(amount.text.trim().replaceAll(',', ''));
    final why = reason.text.trim();
    amount.dispose();
    reason.dispose();
    if (ok != true || value == null || !mounted) return;
    final error = await _service.waive(
      isChoir: isChoir,
      assignmentId: assignmentId,
      amount: value,
      reason: why,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error == null ? AppColors.success : AppColors.error,
        content: Text(error ?? context.tr('woDone')),
      ),
    );
    if (error == null) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _undoWaiver(Waiver w) async {
    final reason = await askReason(
      context,
      title: context.tr('woUndoTitle'),
      message: context.tr('woUndoBody'),
    );
    if (reason == null || !mounted) return;
    final error = await _service.undoWaiver(w.id, reason);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error == null ? AppColors.success : AppColors.error,
        content: Text(error ?? context.tr('woUndone')),
      ),
    );
    if (error == null) {
      _changed = true;
      await _load();
    }
  }

  /// Every payment of this contribution, with receipts; payment managers can
  /// also reverse, correct or move a payment there (each with a reason).
  Future<void> _openHistory() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ContributionHistoryScreen(
          contribution: _contribution,
          names: widget.names,
          canManage: widget.canManage || widget.canAllocate,
        ),
      ),
    );
    if (changed == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _reportChoirPayment(ChoirContributionBalance b) async {
    final sent = await Get.to<bool>(() => ChoirClaimFormScreen(balance: b));
    if (sent == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _recordChoirPayment(ChoirContributionBalance b) async {
    final amount = TextEditingController(
      text: b.outstanding.round().toString(),
    );
    final reference = TextEditingController();
    var method = 'cash';
    var currency = b.currency;
    // One id per form, so a double tap cannot record the payment twice.
    final requestId = const Uuid().v4();
    String? error;
    final done = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('${context.tr('ctRecordChoirPayment')}: ${b.choirName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${context.tr('ctOutstanding')}: ${formatMoney(b.outstanding, b.currency)}',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: amount,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: context.tr('amount'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: currency,
                    items:
                        {b.currency, ...CurrencyUtils.getSupportedCurrencies()}
                            .map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            )
                            .toList(),
                    onChanged: (v) => setLocal(() => currency = v ?? currency),
                  ),
                ],
              ),
              if (currency != b.currency)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    context.tr('ctKeptCurrency'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: InputDecoration(
                  labelText: context.tr('ctMethod'),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (final m in [
                    'cash',
                    'bankTransfer',
                    'mobilePayment',
                    'other',
                  ])
                    DropdownMenuItem(
                      value: m,
                      child: Text(context.tr('ctMethod_$m')),
                    ),
                ],
                onChanged: (v) => setLocal(() => method = v ?? method),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reference,
                decoration: InputDecoration(
                  labelText: context.tr('ctReference'),
                  border: const OutlineInputBorder(),
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: const TextStyle(color: AppColors.error),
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
              onPressed: () async {
                final value = double.tryParse(amount.text.trim());
                if (value == null || value <= 0) {
                  return setLocal(() => error = context.tr('ctEnterAmount'));
                }
                final result = await _service.recordChoirPayment(
                  assignmentId: b.assignmentId,
                  amount: value,
                  method: method,
                  reference: reference.text.trim(),
                  paidOn: DateTime.now(),
                  requestId: requestId,
                  currency: currency,
                );
                if (!dialog.mounted) return;
                if (result == null) {
                  Navigator.pop(dialog, true);
                } else {
                  setLocal(() => error = result);
                }
              },
              child: Text(context.tr('save')),
            ),
          ],
        ),
      ),
    );
    amount.dispose();
    reference.dispose();
    if (done == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _addAssignees() async {
    final on = <String>{
      for (final b in _balances ?? <ContributionBalance>[]) b.memberId,
      for (final b in _choirBalances ?? <ChoirContributionBalance>[]) b.choirId,
    };
    final added = await showAddAssigneesDialog(
      context,
      contribution: _contribution,
      alreadyOn: on,
    );
    if (added) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _remind() async {
    final result = await _service.sendReminders(_contribution.id);
    if (!mounted) return;
    final ok = result.error == null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: ok ? AppColors.success : AppColors.error,
        content: Text(
          ok
              ? '${result.sent} ${context.tr('ctRemindersSent')}'
              : result.error!,
        ),
      ),
    );
  }

  /// Saves who owes what on this contribution as a spreadsheet.
  Future<void> _export({required bool csv}) async {
    final isChoirs = _contribution.target == ContributionTarget.choirs;
    String statusOf(PayableBalance b) => context.tr(switch (b.state) {
      PayState.paid => 'ctPaid',
      PayState.partial => 'ctPartial',
      PayState.unpaid => 'ctUnpaid',
    });
    String n(double v) => v.round().toString();
    final rows = <List<String>>[
      [_contribution.title],
      [
        '${context.tr('ctDueDateLabel')}: ${_contribution.dueDate == null ? '-' : DateFormat('d MMM y').format(_contribution.dueDate!)}',
        _contribution.currency,
      ],
      [],
      [
        context.tr(isChoirs ? 'ctByChoir' : 'name'),
        context.tr('ctDue'),
        context.tr('ctPaid'),
        context.tr('ctOutstanding'),
        context.tr('status'),
      ],
      if (isChoirs)
        for (final b in _choirBalances ?? <ChoirContributionBalance>[])
          [b.choirName, n(b.due), n(b.paid), n(b.outstanding), statusOf(b)]
      else
        for (final b in _balances ?? <ContributionBalance>[])
          [
            _name(b.memberId),
            n(b.due),
            n(b.paid),
            n(b.outstanding),
            statusOf(b),
          ],
    ];
    final safe = _contribution.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    final export = ExportService();
    final saved = csv
        ? await export.saveBytes(
            Uint8List.fromList(
              utf8.encode(
                rows.map((r) => r.map(_csvCell).join(',')).join('\n'),
              ),
            ),
            '$safe.csv',
          )
        : await export.saveBytes(
            encodeXlsx(context.tr('ctContributions'), rows, headerRow: 3),
            '$safe.xlsx',
          );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: saved == null ? AppColors.error : AppColors.success,
        content: Text(
          saved == null
              ? context.tr('ctExportFailed')
              : context.tr('ctExported'),
        ),
      ),
    );
  }

  String _csvCell(String v) =>
      v.contains(RegExp(r'[",\n]')) ? '"${v.replaceAll('"', '""')}"' : v;

  Future<void> _toggleActive() async {
    final ok = await _service.setActive(
      _contribution.id,
      !_contribution.active,
    );
    if (!mounted || !ok) return;
    _changed = true;
    setState(() {
      _contribution = Contribution(
        id: _contribution.id,
        choirId: _contribution.choirId,
        kind: _contribution.kind,
        title: _contribution.title,
        description: _contribution.description,
        periodStart: _contribution.periodStart,
        dueDate: _contribution.dueDate,
        currency: _contribution.currency,
        defaultAmount: _contribution.defaultAmount,
        active: !_contribution.active,
        createdAt: _contribution.createdAt,
      );
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM y');
    final isChoirs = _contribution.target == ContributionTarget.choirs;
    final balances = isChoirs ? _choirBalances : _balances;
    final shown =
        [
          for (final b in _balances ?? <ContributionBalance>[])
            if (matchesFilter(b, _filter)) b,
        ]..sort(
          (a, b) => _name(
            a.memberId,
          ).toLowerCase().compareTo(_name(b.memberId).toLowerCase()),
        );
    final shownChoirs =
        [
          for (final b in _choirBalances ?? <ChoirContributionBalance>[])
            if (matchesFilter(b, _filter)) b,
        ]..sort(
          (a, b) =>
              a.choirName.toLowerCase().compareTo(b.choirName.toLowerCase()),
        );
    // Counted whether or not the contribution is cancelled, so what was owed
    // and paid stays visible.
    final totals = (balances ?? <PayableBalance>[]).fold(
      const ContributionTotals(),
      (ContributionTotals sum, b) => sum.plus(b),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: Sky.bg,
        appBar: AppBar(
          title: Text(_contribution.title, overflow: TextOverflow.ellipsis),
          backgroundColor: Sky.strong,
          foregroundColor: Colors.white,
          actions: [
            if (widget.canManage)
              PopupMenuButton<String>(
                onSelected: (v) {
                  switch (v) {
                    case 'add':
                      _addAssignees();
                    case 'history':
                      _openHistory();
                    case 'remind':
                      _remind();
                    case 'xlsx':
                      _export(csv: false);
                    case 'csv':
                      _export(csv: true);
                    default:
                      _toggleActive();
                  }
                },
                itemBuilder: (_) => [
                  if (_contribution.active)
                    PopupMenuItem(
                      value: 'add',
                      child: Text(
                        context.tr(
                          _contribution.target == ContributionTarget.choirs
                              ? 'ctAddChoirs'
                              : 'ctAddMembers',
                        ),
                      ),
                    ),
                  if (_contribution.active)
                    PopupMenuItem(
                      value: 'remind',
                      child: Text(context.tr('ctSendReminders')),
                    ),
                  PopupMenuItem(
                    value: 'history',
                    child: Text(context.tr('ctPaymentHistory')),
                  ),
                  PopupMenuItem(
                    value: 'xlsx',
                    child: Text(context.tr('ctExportExcel')),
                  ),
                  PopupMenuItem(
                    value: 'csv',
                    child: Text(context.tr('ctExportCsv')),
                  ),
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(
                      context.tr(
                        _contribution.active
                            ? 'ctCancelContribution'
                            : 'ctReactivate',
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: PageColumn(
          child: balances == null
              ? Center(child: Text(context.tr('ctLoadFailed')))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        Chip(
                          label: Text(
                            context.tr(
                              _contribution.kind == ContributionKind.monthly
                                  ? 'ctMonthly'
                                  : 'ctSpecial',
                            ),
                          ),
                        ),
                        if (_contribution.dueDate != null)
                          Chip(
                            label: Text(
                              '${context.tr('ctDueDateLabel')} ${fmt.format(_contribution.dueDate!)}',
                            ),
                          ),
                        if (!_contribution.active)
                          Chip(
                            label: Text(context.tr('ctCancelled')),
                            backgroundColor: AppColors.error.withValues(
                              alpha: 0.15,
                            ),
                          ),
                      ],
                    ),
                    if (_contribution.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(_contribution.description),
                      ),
                    const SizedBox(height: 12),
                    _TotalsRow(
                      totals: totals,
                      currency: _contribution.currency,
                    ),
                    const SizedBox(height: 12),
                    ContributionFilterChips(
                      value: _filter,
                      onChanged: (f) => setState(() => _filter = f),
                      kinds: false,
                    ),
                    const SizedBox(height: 8),
                    if (isChoirs)
                      for (final b in shownChoirs)
                        _ChoirBalanceTile(
                          balance: b,
                          canManage: widget.canManage && _contribution.active,
                          onRecord: () => _recordChoirPayment(b),
                          onHistory: _openHistory,
                          onWriteOff: () => _writeOff(
                            isChoir: true,
                            assignmentId: b.assignmentId,
                            name: b.choirName,
                            outstanding: b.outstanding,
                            currency: b.currency,
                          ),
                          onReport: () => _reportChoirPayment(b),
                        )
                    else
                      for (final b in shown)
                        _MemberBalanceTile(
                          name: _name(b.memberId),
                          balance: b,
                          canAllocate:
                              widget.canAllocate && _contribution.active,
                          canManage: widget.canManage && _contribution.active,
                          onRecord: () => _recordPayment(b),
                          onAllocate: () => _allocate(b),
                          onEdit: () => _editAmount(b),
                          onAllocations: _openHistory,
                          onWriteOff: () => _writeOff(
                            isChoir: false,
                            assignmentId: b.assignmentId,
                            name: _name(b.memberId),
                            outstanding: b.outstanding,
                            currency: b.currency,
                          ),
                        ),
                    if (isChoirs ? shownChoirs.isEmpty : shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text(context.tr('ctNoMatches'))),
                      ),
                    if (_waivers.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 14, bottom: 6),
                        child: Text(
                          context.tr('woWrittenOff'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Sky.ink,
                          ),
                        ),
                      ),
                      for (final w in _waivers)
                        SkyCard(
                          accent: w.undone ? Sky.mute : AppColors.warning,
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${formatMoney(w.amount, w.currency)}${w.undone ? ' · ${context.tr('woUndoneLabel')}' : ''}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        decoration: w.undone
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                    ),
                                    Text(
                                      w.reason,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Sky.mute,
                                      ),
                                    ),
                                    if (w.undone && w.undoReason.isNotEmpty)
                                      Text(
                                        w.undoReason,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Sky.mute,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (!w.undone &&
                                  (widget.canManage || widget.canAllocate))
                                TextButton(
                                  onPressed: () => _undoWaiver(w),
                                  child: Text(context.tr('woUndo')),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _MemberBalanceTile extends StatelessWidget {
  const _MemberBalanceTile({
    required this.name,
    required this.balance,
    required this.canManage,
    required this.canAllocate,
    required this.onRecord,
    required this.onAllocate,
    required this.onEdit,
    required this.onAllocations,
    required this.onWriteOff,
  });

  final VoidCallback onWriteOff;
  final String name;
  final ContributionBalance balance;
  final bool canManage;
  final bool canAllocate;
  final VoidCallback onRecord;
  final VoidCallback onAllocate;
  final VoidCallback onEdit;
  final VoidCallback onAllocations;

  @override
  Widget build(BuildContext context) {
    final b = balance;
    final color = switch (b.state) {
      PayState.paid => AppColors.success,
      PayState.partial => AppColors.warning,
      PayState.unpaid => AppColors.error,
    };
    final progress = b.due <= 0 ? 0.0 : (b.paid / b.due).clamp(0.0, 1.0);
    return SkyCard(
      accent: color,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (b.isOverdue(DateTime.now()))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      context.tr('ctOverdue'),
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'record') onRecord();
                    if (v == 'allocate') onAllocate();
                    if (v == 'edit') onEdit();
                    if (v == 'list') onAllocations();
                    if (v == 'writeoff') onWriteOff();
                  },
                  itemBuilder: (_) => [
                    if (canAllocate && b.outstanding > 0)
                      PopupMenuItem(
                        value: 'record',
                        child: Text(context.tr('recordPayment')),
                      ),
                    if (canAllocate && b.outstanding > 0)
                      PopupMenuItem(
                        value: 'allocate',
                        child: Text(context.tr('ctAllocatePayment')),
                      ),
                    PopupMenuItem(
                      value: 'list',
                      child: Text(context.tr('ctAllocations')),
                    ),
                    if (canManage)
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(context.tr('ctEditAmountDue')),
                      ),
                    if ((canAllocate || canManage) && b.outstanding > 0)
                      PopupMenuItem(
                        value: 'writeoff',
                        child: Text(context.tr('woTitle')),
                      ),
                  ],
                ),
              ],
            ),
            SkyProgress(value: progress, color: color),
            const SizedBox(height: 6),
            Wrap(
              spacing: 16,
              children: [
                Text(
                  '${context.tr('ctDue')}: ${formatMoney(b.due, b.currency)}',
                ),
                Text(
                  '${context.tr('ctPaid')}: ${formatMoney(b.paid, b.currency)}',
                ),
                Text(
                  '${context.tr('ctOutstanding')}: ${formatMoney(b.outstanding, b.currency)}',
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            if (canAllocate && b.outstanding > 0)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onRecord,
                  icon: const Icon(Icons.add_card, size: 18),
                  label: Text(context.tr('recordPayment')),
                  style: TextButton.styleFrom(foregroundColor: Sky.deep),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChoirBalanceTile extends StatelessWidget {
  const _ChoirBalanceTile({
    required this.balance,
    required this.canManage,
    required this.onRecord,
    required this.onHistory,
    required this.onWriteOff,
    required this.onReport,
  });

  final VoidCallback onWriteOff;
  final VoidCallback onReport;
  final ChoirContributionBalance balance;
  final bool canManage;
  final VoidCallback onRecord;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final b = balance;
    final color = switch (b.state) {
      PayState.paid => AppColors.success,
      PayState.partial => AppColors.warning,
      PayState.unpaid => AppColors.error,
    };
    final progress = b.due <= 0 ? 0.0 : (b.paid / b.due).clamp(0.0, 1.0);
    return SkyCard(
      accent: color,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.groups, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    b.choirName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (b.isOverdue(DateTime.now()))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      context.tr('ctOverdue'),
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'record') onRecord();
                    if (v == 'history') onHistory();
                    if (v == 'writeoff') onWriteOff();
                    if (v == 'report') onReport();
                  },
                  itemBuilder: (_) => [
                    if (canManage && b.outstanding > 0)
                      PopupMenuItem(
                        value: 'record',
                        child: Text(context.tr('ctRecordChoirPayment')),
                      ),
                    if (canManage && b.outstanding > 0)
                      PopupMenuItem(
                        value: 'writeoff',
                        child: Text(context.tr('woTitle')),
                      ),
                    if (!canManage && b.outstanding > 0)
                      PopupMenuItem(
                        value: 'report',
                        child: Text(context.tr('ccReport')),
                      ),
                    PopupMenuItem(
                      value: 'history',
                      child: Text(context.tr('ctChoirPayments')),
                    ),
                  ],
                ),
              ],
            ),
            SkyProgress(value: progress, color: color),
            const SizedBox(height: 6),
            Wrap(
              spacing: 16,
              children: [
                Text(
                  '${context.tr('ctDue')}: ${formatMoney(b.due, b.currency)}',
                ),
                Text(
                  '${context.tr('ctPaid')}: ${formatMoney(b.paid, b.currency)}',
                ),
                Text(
                  '${context.tr('ctOutstanding')}: ${formatMoney(b.outstanding, b.currency)}',
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            if (canManage && b.outstanding > 0)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onRecord,
                  icon: const Icon(Icons.add_card, size: 18),
                  label: Text(context.tr('ctRecordChoirPayment')),
                  style: TextButton.styleFrom(foregroundColor: Sky.deep),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TotalsRow extends StatelessWidget {
  const _TotalsRow({required this.totals, required this.currency});
  final ContributionTotals totals;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final share = totals.due <= 0 ? 0.0 : totals.paid / totals.due;
    return SkyCard(
      gradient: Sky.hero,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SkyStat(
                  label: context.tr('ctOutstanding'),
                  value: formatMoney(totals.outstanding, currency),
                  big: true,
                ),
              ),
              Text(
                '${(share * 100).round()}%',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Sky.deep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SkyProgress(value: share, height: 10),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SkyStat(
                  label: context.tr('ctTotalDue'),
                  value: formatMoney(totals.due, currency),
                ),
              ),
              Expanded(
                child: SkyStat(
                  label: context.tr('ctTotalPaid'),
                  value: formatMoney(totals.paid, currency),
                  color: AppColors.success,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The filter chips shared by the contributions screens.
class ContributionFilterChips extends StatelessWidget {
  const ContributionFilterChips({
    super.key,
    required this.value,
    required this.onChanged,
    required this.kinds,
  });

  final ContributionFilter value;
  final ValueChanged<ContributionFilter> onChanged;

  /// Whether to include the Monthly and Special chips.
  final bool kinds;

  @override
  Widget build(BuildContext context) {
    final options = [
      (ContributionFilter.all, 'ctAll'),
      if (kinds) (ContributionFilter.monthly, 'ctMonthly'),
      if (kinds) (ContributionFilter.special, 'ctSpecial'),
      (ContributionFilter.paid, 'ctPaid'),
      (ContributionFilter.partial, 'ctPartial'),
      (ContributionFilter.unpaid, 'ctUnpaid'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          SkyChip(
            label: context.tr(o.$2),
            selected: value == o.$1,
            onTap: () => onChanged(o.$1),
          ),
      ],
    );
  }
}
