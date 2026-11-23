import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/community_service.dart';
import '../../services/export_service.dart';
import '../../services/member_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/helpers.dart';
import '../../widgets/ui_kit.dart';
import '../../controllers/choir_controller.dart';
import 'issue_certificate_screen.dart';
import 'package:http/http.dart' as http;
import '../../utils/certificate_signatories.dart';
import '../../utils/certificate_verify.dart';

/// A member's own certificates, which they can download. The people who
/// manage members also see the choir's certificates and issue new ones.
class CertificatesTab extends StatefulWidget {
  const CertificatesTab({super.key, required this.choirId});

  final String choirId;

  @override
  State<CertificatesTab> createState() => _CertificatesTabState();
}

class _CertificatesTabState extends State<CertificatesTab> {
  final _service = CommunityService();
  List<CertificateModel> _mine = [];
  List<CertificateModel> _all = [];
  Map<String, String> _people = {};
  bool _loading = true;

  String get _me => context.read<AuthController>().currentUser?.id ?? '';

  bool get _canIssue => context.read<MyChoirPermissions>().can(
    ChoirPermission.manageMembers,
    widget.choirId,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mine = await _service.myCertificates(_me);
    final all = _canIssue
        ? await _service.choirCertificates(widget.choirId)
        : <CertificateModel>[];
    final members = _canIssue
        ? await MemberService().getChoirMembersWithUserInfo(widget.choirId)
        : <Map<String, dynamic>>[];
    if (!mounted) return;
    setState(() {
      _mine = mine;
      _all = all;
      _people = {
        for (final m in members)
          if (((m['user_id'] ?? '') as String).isNotEmpty)
            m['user_id'] as String:
                (((m['users'] as Map?)?['full_name'] ?? '') as String).isEmpty
                ? (((m['users'] as Map?)?['email'] ?? '') as String)
                : ((m['users'] as Map)['full_name'] as String),
      };
      _loading = false;
    });
  }

  /// The choir's logo as bytes, or null when it has none or cannot be read.
  Future<Uint8List?> _logo() async {
    final url = context
        .read<ChoirController>()
        .choirs
        .where((c) => c.id == widget.choirId)
        .firstOrNull
        ?.imageUrl;
    if (url == null || url.isEmpty) return null;
    try {
      final response = await http.get(Uri.parse(url));
      return response.statusCode == 200 ? response.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _download(CertificateModel c) async {
    final logo = await _logo();
    final members = await MemberService().getChoirMembersWithUserInfo(
      c.choirId,
    );
    if (!mounted) return;
    final saved = await ExportService().exportCertificate(
      holderName: c.holderName,
      choirName: c.choirName,
      title: c.title,
      note: c.note,
      certificateNo: c.certificateNo,
      issuedOn: c.issuedOn,
      presentedTo: context.tr('cmPresentedTo'),
      logo: logo,
      verifyUrl: certificateVerifyUrl(c.verifyCode),
      signatories: pickSignatories(members),
      issuedLabel: context.tr('cmDateOfIssue'),
      numberLabel: context.tr('cmCertificateNo'),
      verifyCaption: context.tr('cmScanToVerify'),
      memberId: c.memberCode,
      memberIdLabel: context.tr('memberIdLabel'),
    );
    if (saved == null && mounted) {
      Helpers.showErrorSnackbar(context.tr('reqStatementFailed'));
    }
  }

  Future<void> _issue() async {
    final choir = context
        .read<ChoirController>()
        .choirs
        .where((c) => c.id == widget.choirId)
        .firstOrNull;
    final choirName = choir?.name;
    final issued = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => IssueCertificateScreen(
          choirId: widget.choirId,
          choirName: choirName ?? '',
          logoUrl: choir?.imageUrl,
          people: _people,
        ),
      ),
    );
    if (issued == true) await _load();
  }

  Future<void> _withdraw(CertificateModel c) async {
    await _service.withdrawCertificate(c.id);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          HeroHeader(
            icon: Icons.workspace_premium_rounded,
            title: context.tr('cmCertificates'),
            colors: [
              AppColors.warning,
              AppColors.warning.withValues(alpha: 0.7),
            ],
            stats: [
              HeroStat('${_mine.length}', context.tr('cmMyCertificates')),
              if (_canIssue)
                HeroStat('${_all.length}', context.tr('cmIssuedByChoir')),
            ],
          ),
          const SizedBox(height: 14),
          SectionTitle(context.tr('cmMyCertificates')),
          if (_mine.isEmpty)
            EmptyState(
              icon: Icons.workspace_premium_outlined,
              text: context.tr('cmNoCertificates'),
            ),
          for (final c in _mine) _tile(c, mine: true),
          if (_canIssue) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('cmIssuedByChoir'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _issue,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(context.tr('cmIssueCertificate')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final c in _all) _tile(c, mine: false),
          ],
        ],
      ),
    );
  }

  Widget _tile(CertificateModel c, {required bool mine}) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Row(
      children: [
        const Icon(Icons.workspace_premium_rounded, color: AppColors.warning),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                c.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                [
                  if (!mine) _people[c.userId] ?? c.holderName,
                  DateFormat('d MMM yyyy').format(c.issuedOn),
                  c.certificateNo,
                ].where((s) => s.isNotEmpty).join('  ·  '),
                style: const TextStyle(color: AppColors.gray500, fontSize: 13),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: context.tr('reqDownloadStatement'),
          icon: const Icon(Icons.download),
          onPressed: () => _download(c),
        ),
        if (!mine)
          IconButton(
            tooltip: context.tr('pjDelete'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _withdraw(c),
          ),
      ],
    ),
  );
}
