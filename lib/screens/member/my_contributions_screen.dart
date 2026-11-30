import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/contribution_model.dart';
import '../../services/my_records_service.dart';
import '../../services/receipt_service.dart';
import '../../widgets/payment_info_card.dart';
import '../payments/my_claims_screen.dart';
import '../payments/receipt_actions.dart';
import '../payments/year_statement_screen.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/page_column.dart';
import '../../models/models.dart';
import '../../services/export_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/request_dialog.dart';
import '../../widgets/ui_kit.dart';

class _Loaded {
  const _Loaded(this.rows, this.balances, this.counted);

  final List<Map<String, dynamic>> rows;
  final List<ContributionBalance> balances;

  /// How much of each payment was counted towards a contribution, by id.
  final Map<String, double> counted;

  List<String> get currencies => {
    for (final r in rows) (r['currency'] ?? 'TZS') as String,
    for (final b in balances) b.currency,
  }.toList()..sort();
}

/// A member's own money: what they have paid, what is pending or owed, and
/// every payment recorded for them. They can look but not change anything.
class MyContributionsScreen extends StatefulWidget {
  const MyContributionsScreen({super.key});

  @override
  State<MyContributionsScreen> createState() => _MyContributionsScreenState();
}

class _MyContributionsScreenState extends State<MyContributionsScreen> {
  late Future<_Loaded> _data;
  String? _currency;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_Loaded> _load() async {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    final service = MyRecordsService();
    final rows = await service.payments(userId);
    final balances = await service.myBalances(userId);
    final counted = await service.countedByPayment([
      for (final r in rows) r['id'] as String,
    ]);
    return _Loaded(rows, balances, counted);
  }

  Future<void> _openClaims() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const MyClaimsScreen()));
  }

  Future<void> _openStatement() async {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    final memberships = await MyRecordsService().myMemberships(userId);
    if (!mounted) return;
    if (memberships.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('ysNoMembership'))));
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => YearStatementScreen.mine(
          fixed: [
            for (final m in memberships)
              StatementSubject(
                kind: 'member',
                id: m.memberId,
                label: m.choirName,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReceipt(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    final existing = await ReceiptService().get(id, isChoir: false);
    if (!mounted) return;
    if (existing.data == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('myNoReceiptYet'))));
      return;
    }
    await showReceiptSheet(context, paymentId: id, isChoir: false);
  }

  Future<void> _downloadStatement(
    _Loaded data,
    ContributionSummary summary,
    double owed,
  ) async {
    final user = context.read<AuthController>().currentUser;
    final choir = context.read<ChoirController>().selectedChoir;
    final saved = await ExportService().exportMemberStatement(
      memberName: user?.fullName ?? '',
      choirName: choir?.name ?? '',
      currency: summary.currency,
      payments: data.rows,
      totalPaid: summary.totalPaid,
      outstanding: owed,
    );
    if (!mounted) return;
    if (saved == null)
      Helpers.showErrorSnackbar(context.tr('reqStatementFailed'));
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _data = next);
    await next;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('portalMyContributions'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: FutureBuilder<_Loaded>(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = snapshot.data ?? const _Loaded([], [], {});
              final currencies = data.currencies;
              final currency = currencies.contains(_currency)
                  ? _currency!
                  : (currencies.isEmpty ? 'TZS' : currencies.first);
              final rows = [
                for (final r in data.rows)
                  if (((r['currency'] ?? 'TZS') as String) == currency) r,
              ];
              final mine = [
                for (final b in data.balances)
                  if (b.currency == currency && b.active) b,
              ];
              final owed = mine.fold<double>(0, (s, b) => s + b.outstanding);
              final summary = ContributionSummary.fromRows(rows);
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (currencies.length > 1)
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final c in currencies)
                            ChoiceChip(
                              label: Text(c),
                              selected: c == currency,
                              onSelected: (_) => setState(() => _currency = c),
                            ),
                        ],
                      ),
                    ContributionStats(summary: summary, balance: owed),
                    if (context.read<ChoirController>().selectedChoir != null)
                      PaymentInfoCard(
                        choirId: context
                            .read<ChoirController>()
                            .selectedChoir!
                            .id,
                      ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _openClaims,
                        icon: const Icon(Icons.send_outlined, size: 18),
                        label: Text(context.tr('clMine')),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _openStatement,
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: Text(context.tr('ysTitle')),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () =>
                            _downloadStatement(data, summary, owed),
                        icon: const Icon(Icons.download, size: 18),
                        label: Text(context.tr('reqDownloadStatement')),
                      ),
                    ),
                    if (data.balances.any((b) => b.active)) ...[
                      const SizedBox(height: 20),
                      _Title(context.tr('myAskedToPay')),
                      const SizedBox(height: 8),
                      if (mine.isEmpty)
                        EmptyState(
                          icon: Icons.check_circle_outline,
                          text: context.tr('myNothingInCurrency'),
                        ),
                      for (final b in mine) BalanceTile(balance: b),
                    ],
                    if (summary.byType.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _Title(context.tr('portalContributionsByType')),
                      const SizedBox(height: 8),
                      for (final entry in summary.byType.entries)
                        _Line(
                          label: _typeLabel(context, entry.key),
                          value: formatMoney(entry.value, summary.currency),
                        ),
                    ],
                    const SizedBox(height: 20),
                    _Title(context.tr('portalPaymentHistory')),
                    const SizedBox(height: 8),
                    if (rows.isEmpty)
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        text: context.tr('portalContributionsNone'),
                      ),
                    for (final row in rows)
                      _PaymentTile(
                        row: row,
                        counted: data.counted[row['id']] ?? 0,
                        onReceipt: () => _openReceipt(row),
                        onReport: () => showRequestDialog(
                          context,
                          title: context.tr('reqReportPayment'),
                          hint: context.tr('reqReportPaymentHint'),
                          type: MemberRequestType.paymentCorrection,
                          choirId: row['choir_id'] as String?,
                          refId: row['id'] as String?,
                          subject:
                              '${(row['description'] ?? '')} ${formatMoney((row['amount'] as num?)?.toDouble() ?? 0, (row['currency'] ?? 'TZS') as String)}',
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

String _typeLabel(BuildContext context, String type) {
  switch (type) {
    case 'monthly':
      return context.tr('portalTypeMonthly');
    case 'registration':
      return context.tr('portalTypeRegistration');
    case 'quarterly':
      return context.tr('portalTypeQuarterly');
    case 'annual':
      return context.tr('portalTypeAnnual');
    case 'special':
      return context.tr('portalTypeSpecial');
    default:
      return context.tr('portalTypeOther');
  }
}

/// Total paid, pending and outstanding balance for one member.
class ContributionStats extends StatelessWidget {
  const ContributionStats({
    super.key,
    required this.summary,
    required this.balance,
  });

  final ContributionSummary summary;
  final double balance;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('portalTotalPaid'),
            style: const TextStyle(color: AppColors.gray500),
          ),
          const SizedBox(height: 4),
          Text(
            formatMoney(summary.totalPaid, summary.currency),
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: AppColors.success,
            ),
          ),
          const Divider(height: 24),
          _Line(
            label: context.tr('portalOutstanding'),
            value: formatMoney(balance, summary.currency),
            valueColor: balance > 0 ? AppColors.error : AppColors.gray800,
          ),
          if (summary.pending > 0)
            _Line(
              label: context.tr('portalPending'),
              value: formatMoney(summary.pending, summary.currency),
              valueColor: AppColors.warning,
            ),
        ],
      ),
    );
  }
}

/// One thing the member was asked to pay: how much is asked, how much has
/// been counted, and whether it is overdue.
class BalanceTile extends StatelessWidget {
  const BalanceTile({required this.balance});

  final ContributionBalance balance;

  @override
  Widget build(BuildContext context) {
    final b = balance;
    final overdue = b.isOverdue(DateTime.now());
    final done = b.state == PayState.paid;
    final color = done
        ? AppColors.success
        : overdue
        ? AppColors.error
        : AppColors.warning;
    final label = done
        ? context.tr('myStatePaid')
        : overdue
        ? context.tr('myStateOverdue')
        : b.state == PayState.partial
        ? context.tr('myStatePartial')
        : context.tr('myStateUnpaid');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  b.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray800,
                  ),
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: b.due <= 0 ? 1 : (b.paid / b.due).clamp(0, 1).toDouble(),
              minHeight: 8,
              color: color,
              backgroundColor: AppColors.gray100,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${context.tr('myPaidOf')} ${formatMoney(b.paid, b.currency)} / ${formatMoney(b.due, b.currency)}'
            '${b.dueDate == null ? '' : '  ·  ${context.tr('myDueOn')} ${DateFormat.yMMMd().format(b.dueDate!)}'}',
            style: const TextStyle(color: AppColors.gray500, fontSize: 13),
          ),
          if (!done)
            Text(
              '${context.tr('portalOutstanding')}: ${formatMoney(b.outstanding, b.currency)}',
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontWeight: FontWeight.w600,
      color: AppColors.gray800,
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.gray500),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.gray800,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({
    required this.row,
    required this.counted,
    required this.onReceipt,
    required this.onReport,
  });

  final Map<String, dynamic> row;
  final double counted;
  final VoidCallback onReceipt;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final amount = (row['amount'] as num?)?.toDouble() ?? 0;
    final currency = (row['currency'] ?? 'TZS') as String;
    final date = DateTime.tryParse((row['payment_date'] ?? '') as String);
    final description = (row['description'] ?? '') as String;
    final reference = (row['reference'] ?? '') as String;
    final status = (row['status'] ?? 'completed') as String;
    final (label, color) = switch (status) {
      'completed' => (context.tr('portalStatusPaid'), AppColors.success),
      'pending' => (context.tr('portalPending'), AppColors.warning),
      'refunded' => (context.tr('portalStatusRefunded'), AppColors.gray500),
      _ => (context.tr('portalStatusFailed'), AppColors.error),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  description.isEmpty
                      ? _typeLabel(context, (row['type'] ?? 'other') as String)
                      : description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray800,
                  ),
                ),
                Text(
                  [
                    if (date != null) DateFormat.yMMMd().format(date),
                    if (reference.isNotEmpty) '#$reference',
                  ].join('  ·  '),
                  style: const TextStyle(
                    color: AppColors.gray500,
                    fontSize: 13,
                  ),
                ),
                if (status == 'completed' && amount > 0)
                  Text(
                    counted >= amount
                        ? context.tr('myAllCounted')
                        : counted > 0
                        ? '${context.tr('myCounted')}: ${formatMoney(counted, currency)}'
                        : context.tr('myNotCountedYet'),
                    style: TextStyle(
                      fontSize: 12,
                      color: counted >= amount
                          ? AppColors.success
                          : AppColors.gray500,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatMoney(amount, currency),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.gray800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (status == 'completed')
            IconButton(
              tooltip: context.tr('myReceipt'),
              icon: const Icon(Icons.receipt_long_outlined, size: 20),
              color: AppColors.primary,
              onPressed: onReceipt,
            ),
          IconButton(
            tooltip: context.tr('reqReportProblem'),
            icon: const Icon(Icons.flag_outlined, size: 20),
            color: AppColors.gray400,
            onPressed: onReport,
          ),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(16),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ],
);
