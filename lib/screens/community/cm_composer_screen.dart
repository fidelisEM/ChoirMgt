import '../../theme/app_colors.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';

/// Write a post: a kind, an optional title, the text, an optional picture or
/// document with a preview, who can read it, and whether people may comment.
/// Nothing is published without a confirmation, and a draft can be saved.
class CmComposerScreen extends StatefulWidget {
  const CmComposerScreen({
    super.key,
    required this.ctx,
    this.prayer = false,
    this.groupId,
  });

  final CmCtx ctx;

  /// Prayer and welfare: the kinds and the private-by-default audience.
  final bool prayer;

  /// Post straight into a group.
  final String? groupId;

  @override
  State<CmComposerScreen> createState() => _CmComposerScreenState();
}

class _CmComposerScreenState extends State<CmComposerScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  late String _kind = widget.prayer ? 'prayer' : 'update';
  late String _visibility = widget.groupId != null
      ? 'group'
      : defaultVisibility(_kind);
  String? _groupId;
  CmMember? _about;
  PickedAttachment? _file;
  bool _comments = true;
  bool _saving = false;
  String? _error;

  CmCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _groupId = widget.groupId;
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  List<String> get _kinds => widget.prayer ? prayerKinds : mainFeedKinds;

  List<String> get _visibilities => widget.groupId != null
      ? ['group']
      : visibilityOptions(
          _kind,
          leader: c.leader,
          hasGroups: c.groups.any((g) => g.mine || g.iAdmin),
        );

  Future<void> _pick() async {
    final picked = await FilePicker.platform.pickFiles(withData: true);
    final f = picked?.files.firstOrNull;
    if (f == null || f.bytes == null) return;
    final problem = attachmentProblem(f.name, f.bytes!.length);
    if (problem != null) {
      setState(() => _error = context.tr(problem));
      return;
    }
    setState(() {
      _file = PickedAttachment(f.name, f.bytes!);
      _error = null;
    });
  }

  Future<void> _save(bool publish) async {
    final problem = postProblem(
      kind: _kind,
      title: _title.text,
      body: _body.text,
      visibility: _visibility,
      groupId: _groupId,
      hasAttachment: _file != null,
    );
    if (problem != null) {
      setState(() => _error = context.tr(problem));
      return;
    }
    if (publish) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(d.tr('cmPublishTitle')),
          content: Text(
            d
                .tr('cmPublishBody')
                .replaceAll('{who}', d.tr('cmVis_$_visibility')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(d.tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              style: FilledButton.styleFrom(backgroundColor: Dash.navy),
              child: Text(d.tr('cmPublish')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await c.service.createPost(
      choirId: c.choirId,
      authorId: c.me,
      kind: _kind,
      title: _title.text,
      body: _body.text,
      visibility: _visibility,
      groupId: _groupId,
      aboutUserId: _about?.userId,
      commentsEnabled: _comments,
      attachment: _file,
      publish: publish,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final options = _visibilities;
    if (!options.contains(_visibility)) _visibility = options.first;
    final celebrates =
        c.leader && (_kind == 'celebration' || _kind == 'achievement');
    return Scaffold(
      backgroundColor: Dash.paper,
      appBar: AppBar(
        title: Text(context.tr(widget.prayer ? 'cmNewPrayer' : 'cmCreatePost')),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in _kinds)
                ChoiceChip(
                  label: Text(context.tr('cmKind_$k')),
                  selected: _kind == k,
                  onSelected: (_) => setState(() {
                    _kind = k;
                    if (widget.groupId == null)
                      _visibility = defaultVisibility(k);
                    if (k != 'celebration' && k != 'achievement') _about = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            maxLength: maxTitleLength,
            decoration: InputDecoration(
              labelText: context.tr('cmTitleOptional'),
              border: const OutlineInputBorder(),
              filled: true,
              fillColor: AppColors.surface,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _body,
            minLines: 5,
            maxLines: 12,
            maxLength: maxBodyLength,
            decoration: InputDecoration(
              labelText: context.tr('cmWrite'),
              alignLabelWithHint: true,
              border: const OutlineInputBorder(),
              filled: true,
              fillColor: AppColors.surface,
            ),
          ),
          if (celebrates) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final m = await showDialog<CmMember>(
                  context: context,
                  builder: (_) => _MemberChoice(members: c.members),
                );
                if (m != null) setState(() => _about = m);
              },
              icon: const Icon(Icons.person_search, size: 18),
              label: Text(
                _about == null ? context.tr('cmCelebrateWho') : _about!.name,
              ),
            ),
            Text(
              context.tr('cmConsentNote'),
              style: TextStyle(fontSize: 11, color: Dash.mute),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _visibility,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: context.tr('cmWhoCanSee'),
              border: const OutlineInputBorder(),
              filled: true,
              fillColor: AppColors.surface,
            ),
            items: [
              for (final v in options)
                DropdownMenuItem(value: v, child: Text(context.tr('cmVis_$v'))),
            ],
            onChanged: widget.groupId != null
                ? null
                : (v) => setState(() => _visibility = v ?? 'choir'),
          ),
          if (_visibility == 'group' && widget.groupId == null) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              initialValue: _groupId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: context.tr('cmGroup'),
                border: const OutlineInputBorder(),
                filled: true,
                fillColor: AppColors.surface,
              ),
              items: [
                for (final g in c.groups.where((g) => g.mine || g.iAdmin))
                  DropdownMenuItem(value: g.id, child: Text(g.name)),
              ],
              onChanged: (v) => setState(() => _groupId = v),
            ),
          ],
          if (widget.prayer)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.tr('cmPrayerPrivacyNote'),
                style: TextStyle(fontSize: 12, color: Dash.mute),
              ),
            ),
          const SizedBox(height: 10),
          if (_file != null)
            CmCard(
              child: Row(
                children: [
                  if (_file!.kind == 'image')
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _file!.bytes,
                        width: 90,
                        height: 90,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    const Icon(
                      Icons.description_outlined,
                      size: 40,
                      color: Dash.navy,
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${_file!.name}\n${(_file!.bytes.length / 1024).round()} KB',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('cmRemoveAttachment'),
                    onPressed: () => setState(() => _file = null),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.attach_file, size: 18),
                label: Text(context.tr('cmAttach')),
              ),
              Text(
                context.tr('cmAttachHelp'),
                style: TextStyle(fontSize: 11, color: Dash.mute),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('cmAllowComments')),
            value: _comments,
            onChanged: (v) => setState(() => _comments = v),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, style: const TextStyle(color: Dash.absent)),
            ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _saving ? null : () => _save(true),
                icon: const Icon(Icons.send, size: 18),
                label: Text(context.tr('cmPublish')),
                style: FilledButton.styleFrom(backgroundColor: Dash.navy),
              ),
              OutlinedButton.icon(
                onPressed: _saving ? null : () => _save(false),
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(context.tr('cmSaveDraft')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MemberChoice extends StatefulWidget {
  const _MemberChoice({required this.members});

  final List<CmMember> members;

  @override
  State<_MemberChoice> createState() => _MemberChoiceState();
}

class _MemberChoiceState extends State<_MemberChoice> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final shown = [
      for (final m in widget.members)
        if (q.isEmpty || m.name.toLowerCase().contains(q)) m,
    ];
    return AlertDialog(
      title: Text(context.tr('gvPickMemberTitle')),
      content: SizedBox(
        width: 400,
        height: 380,
        child: Column(
          children: [
            TextField(
              controller: _q,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: context.tr('gvSearchMember'),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final m in shown)
                    ListTile(
                      dense: true,
                      title: Text(m.name),
                      onTap: () => Navigator.pop(context, m),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('cancel')),
        ),
      ],
    );
  }
}
