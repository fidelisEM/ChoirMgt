import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../services/my_records_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/page_column.dart';
import '../../models/models.dart';
import '../../services/export_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/request_dialog.dart';

class _Loaded {
  const _Loaded(this.rows, this.balance);

  final List<Map<String, dynamic>> rows;
  final double balance;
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

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_Loaded> _load() async {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    final choirId = context.read<ChoirController>().selectedChoir?.id;
    final service = MyRecordsService();
    final rows = await service.payments(userId);
    final balance = await service.outstandingBalance(userId, choirId);
    return _Loaded(rows, balance);
  }

  Future<void> _downloadStatement(
    _Loaded data,
    ContributionSummary summary,
  ) async {
    final user = context.read<AuthController>().currentUser;
    final choir = context.read<ChoirController>().selectedChoir;
    final saved = await ExportService().exportMemberStatement(
      memberName: user?.fullName ?? '',
      choirName: choir?.name ?? '',
      currency: summary.currency,
      payments: data.rows,
      totalPaid: summary.totalPaid,
      outstanding: data.balance,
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
              final data = snapshot.data ?? const _Loaded([], 0);
              final summary = ContributionSummary.fromRows(data.rows);
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    ContributionStats(summary: summary, balance: data.balance),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _downloadStatement(data, summary),
                        icon: const Icon(Icons.download, size: 18),
                        label: Text(context.tr('reqDownloadStatement')),
                      ),
                    ),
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
                    if (data.rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            context.tr('portalContributionsNone'),
                            style: const TextStyle(color: AppColors.gray500),
                          ),
                        ),
                      ),
                    for (final row in data.rows)
                      _PaymentTile(
                        row: row,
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
  const _PaymentTile({required this.row, required this.onReport});

  final Map<String, dynamic> row;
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
