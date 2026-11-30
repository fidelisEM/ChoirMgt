import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../controllers/choir_controller.dart';
import '../screens/member/my_attendance_screen.dart';
import '../screens/member/my_contributions_screen.dart';
import '../services/my_records_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import '../utils/member_summaries.dart';
import 'custom_widgets.dart';

/// A member's own numbers at a glance: attendance and money.
class MemberSummaryCard extends StatefulWidget {
  const MemberSummaryCard({super.key});

  @override
  State<MemberSummaryCard> createState() => _MemberSummaryCardState();
}

class _MemberSummaryCardState extends State<MemberSummaryCard> {
  AttendanceSummary? _attendance;
  ContributionSummary? _contributions;
  double _balance = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    final choirId = context.read<ChoirController>().selectedChoir?.id;
    final service = MyRecordsService();
    final attendance = await service.attendance(userId);
    final allPayments = await service.payments(userId);
    // A member can belong to more than one choir, possibly billing in
    // different currencies; keep this card to the currently selected choir
    // so totalPaid is never a meaningless sum across currencies.
    final payments = choirId == null
        ? allPayments
        : [
            for (final p in allPayments)
              if (p['choir_id'] == choirId) p,
          ];
    final balanceByCurrency = await service.outstandingBalanceByCurrency(
      userId,
      choirId,
    );
    if (!mounted) return;
    final contributions = ContributionSummary.fromRows(payments);
    setState(() {
      _attendance = AttendanceSummary.fromRows(attendance);
      _contributions = contributions;
      _balance = balanceByCurrency[contributions.currency] ?? 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final attendance = _attendance;
    final contributions = _contributions;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('portalMyChoirLife'),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 12),
          if (attendance == null || contributions == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            )
          else
            Row(
              children: [
                _Tile(
                  icon: Icons.fact_check_rounded,
                  label: context.tr('portalAttendanceRate'),
                  value: '${attendance.rate.round()}%',
                  color: AppColors.primary,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MyAttendanceScreen(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _Tile(
                  icon: Icons.payments_rounded,
                  label: context.tr('portalTotalPaid'),
                  value: formatMoney(
                    contributions.totalPaid,
                    contributions.currency,
                  ),
                  color: AppColors.success,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MyContributionsScreen(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _Tile(
                  icon: Icons.account_balance_wallet_rounded,
                  label: context.tr('portalOutstanding'),
                  value: formatMoney(_balance, contributions.currency),
                  color: _balance > 0 ? AppColors.error : AppColors.gray500,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const MyContributionsScreen(),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: color,
                  ),
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.gray500, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
