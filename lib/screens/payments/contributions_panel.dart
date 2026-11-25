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

/// The Contributions part of the Payments screen: what has been asked for, who
/// owes what, and (for Treasurers) creating contributions at their level.
/// Payments themselves stay in the existing list.
///
/// A Treasurer can look at the choir's own contributions or, if they are a
/// wider Treasurer, at the whole parish, decania, jimbo or taifa. What members
/// owe and what choirs owe are shown separately and never added together.
class ContributionsPanel extends StatefulWidget {
  const ContributionsPanel({
    super.key,
    required this.choir,
    required this.canManage,
  });

  final ChoirModel choir;

  /// Whether the person manages this choir's payments.
  final bool canManage;

  @override
  State<ContributionsPanel> createState() => _ContributionsPanelState();
}

enum _View { contributions, members, choirs }

class _ContributionsPanelState extends State<ContributionsPanel> {
  final _service = ContributionService();

  /// The levels the person may collect at around this choir; empty for people
  /// who are not Treasurers.
  List<String> _levels = [];
  String _scope = 'choir';

  List<Contribution> _contributions = [];
  List<ContributionBalance>? _memberBalances;
  List<ChoirContributionBalance>? _choirBalances;
  final Map<String, String> _names = {};
  bool _loading = true;
  ContributionFilter _filter = ContributionFilter.all;
  _View _view = _View.contributions;

  bool get _isTreasurer => _levels.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ContributionsPanel old) {
    super.didUpdateWidget(old);
    if (old.choir.id != widget.choir.id) {
      _scope = 'choir';
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final levels = await _service.scopeLevelsFor(widget.choir.id);
    final scope = levels.contains(_scope) ? _scope : 'choir';
    final names = <String, String>{};
    List<Contribution> contributions;
    List<ContributionBalance>? members;
    List<ChoirContributionBalance>? choirs;

    if (scope == 'choir' || !levels.contains(scope)) {
      contributions = await _service.contributionsForChoir(widget.choir.id);
      members = await _service.choirBalances(widget.choir.id);
      choirs = await _service.choirOwes(widget.choir.id);
      final rows = await MemberService().getChoirMembersWithUserInfo(
        widget.choir.id,
      );
      for (final m in rows) {
        final name = (m['users'] as Map?)?['full_name'] as String?;
        names[m['id'] as String] = (name == null || name.isEmpty)
            ? '${m['registration_number'] ?? ''}'
            : name;
      }
    } else {
      final unit = await _service.scopeChoirs(widget.choir.id, scope);
      contributions = await _service.contributionsForUnit(scope, [
        for (final c in unit) c.id,
      ]);
      final ids = [for (final c in contributions) c.id];
      members = await _service.balancesFor(ids);
      choirs = await _service.choirBalancesFor(ids);
      for (final m in await _service.scopeMembers(widget.choir.id, scope)) {
        names[m.id] = m.name.isEmpty ? m.registrationNumber : m.name;
      }
    }

    if (!mounted) return;
    setState(() {
      _levels = levels;
      _scope = scope;
      _contributions = contributions;
      _memberBalances = members;
      _choirBalances = choirs;
      _names
        ..clear()
        ..addAll(names);
      _loading = false;
    });
  }

  Future<void> _create() async {
    final created = await Get.to<bool>(
      () => CreateContributionScreen(
        choir: widget.choir,
        levels: _levels,
        initialLevel: _scope,
      ),
    );
    if (created == true) await _load();
  }

  Future<void> _open(Contribution c) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ContributionDetailScreen(
          contribution: c,
          names: _names,
          canManage: _levels.contains(c.scopeLevel),
          canAllocate: _levels.contains(c.scopeLevel) || widget.canManage,
        ),
      ),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final members = _memberBalances;
    final choirs = _choirBalances;
    if (members == null || choirs == null) {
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
    final currency = mainCurrency([...members, ...choirs]);
    final hasChoirs = choirs.isNotEmpty;
    final view = (_view == _View.choirs && !hasChoirs)
        ? _View.contributions
        : _view;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (_isTreasurer)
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
          if (_levels.length > 1) ...[
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(context.tr('ctViewing')),
                for (final l in _levels)
                  ChoiceChip(
                    label: Text(scopeLevelLabel(context, l)),
                    selected: _scope == l,
                    onSelected: (_) {
                      setState(() => _scope = l);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          _TotalsCard(
            title: context.tr('ctFromMembersTitle'),
            balances: members,
            currency: currency,
            showKinds: true,
          ),
          if (hasChoirs) ...[
            const SizedBox(height: 8),
            _TotalsCard(
              title: context.tr('ctFromChoirsTitle'),
              balances: choirs,
              currency: currency,
              showKinds: true,
            ),
          ],
          const SizedBox(height: 8),
          if (_isTreasurer)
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
          if (_isTreasurer) ...[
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
                if (hasChoirs)
                  ButtonSegment(
                    value: _View.choirs,
                    label: Text(context.tr('ctByChoir')),
                  ),
              ],
              selected: {view},
              onSelectionChanged: (s) => setState(() => _view = s.first),
            ),
          ],
          const SizedBox(height: 8),
          if (members.isEmpty && choirs.isEmpty && _contributions.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(context.tr('ctNoContributions'))),
            )
          else if (!_isTreasurer)
            ..._myRows(members, choirs)
          else if (view == _View.contributions)
            ..._contributionRows(members, choirs)
          else if (view == _View.members)
            ..._memberRows(members, currency)
          else
            ..._choirRows(choirs, currency),
        ],
      ),
    );
  }

  /// A plain member sees only their own rows (the database allows no more).
  List<Widget> _myRows(
    List<ContributionBalance> members,
    List<ChoirContributionBalance> choirs,
  ) {
    final rows = members.where((b) => matchesFilter(b, _filter)).toList()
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

  List<Widget> _contributionRows(
    List<ContributionBalance> members,
    List<ChoirContributionBalance> choirs,
  ) {
    final fmt = DateFormat('d MMM y');
    final out = <Widget>[];
    for (final c in _contributions) {
      final isChoirs = c.target == ContributionTarget.choirs;
      final mine = isChoirs
          ? choirs.where((b) => b.contributionId == c.id).toList()
          : members.where((b) => b.contributionId == c.id).toList();
      final kindOnly =
          _filter == ContributionFilter.monthly ||
          _filter == ContributionFilter.special;
      if (kindOnly && !_kindMatches(c)) continue;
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
            leading: Icon(isChoirs ? Icons.groups : Icons.person),
            title: Text(c.title),
            subtitle: Text(
              [
                scopeLevelLabel(context, c.scopeLevel),
                context.tr(
                  c.kind == ContributionKind.monthly
                      ? 'ctMonthly'
                      : 'ctSpecial',
                ),
                if (c.dueDate != null) fmt.format(c.dueDate!),
                if (!c.active) context.tr('ctCancelled'),
                '${mine.length} ${context.tr(isChoirs ? 'ctChoirsShort' : 'ctMembersShort')}',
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

  bool _kindMatches(Contribution c) => _filter == ContributionFilter.monthly
      ? c.kind == ContributionKind.monthly
      : c.kind == ContributionKind.special;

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

  /// Each choir's total across everything asked of it.
  List<Widget> _choirRows(
    List<ChoirContributionBalance> balances,
    String currency,
  ) {
    final byChoir = <String, List<ChoirContributionBalance>>{};
    for (final b in balances) {
      if (!b.active || b.currency != currency) continue;
      if (!matchesFilter(b, _filter)) continue;
      byChoir.putIfAbsent(b.choirId, () => []).add(b);
    }
    if (byChoir.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text(context.tr('ctNoMatches'))),
        ),
      ];
    }
    final ids = byChoir.keys.toList()
      ..sort(
        (a, b) => byChoir[a]!.first.choirName.toLowerCase().compareTo(
          byChoir[b]!.first.choirName.toLowerCase(),
        ),
      );
    return [
      for (final id in ids)
        Builder(
          builder: (context) {
            final t = byChoir[id]!.fold(
              const ContributionTotals(),
              (ContributionTotals sum, b) => sum.plus(b),
            );
            return Card(
              child: ListTile(
                leading: const Icon(Icons.groups),
                title: Text(byChoir[id]!.first.choirName),
                subtitle: Text(
                  '${context.tr('ctDue')} ${formatMoney(t.due, currency)} · ${context.tr('ctPaid')} ${formatMoney(t.paid, currency)}',
                ),
                trailing: Text(
                  formatMoney(t.outstanding, currency),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: t.outstanding > 0
                        ? AppColors.error
                        : AppColors.success,
                  ),
                ),
              ),
            );
          },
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
  const _TotalsCard({
    required this.title,
    required this.balances,
    required this.currency,
    required this.showKinds,
  });

  final String title;
  final List<PayableBalance> balances;
  final String currency;
  final bool showKinds;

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
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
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
            if (showKinds) ...[
              const Divider(),
              line(context.tr('ctMonthly'), of(ContributionKind.monthly)),
              line(context.tr('ctSpecial'), of(ContributionKind.special)),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  context.tr('ctColumnsNote'),
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.gray600,
                  ),
                ),
              ),
            ],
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
