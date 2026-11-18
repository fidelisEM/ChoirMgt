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

  Future<void> _download(CertificateModel c) async {
    final saved = await ExportService().exportCertificate(
      holderName: c.holderName,
      choirName: c.choirName,
      title: c.title,
      note: c.note,
      certificateNo: c.certificateNo,
      issuedOn: c.issuedOn,
    );
    if (saved == null && mounted) {
      Helpers.showErrorSnackbar(context.tr('reqStatementFailed'));
    }
  }

  Future<void> _issue() async {
    final title = TextEditingController();
    final note = TextEditingController();
    String? person;
    var kind = 'appreciation';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(context.tr('cmIssueCertificate')),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String?>(
                    initialValue: person,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: context.tr('cmRecipient'),
                    ),
                    items: [
                      for (final e in _people.entries)
                        DropdownMenuItem<String?>(
                          value: e.key,
                          child: Text(e.value, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => person = v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    decoration: InputDecoration(
                      labelText: context.tr('reqKind'),
                    ),
                    items: [
                      for (final k in certificateKinds)
                        DropdownMenuItem(
                          value: k,
                          child: Text(context.tr('cmKind_$k')),
                        ),
                    ],
                    onChanged: (v) => setState(() => kind = v ?? kind),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: title,
                    decoration: InputDecoration(
                      labelText: context.tr('evTitle'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: note,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: context.tr('cmNote'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(context.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(context.tr('cmIssue')),
            ),
          ],
        ),
      ),
    );
    final titleText = title.text;
    final noteText = note.text;
    title.dispose();
    note.dispose();
    if (ok != true || person == null || titleText.trim().isEmpty) return;
    final saved = await _service.issueCertificate(
      choirId: widget.choirId,
      userId: person!,
      kind: kind,
      title: titleText,
      note: noteText,
      issuedBy: _me,
    );
    if (!mounted) return;
    if (!saved) Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    await _load();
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
