import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/payment_method_model.dart';
import '../services/payment_info_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import 'contribution_ui.dart';

/// How to pay this choir: each number or account with a button that copies it.
/// Shows nothing when the choir has not listed any.
class PaymentInfoCard extends StatefulWidget {
  const PaymentInfoCard({super.key, required this.choirId});

  final String choirId;

  @override
  State<PaymentInfoCard> createState() => _PaymentInfoCardState();
}

class _PaymentInfoCardState extends State<PaymentInfoCard> {
  List<PaymentMethodInfo> _methods = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PaymentInfoCard old) {
    super.didUpdateWidget(old);
    if (old.choirId != widget.choirId) _load();
  }

  Future<void> _load() async {
    final m = await PaymentInfoService().methods(widget.choirId);
    if (mounted) setState(() => _methods = m);
  }

  IconData _icon(String kind) => switch (kind) {
    'mobile' => Icons.phone_android,
    'bank' => Icons.account_balance_outlined,
    'cash' => Icons.payments_outlined,
    _ => Icons.info_outline,
  };

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.success,
        content: Text(context.tr('piCopied')),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_methods.isEmpty) return const SizedBox.shrink();
    return SkyCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('piHowToPay'),
            style: const TextStyle(fontWeight: FontWeight.w800, color: Sky.ink),
          ),
          const SizedBox(height: 8),
          for (final m in _methods)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_icon(m.kind), size: 20, color: Sky.deep),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.kind == 'cash' && m.provider.isEmpty
                              ? context.tr('payCash')
                              : m.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (m.hasNumber)
                          SelectableText(
                            m.number,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Sky.ink,
                            ),
                          ),
                        if (m.name.isNotEmpty)
                          Text(
                            m.name,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Sky.mute,
                            ),
                          ),
                        if (m.note.isNotEmpty)
                          Text(
                            m.note,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Sky.mute,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (m.hasNumber)
                    IconButton(
                      tooltip: context.tr('piCopy'),
                      icon: const Icon(Icons.copy, size: 18),
                      color: Sky.deep,
                      onPressed: () => _copy(m.number),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
