import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_model.dart';
import '../../models/models.dart';
import '../../services/contribution_service.dart';
import '../../services/member_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/contribution_summary.dart';
import '../../utils/member_summaries.dart';
import 'allocate_payment_dialog.dart';
import 'contribution_detail_screen.dart';
import 'create_contribution_screen.dart';

/// The Contributions part of the Payments screen: what the choir has asked
/// for, who owes what, and (for payment managers) creating contributions.
/// Payments themselves stay in the existing list.
class ContributionsPanel extends StatefulWidget {
  const ContributionsPanel({
    super.key,
    required this.choir,
    required this.canManage,
  });

  final ChoirModel choir;
  final bool canManage;

  @override
  State<ContributionsPanel> createState() => _ContributionsPanelState();
}

enum _View { contributions, members }

class _ContributionsPanelState extends State<ContributionsPanel> {
  final _service = ContributionService();

  List<Contribution> _contributions = [];
  List<ContributionBalance>? _balances;
  final Map<String, String> _names = {};
  bool _loading = true;
  ContributionFilter _filter = ContributionFilter.all;
  _View _view = _View.contributions;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ContributionsPanel old) {
    super.didUpdateWidget(old);
    if (old.choir.id != widget.choir.id) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      _service.contributions(widget.choir.id),
      _service.choirBalances(widget.choir.id),
      MemberService().getChoirMembersWithUserInfo(widget.choir.id),
    ]);
    if (!mounted) return;
    final members = results[2] as List<Map<String, dynamic>>;
    setState(() {
      _contributions = results[0] as List<Contribution>;
      _balances = results[1] as List<ContributionBalance>?;
      _names
        ..clear()
        ..addEntries(
          members.map((m) {
            final name = (m['users'] as Map?)?['full_name'] as String?;
            return MapEntry(
              m['id'] as String,
              (name == null || name.isEmpty)
                  ? '${m['registration_number'] ?? ''}'
                  : name,
            );
          }),
        );
      _loading = false;
    });
  }

  Future<void> _create() async {
    final created = await Get.to<bool>(
      () => CreateContributionScreen(choir: widget.choir),
    );
    if (created == true) await _load();
  }

  Future<void> _open(Contribution c) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ContributionDetailScreen(
          contribution: c,
          names: _names,
          canManage: widget.canManage,
        ),
      ),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final balances = _balances;
    if (balances == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.tr('ctLoadFailed')),
            TextButton(onPressed: _load, child: Text(context.tr('retry'))),
          ],
        ),
      );
    }
    final currency = mainCurrency(balances);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (widget.canManage)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ElevatedButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                  label: Text(context.tr('ctNewContribution')),
                ),
              ),
            ),
          _TotalsCard(balances: balances, currency: currency),
          const SizedBox(height: 8),
          if (widget.canManage)
            Text(
              context.tr('ctNoAutoAllocation'),
              style: const TextStyle(fontSize: 12, color: AppColors.gray600),
            ),
          const SizedBox(height: 8),
          ContributionFilterChips(
            value: _filter,
            onChanged: (f) => setState(() => _filter = f),
            kinds: true,
          ),
          if (widget.canManage) ...[
            const SizedBox(height: 8),
            SegmentedButton<_View>(
              segments: [
                ButtonSegment(
                  value: _View.contributions,
                  label: Text(context.tr('ctContributions')),
                ),
                ButtonSegment(
                  value: _View.members,
                  label: Text(context.tr('ctByMember')),
                ),
              ],
              selected: {_view},
              onSelectionChanged: (s) => setState(() => _view = s.first),
            ),
          ],
          const SizedBox(height: 8),
          if (balances.isEmpty && _contributions.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(context.tr('ctNoContributions'))),
            )
          else if (!widget.canManage)
            ..._myRows(balances)
          else if (_view == _View.contributions)
            ..._contributionRows(balances)
          else
            ..._memberRows(balances, currency),
        ],
      ),
    );
  }

  /// A plain member sees only their own rows (the database allows no more).
  List<Widget> _myRows(List<ContributionBalance> balances) {
    final rows = balances.where((b) => matchesFilter(b, _filter)).toList()
      ..sort(
        (a, b) => (b.dueDate ?? DateTime(1970)).compareTo(
          a.dueDate ?? DateTime(1970),
        ),
      );
    return [
      for (final b in rows)
        Card(
          child: ListTile(
            title: Text(b.title),
            subtitle: Text(
              '${context.tr('ctDue')} ${formatMoney(b.due, b.currency)} · ${context.tr('ctPaid')} ${formatMoney(b.paid, b.currency)}',
            ),
            trailing: Text(
              formatMoney(b.outstanding, b.currency),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: b.outstanding > 0 ? AppColors.error : AppColors.success,
              ),
            ),
          ),
        ),
    ];
  }

  List<Widget> _contributionRows(List<ContributionBalance> balances) {
    final fmt = DateFormat('d MMM y');
    final out = <Widget>[];
    for (final c in _contributions) {
      final mine = balances.where((b) => b.contributionId == c.id).toList();
      final kindOnly =
          _filter == ContributionFilter.monthly ||
          _filter == ContributionFilter.special;
      if (kindOnly &&
          !matchesFilter(mine.isEmpty ? _stub(c) : mine.first, _filter)) {
        continue;
      }
      if (!kindOnly &&
          _filter != ContributionFilter.all &&
          !mine.any((b) => matchesFilter(b, _filter))) {
        continue;
      }
      final t = mine.fold(
        const ContributionTotals(),
        (ContributionTotals sum, b) => sum.plus(b),
      );
      final unpaid = mine.where((b) => b.state != PayState.paid).length;
      out.add(
        Card(
          child: ListTile(
            onTap: () => _open(c),
            title: Text(c.title),
            subtitle: Text(
              [
                context.tr(
                  c.kind == ContributionKind.monthly
                      ? 'ctMonthly'
                      : 'ctSpecial',
                ),
                if (c.dueDate != null) fmt.format(c.dueDate!),
                if (!c.active) context.tr('ctCancelled'),
                '${mine.length} ${context.tr('ctMembersShort')}',
                if (unpaid > 0) '$unpaid ${context.tr('ctNotFullyPaid')}',
              ].join(' · '),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatMoney(t.outstanding, c.currency),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: t.outstanding > 0
                        ? AppColors.error
                        : AppColors.success,
                  ),
                ),
                Text(
                  '${context.tr('ctOutstanding')} / ${formatMoney(t.due, c.currency)}',
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (out.isEmpty) {
      out.add(
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text(context.tr('ctNoMatches'))),
        ),
      );
    }
    return out;
  }

  ContributionBalance _stub(Contribution c) => ContributionBalance(
    assignmentId: '',
    contributionId: c.id,
    choirId: c.choirId,
    memberId: '',
    kind: c.kind,
    title: c.title,
    currency: c.currency,
    active: c.active,
    due: 0,
    paid: 0,
  );

  List<Widget> _memberRows(
    List<ContributionBalance> balances,
    String currency,
  ) {
    final byMember = <String, List<ContributionBalance>>{};
    for (final b in balances) {
      byMember.putIfAbsent(b.memberId, () => []).add(b);
    }
    final summaries = summariseByMember(balances, currency: currency);
    final ids =
        byMember.keys
            .where(
              (id) => byMember[id]!.any(
                (b) => b.active && matchesFilter(b, _filter),
              ),
            )
            .toList()
          ..sort(
            (a, b) => (_names[a] ?? '').toLowerCase().compareTo(
              (_names[b] ?? '').toLowerCase(),
            ),
          );
    if (ids.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text(context.tr('ctNoMatches'))),
        ),
      ];
    }
    return [
      for (final id in ids)
        Card(
          child: ListTile(
            onTap: () => _showMember(id, byMember[id]!),
            title: Text(_names[id] ?? '-'),
            subtitle: Text(
              '${context.tr('ctMonthly')}: ${formatMoney(summaries[id]?.monthly.outstanding ?? 0, currency)} · ${context.tr('ctSpecial')}: ${formatMoney(summaries[id]?.special.outstanding ?? 0, currency)}',
            ),
            trailing: Text(
              formatMoney(summaries[id]?.outstanding ?? 0, currency),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: (summaries[id]?.outstanding ?? 0) > 0
                    ? AppColors.error
                    : AppColors.success,
              ),
            ),
          ),
        ),
    ];
  }

  Future<void> _showMember(
    String memberId,
    List<ContributionBalance> rows,
  ) async {
    final fmt = DateFormat('d MMM y');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _names[memberId] ?? '-',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (final b in rows.where((b) => b.active))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(b.title),
                subtitle: Text(
                  '${context.tr('ctDue')} ${formatMoney(b.due, b.currency)} · ${context.tr('ctPaid')} ${formatMoney(b.paid, b.currency)}${b.dueDate == null ? '' : ' · ${fmt.format(b.dueDate!)}'}',
                ),
                trailing: b.outstanding > 0
                    ? TextButton(
                        onPressed: () async {
                          Navigator.pop(sheet);
                          final done = await showAllocateDialog(
                            context,
                            memberId: memberId,
                            balance: b,
                          );
                          if (done) await _load();
                        },
                        child: Text(context.tr('ctAllocate')),
                      )
                    : const Icon(Icons.check_circle, color: AppColors.success),
              ),
          ],
        ),
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.balances, required this.currency});
  final List<ContributionBalance> balances;
  final String currency;

  @override
  Widget build(BuildContext context) {
    ContributionTotals of(ContributionKind? k) =>
        totalsByCurrency(balances, kind: k)[currency] ??
        const ContributionTotals();
    final all = of(null);
    Widget line(String label, ContributionTotals t) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(width: 84, child: Text(label)),
          Expanded(
            child: Text(
              '${formatMoney(t.due, currency)}  ·  ${formatMoney(t.paid, currency)}  ·  ${formatMoney(t.outstanding, currency)}',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _big(context.tr('ctTotalDue'), all.due, AppColors.primary),
                _big(context.tr('ctTotalPaid'), all.paid, AppColors.success),
                _big(
                  context.tr('ctOutstanding'),
                  all.outstanding,
                  AppColors.error,
                ),
              ],
            ),
            const Divider(),
            line(context.tr('ctMonthly'), of(ContributionKind.monthly)),
            line(context.tr('ctSpecial'), of(ContributionKind.special)),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                context.tr('ctColumnsNote'),
                style: const TextStyle(fontSize: 10, color: AppColors.gray600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _big(String label, double v, Color c) => Expanded(
    child: Column(
      children: [
        Text(
          formatMoney(v, currency),
          style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 15),
        ),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    ),
  );
}
