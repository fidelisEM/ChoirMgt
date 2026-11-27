import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/contribution_model.dart';
import '../../models/payment_claim_model.dart';
import '../../services/claim_service.dart';
import '../../services/my_records_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import 'claim_form_screen.dart';

/// A member's own payment reports and what became of them, with a button to
/// report a new payment.
class MyClaimsScreen extends StatefulWidget {
  const MyClaimsScreen({super.key});

  @override
  State<MyClaimsScreen> createState() => _MyClaimsScreenState();
}

class _MyClaimsScreenState extends State<MyClaimsScreen> {
  final _service = ClaimService();
  List<PaymentClaim> _claims = [];
  List<ClaimMembership> _memberships = [];
  List<ContributionBalance> _balances = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    final records = MyRecordsService();
    final claims = await _service.mine(userId);
    final memberships = await records.myMemberships(userId);
    final balances = await records.myBalances(userId);
    if (!mounted) return;
    setState(() {
      _claims = claims;
      _memberships = [
        for (final m in memberships)
          ClaimMembership(
            memberId: m.memberId,
            choirId: m.choirId,
            choirName: m.choirName,
          ),
      ];
      _balances = balances;
      _loading = false;
    });
  }

  Future<void> _new() async {
    if (_memberships.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('ysNoMembership'))));
      return;
    }
    final sent = await Get.to<bool>(
      () => ClaimFormScreen(memberships: _memberships, balances: _balances),
    );
    if (sent == true) await _load();
  }

  Future<void> _cancel(PaymentClaim c) async {
    final error = await _service.cancel(c.id);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.error, content: Text(error)),
      );
    }
    await _load();
  }

  (String, Color, IconData) _state(PaymentClaim c) => switch (c.status) {
    ClaimStatus.pending => (
      context.tr('clStatePending'),
      AppColors.warning,
      Icons.hourglass_top,
    ),
    ClaimStatus.confirmed => (
      context.tr('clStateConfirmed'),
      AppColors.success,
      Icons.check_circle_outline,
    ),
    ClaimStatus.rejected => (
      context.tr('clStateRejected'),
      AppColors.error,
      Icons.cancel_outlined,
    ),
    ClaimStatus.cancelled => (
      context.tr('clStateCancelled'),
      Sky.mute,
      Icons.block,
    ),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('clMine')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        onPressed: _new,
        icon: const Icon(Icons.add),
        label: Text(context.tr('clNew')),
      ),
      body: PageColumn(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  children: [
                    if (_claims.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(
                          child: Text(
                            context.tr('clNone'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    for (final c in _claims)
                      Builder(
                        builder: (context) {
                          final (label, color, icon) = _state(c);
                          return SkyCard(
                            accent: color,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(icon, color: color, size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        formatMoney(c.amount, c.currency),
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          color: Sky.ink,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      label,
                                      style: TextStyle(
                                        color: color,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  [
                                    c.choirName,
                                    DateFormat('d MMM y').format(c.paidOn),
                                    context.tr('ctMethod_${c.method}'),
                                    if (c.reference.isNotEmpty) c.reference,
                                  ].where((x) => x.isNotEmpty).join(' · '),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Sky.mute,
                                  ),
                                ),
                                if (c.decisionNote.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      c.decisionNote,
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                if (c.pending)
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      onPressed: () => _cancel(c),
                                      child: Text(context.tr('clCancel')),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}
