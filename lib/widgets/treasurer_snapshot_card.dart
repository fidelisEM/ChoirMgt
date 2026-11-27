import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../models/treasurer_report_model.dart';
import '../screens/payments/add_expense_screen.dart';
import '../screens/payments/cash_book_screen.dart';
import '../screens/payments/payment_review_screen.dart';
import '../screens/payments/treasurer_report_screen.dart';
import '../services/contribution_service.dart';
import '../services/finance_service.dart';
import '../services/treasurer_report_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import '../utils/member_summaries.dart';
import '../utils/report_period.dart';
import '../utils/treasurer_snapshot.dart';
import 'contribution_ui.dart';

/// The treasurer's first look at the month: money received, what is still
/// owed and by whom, what is due soon, payments waiting for review and the
/// cash in hand, with one tap to record a payment or an expense. Shows
/// nothing to someone who is not a treasurer of [choir].
class TreasurerSnapshotCard extends StatefulWidget {
  const TreasurerSnapshotCard({
    super.key,
    required this.choir,
    required this.onRecordPayment,
  });

  final ChoirModel choir;
  final VoidCallback onRecordPayment;

  @override
  State<TreasurerSnapshotCard> createState() => _TreasurerSnapshotCardState();
}

class _TreasurerSnapshotCardState extends State<TreasurerSnapshotCard> {
  List<String> _levels = [];
  TreasurerReport? _report;
  String? _currency;
  double? _cash;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TreasurerSnapshotCard old) {
    super.didUpdateWidget(old);
    if (old.choir.id != widget.choir.id) {
      _currency = null;
      _load();
    }
  }

  Future<void> _load() async {
    final choirId = widget.choir.id;
    final levels = await ContributionService().scopeLevelsFor(choirId);
    if (levels.isEmpty) {
      if (mounted) {
        setState(() => _levels = []);
      }
      return;
    }
    final range = periodRange(ReportPeriod.thisMonth, DateTime.now());
    final level = levels.contains('choir') ? 'choir' : levels.first;
    final result = await TreasurerReportService().load(
      anchorChoir: choirId,
      level: level,
      from: range.from,
      to: range.to,
    );
    final report = result.report;
    final currency =
        _currency ??
        (report == null ? null : TreasurerSnapshot.mainCurrency(report));
    double? cash;
    if (levels.contains('choir') && currency != null) {
      final book = await FinanceService().cashBook(
        choirId: choirId,
        currency: currency,
        from: range.from,
        to: range.to,
      );
      cash = book.book?.closingBalance;
    }
    if (!mounted) return;
    setState(() {
      _levels = levels;
      _report = report;
      _currency = currency;
      _cash = cash;
    });
  }

  Future<void> _open(Widget screen) async {
    await Get.to(() => screen);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    if (_levels.isEmpty || report == null) return const SizedBox.shrink();
    final cur = _currency ?? 'TZS';
    final s = TreasurerSnapshot.from(report, cur, DateTime.now());
    final month = DateFormat('MMMM y').format(DateTime.now());
    Widget title(String text) => Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w800, color: Sky.ink),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkyCard(
            gradient: Sky.hero,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: title('${context.tr('tdTitle')} · $month')),
                    if (s.currencies.length > 1)
                      for (final c in s.currencies)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: SkyChip(
                            label: c,
                            selected: c == cur,
                            onTap: () {
                              setState(() => _currency = c);
                              _load();
                            },
                          ),
                        ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 24,
                  runSpacing: 12,
                  children: [
                    SkyStat(
                      label: context.tr('tdReceived'),
                      value: formatMoney(s.received, cur),
                      color: AppColors.success,
                      big: true,
                    ),
                    SkyStat(
                      label: context.tr('tdStillOwed'),
                      value: formatMoney(s.owed, cur),
                      color: s.owed > 0 ? AppColors.error : AppColors.success,
                      big: true,
                    ),
                    if (_cash != null)
                      SkyStat(
                        label: context.tr('tdCash'),
                        value: formatMoney(_cash!, cur),
                        big: true,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SkyProgress(value: s.collectedShare, height: 10),
                const SizedBox(height: 4),
                Text(
                  '${context.tr('trCollected')}: ${(s.collectedShare * 100).round()}%'
                  '${s.notCounted > 0 ? '  ·  ${context.tr('trNotCounted')}: ${formatMoney(s.notCounted, cur)}' : ''}',
                  style: const TextStyle(fontSize: 12, color: Sky.mute),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SkyButton(
                      icon: Icons.add_card,
                      label: context.tr('recordPayment'),
                      onPressed: widget.onRecordPayment,
                    ),
                    if (_levels.contains('choir'))
                      OutlinedButton.icon(
                        onPressed: () => _open(
                          AddExpenseScreen(choir: widget.choir, currency: cur),
                        ),
                        icon: const Icon(Icons.north_east, size: 18),
                        label: Text(context.tr('exNew')),
                      ),
                    if (_levels.contains('choir'))
                      OutlinedButton.icon(
                        onPressed: () =>
                            _open(CashBookScreen(choir: widget.choir)),
                        icon: const Icon(Icons.menu_book_outlined, size: 18),
                        label: Text(context.tr('cbTitle')),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _open(
                        TreasurerReportScreen(
                          choir: widget.choir,
                          levels: _levels,
                        ),
                      ),
                      icon: const Icon(Icons.assessment_outlined, size: 18),
                      label: Text(context.tr('trTitle')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (s.reviewCount > 0)
            SkyCard(
              accent: AppColors.warning,
              onTap: () => _open(const PaymentReviewScreen()),
              child: Row(
                children: [
                  const Icon(
                    Icons.fact_check_outlined,
                    color: Color(0xFFB45309),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${s.reviewCount} ${context.tr('trToReview')}: ${formatMoney(s.reviewAmount, cur)}',
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          if (s.dueSoon.isNotEmpty)
            SkyCard(
              accent: s.overdue > 0 ? AppColors.error : AppColors.warning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title(context.tr('tdDueSoon')),
                  const SizedBox(height: 6),
                  for (final c in s.dueSoon.take(4))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              c.title,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${DateFormat('d MMM').format(c.dueDate!)} · ${formatMoney(c.outstanding, cur)}',
                            style: TextStyle(
                              fontSize: 12,
                              color:
                                  c.dueDate!.isBefore(
                                    DateTime(
                                      DateTime.now().year,
                                      DateTime.now().month,
                                      DateTime.now().day,
                                    ),
                                  )
                                  ? AppColors.error
                                  : Sky.mute,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (s.topOwing.isNotEmpty)
            SkyCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  title(context.tr('trMembersOwing')),
                  const SizedBox(height: 6),
                  for (final o in s.topOwing)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              o.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            formatMoney(o.outstanding, cur),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
