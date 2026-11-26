import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/receipt_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// The page a receipt's QR code opens. Anyone can use it without signing in:
/// it says whether the receipt is genuine and still valid, and shows only its
/// number, the choir, the date, the amount and the payer's first name and
/// initial.
class VerifyReceiptScreen extends StatefulWidget {
  const VerifyReceiptScreen({super.key, required this.code});

  final String code;

  @override
  State<VerifyReceiptScreen> createState() => _VerifyReceiptScreenState();
}

class _VerifyReceiptScreenState extends State<VerifyReceiptScreen> {
  late final Future<Map<String, dynamic>?> _result = ReceiptService().verify(
    widget.code,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('rcVerifyTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: FutureBuilder<Map<String, dynamic>?>(
          future: _result,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final d = snapshot.data;
            if (d == null) {
              return _banner(
                context,
                icon: Icons.error_outline,
                color: AppColors.error,
                title: context.tr('rcVerifyInvalid'),
                subtitle: context.tr('rcVerifyInvalidNote'),
              );
            }
            final voided = d['status'] == 'void';
            final date = DateTime.tryParse('${d['paid_on'] ?? ''}');
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _banner(
                  context,
                  icon: voided ? Icons.block : Icons.verified_rounded,
                  color: voided ? AppColors.error : AppColors.success,
                  title: context.tr(voided ? 'rcVerifyVoid' : 'rcVerifyValid'),
                  subtitle: '${d['receipt_no']}',
                ),
                const SizedBox(height: 12),
                SkyCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatMoney(
                          ((d['amount'] ?? 0) as num).toDouble(),
                          '${d['currency'] ?? ''}',
                        ),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Sky.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _row(context.tr('rcReceivedFrom'), '${d['payer'] ?? ''}'),
                      _row(
                        context.tr('rcVerifyIssuedBy'),
                        '${d['choir_name'] ?? ''}',
                      ),
                      if (date != null)
                        _row(
                          context.tr('date'),
                          DateFormat('d MMMM yyyy').format(date),
                        ),
                      if (((d['reissue_count'] ?? 0) as num) > 0)
                        _row(context.tr('rcReissued'), '${d['reissue_count']}'),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _banner(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 48, color: color),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(subtitle, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: const TextStyle(color: Sky.mute)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, color: Sky.ink),
          ),
        ),
      ],
    ),
  );
}
