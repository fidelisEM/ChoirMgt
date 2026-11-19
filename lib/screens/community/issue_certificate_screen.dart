import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../models/models.dart';
import '../../services/community_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../widgets/page_column.dart';
import '../../widgets/ui_kit.dart';

/// Issue a certificate to a member: who receives it, what kind it is and what
/// it says, with a preview of the finished certificate.
class IssueCertificateScreen extends StatefulWidget {
  const IssueCertificateScreen({
    super.key,
    required this.choirId,
    required this.choirName,
    required this.people,
  });

  final String choirId;
  final String choirName;
  final Map<String, String> people;

  @override
  State<IssueCertificateScreen> createState() => _IssueCertificateScreenState();
}

class _IssueCertificateScreenState extends State<IssueCertificateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _note = TextEditingController();
  String? _person;
  String _kind = 'appreciation';
  bool _titleEdited = false;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  String _suggestedTitle(BuildContext context, String kind) =>
      context.tr('cmSuggest_$kind');

  /// Fills in a title for the chosen kind until the person types their own.
  void _pickKind(String kind) {
    setState(() {
      _kind = kind;
      if (!_titleEdited) _title.text = _suggestedTitle(context, kind);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted)
        setState(() => _title.text = _suggestedTitle(context, _kind));
    });
  }

  Future<void> _issue() async {
    if (!_formKey.currentState!.validate()) return;
    if (_person == null) {
      Helpers.showErrorSnackbar(context.tr('cmChooseRecipient'));
      return;
    }
    final me = context.read<AuthController>().currentUser?.id ?? '';
    setState(() => _saving = true);
    final ok = await CommunityService().issueCertificate(
      choirId: widget.choirId,
      userId: _person!,
      kind: _kind,
      title: _title.text,
      note: _note.text,
      issuedBy: me,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('cmIssued'));
      Navigator.of(context).pop(true);
    } else {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final holder = _person == null ? '—' : (widget.people[_person] ?? '—');
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('cmIssueCertificate'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                HeroHeader(
                  icon: Icons.workspace_premium_rounded,
                  title: context.tr('cmIssueCertificate'),
                  subtitle: context.tr('cmIssueSubtitle'),
                  colors: [
                    AppColors.warning,
                    AppColors.warning.withValues(alpha: 0.7),
                  ],
                  stats: [
                    HeroStat(holder, context.tr('cmRecipient')),
                    HeroStat(
                      context.tr('cmKind_$_kind'),
                      context.tr('reqKind'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FormSection(
                  title: context.tr('cmSecRecipient'),
                  icon: Icons.person_outline,
                  children: [
                    DropdownButtonFormField<String?>(
                      initialValue: _person,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.tr('cmRecipient'),
                        prefixIcon: const Icon(Icons.badge_outlined),
                      ),
                      items: [
                        for (final e in widget.people.entries)
                          DropdownMenuItem<String?>(
                            value: e.key,
                            child: Text(
                              e.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _person = v),
                    ),
                    const SizedBox(height: 14),
                    ChipChoice<String>(
                      label: context.tr('reqKind'),
                      selected: _kind,
                      options: [
                        for (final k in certificateKinds)
                          (k, context.tr('cmKind_$k')),
                      ],
                      onSelected: _pickKind,
                    ),
                  ],
                ),
                FormSection(
                  title: context.tr('cmSecWording'),
                  icon: Icons.edit_outlined,
                  children: [
                    TextFormField(
                      controller: _title,
                      onChanged: (_) => setState(() => _titleEdited = true),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('evTitle'),
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? context.tr('evTitleRequired')
                          : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _note,
                      maxLines: 3,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: context.tr('cmNote'),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
                SectionTitle(context.tr('cmPreview')),
                _Preview(
                  choirName: widget.choirName,
                  holder: holder,
                  title: _title.text,
                  note: _note.text,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _issue,
                    icon: _saving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.workspace_premium_rounded),
                    label: Text(context.tr('cmIssue')),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small picture of how the certificate will look.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.choirName,
    required this.holder,
    required this.title,
    required this.note,
  });

  final String choirName;
  final String holder;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            choirName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('cmCertificateWord'),
            style: const TextStyle(
              fontSize: 22,
              letterSpacing: 3,
              fontWeight: FontWeight.w300,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr('cmAwardedTo'),
            style: const TextStyle(color: AppColors.gray500, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            holder,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            title.trim().isEmpty ? '…' : title.trim(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15),
          ),
          if (note.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              note.trim(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.gray500, fontSize: 13),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            DateFormat('d MMMM yyyy').format(DateTime.now()),
            style: const TextStyle(color: AppColors.gray400, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
