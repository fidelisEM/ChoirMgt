import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../services/claim_service.dart';
import '../../services/contribution_service.dart';
import '../../services/finance_service.dart';
import '../../services/member_service.dart';
import '../../services/payment_info_service.dart';
import '../../services/sheet_export.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/currency_utils.dart';
import '../../utils/handover_sheet.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import '../members/members_list_screen.dart';
import 'backup_action.dart';
import 'cash_book_screen.dart';
import 'claims_queue_screen.dart';
import 'payment_review_screen.dart';

/// Helps a treasurer hand over: what is still open (reports waiting, payments
/// to review, a cash book not closed), who holds access, a copy of everything
/// and a one-page handover sheet, and a note in the audit trail that the
/// handover happened. It changes nothing by itself.
class HandoverScreen extends StatefulWidget {
  const HandoverScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<HandoverScreen> createState() => _HandoverScreenState();
}

class _HandoverScreenState extends State<HandoverScreen> {
  final _finance = FinanceService();
  final _note = TextEditingController();
  HandoverSummary? _summary;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  List<String> _treasurers(List<Map<String, dynamic>> members) {
    final out = <String>[];
    for (final m in members) {
      var meta = m['metadata'];
      if (meta is String) {
        try {
          meta = jsonDecode(meta);
        } catch (_) {
          meta = null;
        }
      }
      final position = meta is Map ? '${meta['position'] ?? ''}' : '';
      if (!position.toLowerCase().contains('treasurer')) continue;
      final name =
          '${(m['users'] as Map?)?['full_name'] ?? m['registration_number'] ?? ''}';
      out.add('$name · $position');
    }
    return out;
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final choirId = widget.choir.id;
    final contributions = ContributionService();
    final members = await MemberService().getChoirMembersWithUserInfo(choirId);
    final outstanding = await contributions.outstandingByCurrency(choirId);
    final review = await contributions.reviewItems();
    final waiting = await ClaimService().waitingCount();
    final schedules = await contributions.schedules(choirId);
    final methods = await PaymentInfoService().methods(choirId);

    final today = DateTime.now();
    final currencies = {
      ...outstanding.keys,
      CurrencyUtils.getDefaultCurrency(),
    };
    final cash = <String, double>{};
    DateTime? lastClosed;
    for (final c in currencies) {
      final result = await _finance.cashBook(
        choirId: choirId,
        currency: c,
        from: DateTime(today.year, today.month),
        to: today,
      );
      final book = result.book;
      if (book == null) continue;
      if (book.lastClosed != null &&
          (lastClosed == null || book.lastClosed!.isAfter(lastClosed))) {
        lastClosed = book.lastClosed;
      }
      if (book.closingBalance != 0 ||
          book.hasOpening ||
          book.entries.isNotEmpty) {
        cash[c] = book.closingBalance;
      }
    }

    if (!mounted) return;
    setState(() {
      _summary = HandoverSummary(
        choirName: widget.choir.name,
        date: today,
        treasurers: _treasurers(members),
        outstanding: outstanding,
        cashBalances: cash,
        lastClosed: lastClosed,
        waitingReports: waiting,
        paymentsToReview: review.length,
        schedules: [
          for (final s in schedules)
            if (s.active) s.title,
        ],
        paymentMethods: [
          for (final m in methods)
            [m.title, m.number].where((x) => x.isNotEmpty).join(' '),
        ],
      );
      _loading = false;
    });
  }

  Future<void> _open(Widget screen) async {
    await Get.to(() => screen);
    if (mounted) await _load();
  }

  Future<void> _export(String kind) async {
    final s = _summary;
    if (s == null) return;
    final title = '${context.tr('hoTitle')}: ${s.choirName}';
    final day = DateFormat('d MMM y').format(s.date);
    final saved = await saveSections(
      kind: kind,
      fileName: 'handover_${DateFormat('yyyyMMdd').format(s.date)}',
      title: title,
      subtitle: '${s.choirName} · $day',
      period: day,
      currency: s.outstanding.keys.join(', '),
      sections: handoverSections(s, context.tr),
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

  Future<void> _record() async {
    setState(() => _saving = true);
    final error = await _finance.recordHandover(
      widget.choir.id,
      _note.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error == null ? AppColors.success : AppColors.error,
        content: Text(error ?? context.tr('hoRecorded')),
      ),
    );
    if (error == null) _note.clear();
  }

  Widget _item({
    required bool ok,
    required String text,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    return SkyCard(
      accent: ok ? AppColors.success : AppColors.warning,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_outline : Icons.error_outline,
            color: ok ? AppColors.success : AppColors.warning,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
          TextButton(onPressed: onTap, child: Text(actionLabel)),
        ],
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w800, color: Sky.ink),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('hoTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: _loading || s == null
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      context.tr('hoHelp'),
                      style: const TextStyle(color: Sky.mute, fontSize: 12),
                    ),
                    _heading(context.tr('hoBefore')),
                    _item(
                      ok: s.waitingReports == 0,
                      text: s.waitingReports == 0
                          ? context.tr('hoNoReports')
                          : '${s.waitingReports} ${context.tr('hoReportsWaiting')}',
                      actionLabel: context.tr('hoOpen'),
                      onTap: () => _open(const ClaimsQueueScreen()),
                    ),
                    _item(
                      ok: s.paymentsToReview == 0,
                      text: s.paymentsToReview == 0
                          ? context.tr('hoNoReview')
                          : '${s.paymentsToReview} ${context.tr('hoPaymentsToReview')}',
                      actionLabel: context.tr('hoOpen'),
                      onTap: () => _open(const PaymentReviewScreen()),
                    ),
                    _item(
                      ok: !handoverAttention(s).contains('hoCashNotClosed'),
                      text: s.lastClosed == null
                          ? context.tr('hoNeverClosed')
                          : '${context.tr('hoCashClosedTo')}: ${DateFormat('d MMM y').format(s.lastClosed!)}',
                      actionLabel: context.tr('hoOpen'),
                      onTap: () => _open(CashBookScreen(choir: widget.choir)),
                    ),
                    _heading(context.tr('hoAccess')),
                    SkyCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (s.treasurers.isEmpty)
                            Text(context.tr('hoNoTreasurer'))
                          else
                            for (final t in s.treasurers) Text(t),
                          const SizedBox(height: 6),
                          Text(
                            context.tr('hoAccessHelp'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Sky.mute,
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => _open(const MembersListScreen()),
                              icon: const Icon(
                                Icons.manage_accounts_outlined,
                                size: 18,
                              ),
                              label: Text(context.tr('hoChangeAccess')),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _heading(context.tr('hoCopies')),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        SkyButton(
                          icon: Icons.inventory_2_outlined,
                          label: context.tr('bkTitle'),
                          onPressed: () =>
                              runChoirBackup(context, widget.choir),
                        ),
                        PopupMenuButton<String>(
                          onSelected: _export,
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'pdf',
                              child: Text(context.tr('trExportPdf')),
                            ),
                            PopupMenuItem(
                              value: 'xlsx',
                              child: Text(context.tr('ctExportExcel')),
                            ),
                            PopupMenuItem(
                              value: 'csv',
                              child: Text(context.tr('ctExportCsv')),
                            ),
                          ],
                          child: IgnorePointer(
                            child: OutlinedButton.icon(
                              onPressed: () {},
                              icon: const Icon(
                                Icons.description_outlined,
                                size: 18,
                              ),
                              label: Text(context.tr('hoSheet')),
                            ),
                          ),
                        ),
                      ],
                    ),
                    _heading(context.tr('hoRecord')),
                    TextField(
                      controller: _note,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: context.tr('hoNote'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SkyButton(
                      expand: true,
                      icon: Icons.handshake_outlined,
                      label: _saving
                          ? context.tr('exSaving')
                          : context.tr('hoRecordButton'),
                      onPressed: _saving ? null : _record,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
      ),
    );
  }
}
