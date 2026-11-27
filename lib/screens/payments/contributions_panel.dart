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
import '../../widgets/contribution_ui.dart';
import 'allocate_payment_dialog.dart';
import 'contribution_audit_screen.dart';
import 'contribution_detail_screen.dart';
import '../../widgets/reminder_status_card.dart';
import '../../services/claim_service.dart';
import 'arrears_screen.dart';
import 'claims_queue_screen.dart';
import 'backup_action.dart';
import 'cash_book_screen.dart';
import 'create_contribution_screen.dart';
import 'payment_review_screen.dart';
import 'treasurer_report_screen.dart';
import 'receipt_setup_screen.dart';
import 'schedules_screen.dart';
import 'unit_cash_screen.dart';
import 'year_statement_screen.dart';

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

  /// Payments with money counted towards nothing, waiting for review.
  int _reviewCount = 0;
  int _claimCount = 0;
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
    // Months that are due for a monthly schedule are created first, so they
    // are in the list below.
    if (levels.contains('choir')) await _service.runSchedules(widget.choir.id);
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

    final review = levels.isEmpty
        ? <ReviewItem>[]
        : await _service.reviewItems();
    final claims = levels.isEmpty ? 0 : await ClaimService().waitingCount();
    if (!mounted) return;
    setState(() {
      _claimCount = claims;
      _levels = levels;
      _scope = scope;
      _reviewCount = review.length;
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

    final body = !_isTreasurer
        ? _myRows(members, choirs)
        : view == _View.contributions
        ? _contributionRows(members, choirs)
        : view == _View.members
        ? _memberRows(members, currency)
        : _choirRows(choirs, currency);
    final empty = members.isEmpty && choirs.isEmpty && _contributions.isEmpty;

    return RefreshIndicator(
      color: Sky.strong,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24, top: 4),
        children: [
          if (_isTreasurer)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    SkyButton(
                      onPressed: _create,
                      icon: Icons.add_circle_outline,
                      label: context.tr('ctNewContribution'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Get.to(() => const ClaimsQueueScreen());
                        await _load();
                      },
                      icon: Badge(
                        isLabelVisible: _claimCount > 0,
                        label: Text('$_claimCount'),
                        child: const Icon(
                          Icons.mark_email_unread_outlined,
                          size: 18,
                        ),
                      ),
                      label: Text(context.tr('clQueue')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _claimCount > 0
                            ? const Color(0xFFB45309)
                            : Sky.deep,
                        side: BorderSide(
                          color: _claimCount > 0 ? AppColors.warning : Sky.line,
                        ),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Get.to(() => const PaymentReviewScreen());
                        await _load();
                      },
                      icon: Badge(
                        isLabelVisible: _reviewCount > 0,
                        label: Text('$_reviewCount'),
                        child: const Icon(Icons.fact_check_outlined, size: 18),
                      ),
                      label: Text(context.tr('reviewTitle')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _reviewCount > 0
                            ? const Color(0xFFB45309)
                            : Sky.deep,
                        side: BorderSide(
                          color: _reviewCount > 0
                              ? AppColors.warning
                              : Sky.line,
                        ),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                    ),
                    if (_levels.any((l) => l != 'choir'))
                      OutlinedButton.icon(
                        onPressed: () => Get.to(
                          () => UnitCashScreen(
                            choir: widget.choir,
                            levels: [
                              for (final l in _levels)
                                if (l != 'choir') l,
                            ],
                            initialLevel: _scope == 'choir' ? null : _scope,
                          ),
                        ),
                        icon: const Icon(
                          Icons.account_balance_outlined,
                          size: 18,
                        ),
                        label: Text(context.tr('ucTitle')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Sky.deep,
                          side: const BorderSide(color: Sky.line),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                        ),
                      ),
                    if (_levels.contains('choir'))
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Get.to(
                            () => SchedulesScreen(choir: widget.choir),
                          );
                          await _load();
                        },
                        icon: const Icon(Icons.autorenew, size: 18),
                        label: Text(context.tr('scTitleScreen')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Sky.deep,
                          side: const BorderSide(color: Sky.line),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                        ),
                      ),
                    if (_levels.contains('choir'))
                      OutlinedButton.icon(
                        onPressed: () => runChoirBackup(context, widget.choir),
                        icon: const Icon(Icons.inventory_2_outlined, size: 18),
                        label: Text(context.tr('bkTitle')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Sky.deep,
                          side: const BorderSide(color: Sky.line),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                        ),
                      ),
                    if (_levels.contains('choir'))
                      OutlinedButton.icon(
                        onPressed: () => Get.to(
                          () => ReceiptSetupScreen(choir: widget.choir),
                        ),
                        icon: const Icon(Icons.draw_outlined, size: 18),
                        label: Text(context.tr('rsTitle')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Sky.deep,
                          side: const BorderSide(color: Sky.line),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                        ),
                      ),
                    if (_levels.contains('choir'))
                      OutlinedButton.icon(
                        onPressed: () =>
                            Get.to(() => CashBookScreen(choir: widget.choir)),
                        icon: const Icon(Icons.menu_book_outlined, size: 18),
                        label: Text(context.tr('cbTitle')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Sky.deep,
                          side: const BorderSide(color: Sky.line),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => Get.to(
                        () => ArrearsScreen(
                          choir: widget.choir,
                          levels: _levels,
                          initialLevel: _scope,
                        ),
                      ),
                      icon: const Icon(Icons.hourglass_bottom, size: 18),
                      label: Text(context.tr('arrTitle')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Sky.deep,
                        side: const BorderSide(color: Sky.line),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Get.to(
                        () => YearStatementScreen.forTreasurer(
                          choir: widget.choir,
                        ),
                      ),
                      icon: const Icon(Icons.description_outlined, size: 18),
                      label: Text(context.tr('ysTitle')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Sky.deep,
                        side: const BorderSide(color: Sky.line),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Get.to(
                        () => TreasurerReportScreen(
                          choir: widget.choir,
                          levels: _levels,
                          initialLevel: _scope,
                        ),
                      ),
                      icon: const Icon(Icons.assessment_outlined, size: 18),
                      label: Text(context.tr('trTitle')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Sky.deep,
                        side: const BorderSide(color: Sky.line),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Get.to(
                        () => ContributionAuditScreen(choirId: widget.choir.id),
                      ),
                      icon: const Icon(Icons.history, size: 18),
                      label: Text(context.tr('ctHistory')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Sky.deep,
                        side: const BorderSide(color: Sky.line),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_isTreasurer) const ReminderStatusCard(),
          if (_levels.length > 1) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  context.tr('ctViewing'),
                  style: const TextStyle(color: Sky.mute),
                ),
                for (final l in _levels)
                  SkyChip(
                    label: scopeLevelLabel(context, l),
                    icon: Icons.account_tree_outlined,
                    selected: _scope == l,
                    onTap: () {
                      setState(() => _scope = l);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          _TotalsCard(
            title: context.tr('ctFromMembersTitle'),
            icon: Icons.person,
            balances: members,
            currency: currency,
            hero: true,
          ),
          if (hasChoirs)
            _TotalsCard(
              title: context.tr('ctFromChoirsTitle'),
              icon: Icons.groups,
              balances: choirs,
              currency: currency,
            ),
          if (_isTreasurer)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, size: 15, color: Sky.mute),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      context.tr('ctNoAutoAllocation'),
                      style: const TextStyle(fontSize: 12, color: Sky.mute),
                    ),
                  ),
                ],
              ),
            ),
          ContributionFilterChips(
            value: _filter,
            onChanged: (f) => setState(() => _filter = f),
            kinds: true,
          ),
          if (_isTreasurer) ...[
            const SizedBox(height: 12),
            SkyToggle<_View>(
              options: [
                SkyOption(
                  _View.contributions,
                  context.tr('ctContributions'),
                  Icons.volunteer_activism,
                ),
                SkyOption(
                  _View.members,
                  context.tr('ctByMember'),
                  Icons.person,
                ),
                if (hasChoirs)
                  SkyOption(
                    _View.choirs,
                    context.tr('ctByChoir'),
                    Icons.groups,
                  ),
              ],
              value: view,
              onChanged: (v) => setState(() => _view = v),
            ),
          ],
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey('$view$_filter$_scope${body.length}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: empty
                  ? [
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(
                          child: Column(
                            children: [
                              const Icon(
                                Icons.volunteer_activism,
                                size: 48,
                                color: Sky.soft,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                context.tr('ctNoContributions'),
                                style: const TextStyle(color: Sky.mute),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ]
                  : body,
            ),
          ),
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
        SkyCard(
          accent: _stateColor(b),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Sky.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${context.tr('ctDue')} ${formatMoney(b.due, b.currency)} · ${context.tr('ctPaid')} ${formatMoney(b.paid, b.currency)}',
                      style: const TextStyle(fontSize: 12, color: Sky.mute),
                    ),
                    const SizedBox(height: 8),
                    SkyProgress(
                      value: b.due <= 0 ? 0 : b.paid / b.due,
                      color: _stateColor(b),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                formatMoney(b.outstanding, b.currency),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: _stateColor(b),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Color _stateColor(PayableBalance b) => switch (b.state) {
    PayState.paid => AppColors.success,
    PayState.partial => AppColors.warning,
    PayState.unpaid =>
      b.isOverdue(DateTime.now()) ? AppColors.error : Sky.strong,
  };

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
      final overdue = mine.any((b) => b.isOverdue(DateTime.now()));
      out.add(
        SkyCard(
          onTap: () => _open(c),
          accent: !c.active
              ? Sky.line
              : t.due > 0 && t.outstanding == 0
              ? AppColors.success
              : overdue
              ? AppColors.error
              : Sky.main,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Sky.tint,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isChoirs ? Icons.groups : Icons.person,
                      color: Sky.deep,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: Sky.ink,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            context.tr(
                              c.kind == ContributionKind.monthly
                                  ? 'ctMonthly'
                                  : 'ctSpecial',
                            ),
                            if (c.dueDate != null) fmt.format(c.dueDate!),
                            '${mine.length} ${context.tr(isChoirs ? 'ctChoirsShort' : 'ctMembersShort')}',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 12, color: Sky.mute),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatMoney(t.outstanding, c.currency),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: t.outstanding > 0
                              ? Sky.deep
                              : AppColors.success,
                        ),
                      ),
                      Text(
                        context.tr('ctOutstanding'),
                        style: const TextStyle(fontSize: 10, color: Sky.mute),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SkyProgress(
                value: t.due <= 0 ? 0 : t.paid / t.due,
                color: t.due > 0 && t.outstanding == 0
                    ? AppColors.success
                    : Sky.main,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _badge(
                    scopeLevelLabel(context, c.scopeLevel),
                    Sky.tint,
                    Sky.deep,
                  ),
                  if (!c.active)
                    _badge(
                      context.tr('ctCancelled'),
                      AppColors.error.withValues(alpha: 0.12),
                      AppColors.error,
                    ),
                  if (overdue && c.active)
                    _badge(
                      context.tr('ctOverdue'),
                      AppColors.error.withValues(alpha: 0.12),
                      AppColors.error,
                    ),
                  if (unpaid > 0)
                    _badge(
                      '$unpaid ${context.tr('ctNotFullyPaid')}',
                      AppColors.warning.withValues(alpha: 0.14),
                      const Color(0xFFB45309),
                    ),
                ],
              ),
            ],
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

  Widget _badge(String text, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
    ),
  );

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
        SkyCard(
          onTap: () => _showMember(id, byMember[id]!),
          accent: (summaries[id]?.outstanding ?? 0) > 0
              ? Sky.main
              : AppColors.success,
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: Sky.tint,
                foregroundColor: Sky.deep,
                child: Text(
                  (_names[id] ?? '?').trim().isEmpty
                      ? '?'
                      : (_names[id]!).trim()[0].toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _names[id] ?? '-',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Sky.ink,
                      ),
                    ),
                    Text(
                      '${context.tr('ctMonthly')}: ${formatMoney(summaries[id]?.monthly.outstanding ?? 0, currency)} · ${context.tr('ctSpecial')}: ${formatMoney(summaries[id]?.special.outstanding ?? 0, currency)}',
                      style: const TextStyle(fontSize: 12, color: Sky.mute),
                    ),
                  ],
                ),
              ),
              Text(
                formatMoney(summaries[id]?.outstanding ?? 0, currency),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: (summaries[id]?.outstanding ?? 0) > 0
                      ? Sky.deep
                      : AppColors.success,
                ),
              ),
            ],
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
            return SkyCard(
              accent: t.outstanding > 0 ? Sky.main : AppColors.success,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.groups, color: Sky.deep),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          byChoir[id]!.first.choirName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Sky.ink,
                          ),
                        ),
                      ),
                      Text(
                        formatMoney(t.outstanding, currency),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: t.outstanding > 0
                              ? Sky.deep
                              : AppColors.success,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SkyProgress(value: t.due <= 0 ? 0 : t.paid / t.due),
                  const SizedBox(height: 4),
                  Text(
                    '${context.tr('ctDue')} ${formatMoney(t.due, currency)} · ${context.tr('ctPaid')} ${formatMoney(t.paid, currency)}',
                    style: const TextStyle(fontSize: 12, color: Sky.mute),
                  ),
                ],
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
    required this.icon,
    required this.balances,
    required this.currency,
    this.hero = false,
  });

  final String title;
  final IconData icon;
  final List<PayableBalance> balances;
  final String currency;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    ContributionTotals of(ContributionKind? k) =>
        totalsByCurrency(balances, kind: k)[currency] ??
        const ContributionTotals();
    final all = of(null);
    final share = all.due <= 0 ? 0.0 : all.paid / all.due;

    Widget kindRow(String label, ContributionTotals t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          SizedBox(
            width: 74,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Sky.mute),
            ),
          ),
          Expanded(
            child: Text(
              '${formatMoney(t.due, currency)}  ·  ${formatMoney(t.paid, currency)}  ·  ${formatMoney(t.outstanding, currency)}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Sky.ink,
              ),
            ),
          ),
        ],
      ),
    );

    return SkyCard(
      gradient: hero ? Sky.hero : null,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Sky.deep),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Sky.ink,
                  ),
                ),
              ),
              Text(
                '${(share * 100).round()}%',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Sky.deep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: all.outstanding),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => SkyStat(
              label: context.tr('ctOutstanding'),
              value: formatMoney(v, currency),
              color: Sky.ink,
              big: true,
            ),
          ),
          const SizedBox(height: 10),
          SkyProgress(value: share, color: Sky.strong, height: 10),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SkyStat(
                  label: context.tr('ctTotalDue'),
                  value: formatMoney(all.due, currency),
                ),
              ),
              Expanded(
                child: SkyStat(
                  label: context.tr('ctTotalPaid'),
                  value: formatMoney(all.paid, currency),
                  color: AppColors.success,
                ),
              ),
            ],
          ),
          const Divider(height: 22, color: Sky.line),
          kindRow(context.tr('ctMonthly'), of(ContributionKind.monthly)),
          kindRow(context.tr('ctSpecial'), of(ContributionKind.special)),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              context.tr('ctColumnsNote'),
              style: const TextStyle(fontSize: 10, color: Sky.mute),
            ),
          ),
        ],
      ),
    );
  }
}
