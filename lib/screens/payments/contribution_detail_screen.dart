import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_model.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/contribution_summary.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/page_column.dart';
import 'allocate_payment_dialog.dart';

/// One contribution: who owes what, how much is paid, and (for payment
/// managers) allocating payments to it.
class ContributionDetailScreen extends StatefulWidget {
  const ContributionDetailScreen({
    super.key,
    required this.contribution,
    required this.names,
    required this.canManage,
  });

  final Contribution contribution;

  /// Member names by choir member id.
  final Map<String, String> names;
  final bool canManage;

  @override
  State<ContributionDetailScreen> createState() =>
      _ContributionDetailScreenState();
}

class _ContributionDetailScreenState extends State<ContributionDetailScreen> {
  final _service = ContributionService();
  late Contribution _contribution = widget.contribution;
  List<ContributionBalance>? _balances;
  ContributionFilter _filter = ContributionFilter.all;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await _service.choirBalances(_contribution.choirId);
    if (!mounted) return;
    setState(() {
      _balances = all
          ?.where((b) => b.contributionId == _contribution.id)
          .toList();
    });
  }

  String _name(String memberId) => widget.names[memberId] ?? '-';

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

  Future<void> _showAllocations(ContributionBalance b) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (_) => _AllocationsSheet(
        balance: b,
        title: _name(b.memberId),
        canManage: widget.canManage,
        onChanged: () {
          _changed = true;
          _load();
        },
      ),
    );
  }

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
    final balances = _balances;
    final shown =
        [
          for (final b in balances ?? <ContributionBalance>[])
            if (matchesFilter(b, _filter)) b,
        ]..sort(
          (a, b) => _name(
            a.memberId,
          ).toLowerCase().compareTo(_name(b.memberId).toLowerCase()),
        );
    final totals =
        totalsByCurrency(
          (balances ?? []).map(
            (b) => ContributionBalance(
              assignmentId: b.assignmentId,
              contributionId: b.contributionId,
              choirId: b.choirId,
              memberId: b.memberId,
              kind: b.kind,
              title: b.title,
              currency: b.currency,
              active: true,
              due: b.due,
              paid: b.paid,
            ),
          ),
        )[_contribution.currency] ??
        const ContributionTotals();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_contribution.title, overflow: TextOverflow.ellipsis),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          actions: [
            if (widget.canManage)
              PopupMenuButton<String>(
                onSelected: (_) => _toggleActive(),
                itemBuilder: (_) => [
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
                    for (final b in shown)
                      _MemberBalanceTile(
                        name: _name(b.memberId),
                        balance: b,
                        canManage: widget.canManage && _contribution.active,
                        onAllocate: () => _allocate(b),
                        onEdit: () => _editAmount(b),
                        onAllocations: () => _showAllocations(b),
                      ),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text(context.tr('ctNoMatches'))),
                      ),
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
    required this.onAllocate,
    required this.onEdit,
    required this.onAllocations,
  });

  final String name;
  final ContributionBalance balance;
  final bool canManage;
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
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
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
                    if (v == 'allocate') onAllocate();
                    if (v == 'edit') onEdit();
                    if (v == 'list') onAllocations();
                  },
                  itemBuilder: (_) => [
                    if (canManage && b.outstanding > 0)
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
                  ],
                ),
              ],
            ),
            LinearProgressIndicator(
              value: progress,
              color: color,
              backgroundColor: color.withValues(alpha: 0.15),
            ),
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
          ],
        ),
      ),
    );
  }
}

class _AllocationsSheet extends StatefulWidget {
  const _AllocationsSheet({
    required this.balance,
    required this.title,
    required this.canManage,
    required this.onChanged,
  });

  final ContributionBalance balance;
  final String title;
  final bool canManage;
  final VoidCallback onChanged;

  @override
  State<_AllocationsSheet> createState() => _AllocationsSheetState();
}

class _AllocationsSheetState extends State<_AllocationsSheet> {
  final _service = ContributionService();
  List<AllocationRow>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await _service.allocationsFor(widget.balance.assignmentId);
    if (mounted) setState(() => _rows = rows);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.title} · ${widget.balance.title}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (rows == null)
            const Center(child: CircularProgressIndicator())
          else if (rows.isEmpty)
            Text(context.tr('ctNoAllocations'))
          else
            for (final r in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(formatMoney(r.amount, widget.balance.currency)),
                subtitle: Text(
                  [
                    if (r.date != null) DateFormat('d MMM y').format(r.date!),
                    if (r.reference.isNotEmpty) r.reference,
                  ].join(' · '),
                ),
                trailing: widget.canManage
                    ? IconButton(
                        tooltip: context.tr('ctRemoveAllocation'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.error,
                        ),
                        onPressed: () async {
                          if (await _service.removeAllocation(r.id)) {
                            widget.onChanged();
                            await _load();
                          }
                        },
                      )
                    : null,
              ),
        ],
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
    Widget cell(String label, double v, Color c) => Expanded(
      child: Column(
        children: [
          Text(
            formatMoney(v, currency),
            style: TextStyle(color: c, fontWeight: FontWeight.w700),
          ),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            cell(context.tr('ctTotalDue'), totals.due, AppColors.primary),
            cell(context.tr('ctTotalPaid'), totals.paid, AppColors.success),
            cell(
              context.tr('ctOutstanding'),
              totals.outstanding,
              AppColors.error,
            ),
          ],
        ),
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
      runSpacing: 4,
      children: [
        for (final o in options)
          ChoiceChip(
            label: Text(context.tr(o.$2)),
            selected: value == o.$1,
            onSelected: (_) => onChanged(o.$1),
          ),
      ],
    );
  }
}
