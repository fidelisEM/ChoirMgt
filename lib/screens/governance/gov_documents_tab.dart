import '../../theme/app_colors.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'gov_common.dart';

/// Governance documents: constitution, appointment letters, election records,
/// minutes, reports, policies. Files live in a private bucket; opening one
/// asks the database for a short-lived link, so nothing is reachable by a
/// public address. A document is never deleted: a new version replaces it and
/// the old one is archived.
class GovDocumentsTab extends StatefulWidget {
  const GovDocumentsTab({
    super.key,
    required this.ctx,
    this.committeeId,
    this.meetingId,
    this.embedded = false,
  });

  final GovCtx ctx;

  /// Show (and attach new documents to) one committee.
  final String? committeeId;

  /// Show (and attach new documents to) one meeting.
  final String? meetingId;

  /// Inside another page that already scrolls.
  final bool embedded;

  @override
  State<GovDocumentsTab> createState() => _GovDocumentsTabState();
}

class _GovDocumentsTabState extends State<GovDocumentsTab> {
  List<GovDocument> _docs = [];
  String? _category;
  bool _archived = false;
  bool _loading = true;
  bool _busy = false;

  GovCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await c.service.documents(
      c.choirId,
      category: _category,
      archived: _archived,
    );
    if (!mounted) return;
    setState(() {
      _docs = [
        for (final d in all)
          if ((widget.committeeId == null ||
                  d.committeeId == widget.committeeId) &&
              (widget.meetingId == null || d.meetingId == widget.meetingId))
            d,
      ];
      _loading = false;
    });
  }

  Future<void> _upload([GovDocument? replaces]) async {
    final picked = await FilePicker.platform.pickFiles(withData: true);
    final file = picked?.files.firstOrNull;
    if (file == null || file.bytes == null) return;
    if (!mounted) return;
    if (file.bytes!.length > 15 * 1024 * 1024) {
      c.toast(context, context.tr('gvTooBig'), error: true);
      return;
    }
    final meta = await showDialog<_DocMeta>(
      context: context,
      builder: (_) => _DocDialog(
        fileName: file.name,
        initial: replaces,
        committees: c.committees,
        committeeId: widget.committeeId ?? replaces?.committeeId,
      ),
    );
    if (meta == null) return;
    setState(() => _busy = true);
    final err = await c.service.uploadDocument(
      choirId: c.choirId,
      title: meta.title,
      category: meta.category,
      description: meta.description,
      access: meta.access,
      bytes: file.bytes!,
      fileName: file.name,
      uploadedBy: c.me,
      committeeId: widget.committeeId ?? meta.committeeId,
      meetingId: widget.meetingId ?? replaces?.meetingId,
      supersedes: replaces,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _open(GovDocument d) async {
    final url = await c.service.signedUrl(d.filePath);
    if (!mounted) return;
    if (url == null) {
      c.toast(context, context.tr('gvOpenFailed'), error: true);
      return;
    }
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _archive(GovDocument d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: Text(x.tr('gvArchive')),
        content: Text(d.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(x, false),
            child: Text(x.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(x, true),
            child: Text(x.tr('pjConfirm')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final err = await c.service.archiveDocument(d.id);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y');
    final children = <Widget>[
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.end,
        children: [
          if (!widget.embedded)
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _category,
                decoration: InputDecoration(
                  labelText: context.tr('gvCategory'),
                  isDense: true,
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: AppColors.surface,
                ),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(context.tr('mdAll')),
                  ),
                  for (final k in govDocumentCategories)
                    DropdownMenuItem(
                      value: k,
                      child: Text(context.tr('gvDoc_$k')),
                    ),
                ],
                onChanged: (v) {
                  _category = v;
                  _load();
                },
              ),
            ),
          FilterChip(
            label: Text(context.tr('gvArchived')),
            selected: _archived,
            onSelected: (v) {
              _archived = v;
              _load();
            },
          ),
          FilledButton.icon(
            onPressed: _busy ? null : _upload,
            icon: const Icon(Icons.upload_file, size: 18),
            label: Text(context.tr('gvUpload')),
            style: FilledButton.styleFrom(backgroundColor: Dash.navy),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (_loading)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_docs.isEmpty)
        GovMessage(
          icon: Icons.folder_open,
          title: context.tr('gvNoDocuments'),
          body: context.tr('gvNoDocumentsBody'),
        )
      else
        for (final d in _docs)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () => _open(d),
              leading: const Icon(Icons.description_outlined, color: Dash.navy),
              title: Text(
                d.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  context.tr('gvDoc_${d.category}'),
                  'v${d.version}',
                  f.format(d.uploadedAt),
                  context.tr('gvAccess_${d.access}'),
                  if (d.committeeId != null) c.committeeName(d.committeeId),
                ].where((s) => s.isNotEmpty).join(' · '),
              ),
              trailing: d.isArchived
                  ? Text(context.tr('gvArchived'))
                  : PopupMenuButton<String>(
                      onSelected: (v) =>
                          v == 'version' ? _upload(d) : _archive(d),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'version',
                          child: Text(context.tr('gvNewVersion')),
                        ),
                        PopupMenuItem(
                          value: 'archive',
                          child: Text(context.tr('gvArchive')),
                        ),
                      ],
                    ),
            ),
          ),
    ];
    if (widget.embedded) {
      return ListView(padding: EdgeInsets.zero, children: children);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: children,
      ),
    );
  }
}

class _DocMeta {
  const _DocMeta(
    this.title,
    this.category,
    this.description,
    this.access,
    this.committeeId,
  );

  final String title;
  final String category;
  final String description;
  final String access;
  final String? committeeId;
}

class _DocDialog extends StatefulWidget {
  const _DocDialog({
    required this.fileName,
    required this.committees,
    this.initial,
    this.committeeId,
  });

  final String fileName;
  final GovDocument? initial;
  final List<GovCommittee> committees;
  final String? committeeId;

  @override
  State<_DocDialog> createState() => _DocDialogState();
}

class _DocDialogState extends State<_DocDialog> {
  late final _title = TextEditingController(
    text: widget.initial?.title ?? widget.fileName,
  );
  late final _desc = TextEditingController(
    text: widget.initial?.description ?? '',
  );
  late String _category = widget.initial?.category ?? 'other';
  late String _access = widget.initial?.access ?? 'governance';
  late String? _committee = widget.committeeId;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      context.tr(widget.initial == null ? 'gvUpload' : 'gvNewVersion'),
    ),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.tr('evTitle'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _category,
              decoration: InputDecoration(
                labelText: context.tr('gvCategory'),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final k in govDocumentCategories)
                  DropdownMenuItem(
                    value: k,
                    child: Text(context.tr('gvDoc_$k')),
                  ),
              ],
              onChanged: (v) => setState(() => _category = v ?? 'other'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _desc,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('evDescription'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _access,
              decoration: InputDecoration(
                labelText: context.tr('gvAccess'),
                helperText: context.tr('gvAccessHelp'),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final a in const ['governance', 'members'])
                  DropdownMenuItem(
                    value: a,
                    child: Text(context.tr('gvAccess_$a')),
                  ),
              ],
              onChanged: (v) => setState(() => _access = v ?? 'governance'),
            ),
            if (widget.committeeId == null && widget.committees.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _committee,
                decoration: InputDecoration(
                  labelText: context.tr('gvCommittee'),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(context.tr('gvNone')),
                  ),
                  for (final cm in widget.committees)
                    DropdownMenuItem(value: cm.id, child: Text(cm.name)),
                ],
                onChanged: (v) => setState(() => _committee = v),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('cancel')),
      ),
      FilledButton(
        onPressed: _title.text.trim().isEmpty
            ? null
            : () => Navigator.pop(
                context,
                _DocMeta(
                  _title.text,
                  _category,
                  _desc.text,
                  _access,
                  _committee,
                ),
              ),
        style: FilledButton.styleFrom(backgroundColor: Dash.navy),
        child: Text(context.tr('gvUpload')),
      ),
    ],
  );
}
