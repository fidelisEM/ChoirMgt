import '../../widgets/dashboard/dash_palette.dart';
import 'package:flutter/material.dart';

import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import 'allocate_payment_dialog.dart';
import 'reason_dialog.dart';
import 'receipt_actions.dart';

/// Payments recorded for a contribution that still have money counted towards
/// nothing: an overpayment, or a payment in another currency. Each is kept
/// until someone allocates it to a contribution or marks it reviewed with a
/// note. Member payments and choir payments are listed apart and never mixed.
class PaymentReviewScreen extends StatefulWidget {
  const PaymentReviewScreen({super.key});

  @override
  State<PaymentReviewScreen> createState() => _PaymentReviewScreenState();
}

class _PaymentReviewScreenState extends State<PaymentReviewScreen> {
  final _service = ContributionService();
  List<ReviewItem>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await _service.reviewItems();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _allocate(ReviewItem i) async {
    final payment = PaymentWithRoom(
      id: i.paymentId,
      amount: i.amount,
      remaining: i.unallocated,
      currency: i.currency,
      date: null,
      description: '',
    );
    final done = await showAllocateDialog(
      context,
      payment: payment,
      memberId: i.isChoir ? null : i.memberId,
      choirIdForPayment: i.isChoir ? i.choirId : null,
    );
    if (done) await _load();
  }

  Future<void> _reviewed(ReviewItem i) async {
    final note = await askReason(
      context,
      title: context.tr('histReviewTitle'),
      message: context.tr('histReviewBody'),
    );
    if (note == null || !mounted) return;
    final error = i.isChoir
        ? await _service.resolveChoirReview(i.paymentId, note)
        : await _service.resolveReview(i.paymentId, note);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
    } else {
      await _load();
    }
  }

  Widget _group(String title, List<ReviewItem> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: Sky.ink,
            ),
          ),
        ),
        for (final i in items)
          SkyCard(
            accent: AppColors.warning,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        i.payer,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Sky.ink,
                        ),
                      ),
                    ),
                    Text(
                      formatMoney(i.unallocated, i.currency),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Dash.amberInk,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    i.contribution,
                    context.tr(
                      i.reason == 'currency'
                          ? 'reviewReasonCurrency'
                          : 'reviewReasonOverpayment',
                    ),
                    '${context.tr('histPaid')} ${formatMoney(i.amount, i.currency)}',
                  ].join(' · '),
                  style: TextStyle(fontSize: 12, color: Sky.mute),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: () => _allocate(i),
                      icon: const Icon(Icons.volunteer_activism, size: 18),
                      label: Text(context.tr('ctAllocatePayment')),
                    ),
                    TextButton.icon(
                      onPressed: () => _reviewed(i),
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: Text(context.tr('histMarkReviewed')),
                    ),
                    TextButton.icon(
                      onPressed: () => saveReceipt(
                        context,
                        paymentId: i.paymentId,
                        isChoir: i.isChoir,
                      ),
                      icon: const Icon(Icons.receipt_long, size: 18),
                      label: Text(context.tr('histReceipt')),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('reviewTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: items == null
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : items.isEmpty
            ? Center(child: Text(context.tr('reviewNothing')))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      context.tr('reviewIntro'),
                      style: TextStyle(fontSize: 12, color: Sky.mute),
                    ),
                    _group(context.tr('ctFromMembersTitle'), [
                      for (final i in items)
                        if (!i.isChoir) i,
                    ]),
                    _group(context.tr('ctFromChoirsTitle'), [
                      for (final i in items)
                        if (i.isChoir) i,
                    ]),
                  ],
                ),
              ),
      ),
    );
  }
}
