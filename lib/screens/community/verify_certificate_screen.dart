import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/community_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

/// The page a certificate's QR code opens. Anyone can use it without signing
/// in: it says whether the certificate is genuine and shows who it was given
/// to, by whom, and when, and nothing else.
class VerifyCertificateScreen extends StatefulWidget {
  const VerifyCertificateScreen({super.key, required this.code});

  final String code;

  @override
  State<VerifyCertificateScreen> createState() =>
      _VerifyCertificateScreenState();
}

class _VerifyCertificateScreenState extends State<VerifyCertificateScreen> {
  late final Future<Map<String, dynamic>?> _result = CommunityService()
      .verifyCertificate(widget.code);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('cmVerifyTitle'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: FutureBuilder<Map<String, dynamic>?>(
            future: _result,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = snapshot.data;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (data == null) ...[
                    HeroHeader(
                      icon: Icons.error_outline,
                      title: context.tr('cmVerifyInvalid'),
                      subtitle: context.tr('cmVerifyInvalidNote'),
                      colors: [
                        AppColors.error,
                        AppColors.error.withValues(alpha: 0.7),
                      ],
                    ),
                  ] else ...[
                    HeroHeader(
                      icon: Icons.verified_rounded,
                      title: context.tr('cmVerifyValid'),
                      subtitle: (data['certificate_no'] ?? '') as String,
                      colors: [
                        AppColors.success,
                        AppColors.success.withValues(alpha: 0.7),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SoftCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (data['title'] ?? '') as String,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: AppColors.gray800,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _Row(
                            context.tr('cmVerifyAwardedTo'),
                            (data['holder_name'] ?? '') as String,
                          ),
                          _Row(
                            context.tr('cmVerifyIssuedBy'),
                            (data['choir_name'] ?? '') as String,
                          ),
                          _Row(
                            context.tr('cmVerifyOn'),
                            DateFormat('d MMMM yyyy').format(
                              DateTime.tryParse(
                                    (data['issued_on'] ?? '') as String,
                                  ) ??
                                  DateTime.now(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: const TextStyle(color: AppColors.gray500)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
