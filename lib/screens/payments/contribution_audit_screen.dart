import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// The record of who created, changed, allocated or voided what, newest first.
class ContributionAuditScreen extends StatefulWidget {
  const ContributionAuditScreen({super.key, required this.choirId});
  final String choirId;

  @override
  State<ContributionAuditScreen> createState() =>
      _ContributionAuditScreenState();
}

class _ContributionAuditScreenState extends State<ContributionAuditScreen> {
  final _service = ContributionService();
  List<Map<String, dynamic>>? _rows;
  Map<String, String> _names = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await _service.audit(widget.choirId, limit: 100);
    final ids = {
      for (final r in rows)
        if (r['actor'] != null) r['actor'] as String,
    };
    final names = await _service.userNames(ids.toList());
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _names = names;
    });
  }

  /// A short, plain description of one entry.
  String _describe(Map<String, dynamic> row) {
    final action = '${row['action']}';
    final entity = '${row['entity']}';
    final details = (row['details'] as Map?) ?? {};
    final after =
        (action == 'update' ? details['after'] : details) as Map? ?? {};
    final before = (action == 'update' ? details['before'] : null) as Map?;
    String money(Object? v) => formatMoney(((v ?? 0) as num).toDouble(), 'TZS');

    // Reversals, corrections, moves and reviews carry the reason they were
    // given.
    final why = '${details['reason'] ?? details['note'] ?? ''}';
    String withReason(String text) => why.isEmpty ? text : '$text — $why';
    switch (action) {
      case 'reverse':
        return withReason(
          '${context.tr('auReversed')}: ${money(details['amount'])}',
        );
      case 'correct':
        return withReason(
          '${context.tr('auCorrected')}: ${money(details['old_amount'])} → ${money(details['new_amount'])}',
        );
      case 'reallocate':
        return withReason(
          '${context.tr('auMoved')}: ${money(details['amount'])}',
        );
      case 'unallocate':
        return withReason(
          '${context.tr('auAllocationRemoved')}: ${money(details['amount'])}',
        );
      case 'review':
        return withReason(context.tr('auReviewed'));
    }

    switch (entity) {
      case 'contributions':
        if (action == 'insert') {
          return '${context.tr('auCreated')}: ${after['title'] ?? ''}';
        }
        if (action == 'update' && before?['status'] != after['status']) {
          return '${context.tr(after['status'] == 'cancelled' ? 'auCancelled' : 'auReactivated')}: ${after['title'] ?? ''}';
        }
        return action == 'delete'
            ? '${context.tr('auDeleted')}: ${after['title'] ?? ''}'
            : '${context.tr('auUpdated')}: ${after['title'] ?? ''}';
      case 'contribution_assignments':
      case 'contribution_choir_assignments':
        if (action == 'insert') {
          return '${context.tr('auAdded')}: ${money(after['amount_due'])}';
        }
        if (action == 'update') {
          return '${context.tr('auAmountChanged')}: ${money(before?['amount_due'])} → ${money(after['amount_due'])}';
        }
        return '${context.tr('auRemoved')}: ${money(after['amount_due'])}';
      case 'payment_allocations':
        return action == 'insert'
            ? '${context.tr('auAllocated')}: ${money(after['amount'])}'
            : '${context.tr('auAllocationRemoved')}: ${money(after['amount'])}';
      case 'choir_contribution_payments':
        if (action == 'update' && after['status'] == 'voided') {
          return '${context.tr('auChoirPaymentVoided')}: ${money(after['amount'])}';
        }
        return '${context.tr('auChoirPayment')}: ${money(after['amount'])}';
    }
    return '$action $entity';
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('ctHistory')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: rows == null
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : rows.isEmpty
            ? Center(child: Text(context.tr('ctNoHistory')))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final r in rows)
                      SkyCard(
                        accent: switch ('${r['action']}') {
                          'delete' => AppColors.error,
                          'update' => AppColors.warning,
                          _ => Sky.main,
                        },
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _describe(r),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Sky.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                _names[r['actor']] ?? context.tr('ctSomeone'),
                                DateFormat('d MMM y, HH:mm').format(
                                  DateTime.parse(
                                    '${r['created_at']}',
                                  ).toLocal(),
                                ),
                              ].join(' · '),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Sky.mute,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}
