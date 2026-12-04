import '../../theme/app_colors.dart';
import 'package:flutter/material.dart';

import '../../services/governance_directory_service.dart';
import '../../utils/app_translations.dart';
import '../../utils/governance_directory.dart';
import '../../widgets/dashboard/dash_palette.dart';

/// A choir member as the pickers and lists need them.
class GovMember {
  const GovMember({
    required this.id,
    required this.name,
    this.number = '',
    this.userId,
    this.active = true,
  });

  final String id;
  final String name;
  final String number;
  final String? userId;
  final bool active;
}

/// What every governance tab needs: the choir, the people, the positions and
/// committees, and how to reload. Built again whenever the choir changes.
class GovCtx {
  GovCtx({
    required this.choirId,
    required this.choirName,
    required this.me,
    required this.service,
    required this.members,
    required this.positions,
    required this.committees,
    required this.canConfigure,
    required this.swahili,
    required this.reload,
    required this.userName,
  });

  final String choirId;
  final String choirName;
  final String me;
  final String userName;
  final GovernanceDirectoryService service;
  final List<GovMember> members;
  final List<GovPosition> positions;
  final List<GovCommittee> committees;

  /// May set up positions (a choir admin).
  final bool canConfigure;
  final bool swahili;
  final Future<void> Function() reload;

  Map<String, GovMember> get byId => {for (final m in members) m.id: m};
  Map<String, String> get names => {for (final m in members) m.id: m.name};

  List<GovPosition> positionsOf(String body) => [
    for (final p in positions)
      if (p.body == body) p,
  ];

  String committeeName(String? id) {
    for (final c in committees) {
      if (c.id == id) return c.name;
    }
    return '';
  }

  void toast(BuildContext context, String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Dash.absent : Dash.navy,
      ),
    );
  }
}

/// A card with a title and an optional action, in the governance style.
class GovBox extends StatelessWidget {
  const GovBox({
    super.key,
    required this.title,
    required this.child,
    this.action,
  });

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Dash.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: Dash.navy,
                    ),
                  ),
                ),
                if (action != null) action!,
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    ),
  );
}

class GovMessage extends StatelessWidget {
  const GovMessage({
    super.key,
    required this.icon,
    required this.title,
    this.body = '',
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Icon(icon, size: 44, color: Dash.mute),
        const SizedBox(height: 8),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Dash.navy,
          ),
        ),
        if (body.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(color: Dash.mute),
          ),
        ],
        if (action != null) action!,
      ],
    ),
  );
}

Color govStatusColor(String phase) => switch (phase) {
  'active' => Dash.present,
  'expired' => Dash.late,
  'suspended' => Dash.late,
  'resigned' || 'removed' => Dash.absent,
  _ => Dash.mute,
};

class GovStatusChip extends StatelessWidget {
  const GovStatusChip(this.phase, {super.key});

  final String phase;

  @override
  Widget build(BuildContext context) {
    final c = govStatusColor(phase);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        context.tr('gvPhase_$phase'),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c),
      ),
    );
  }
}

/// Asks for a line of text. The dialog owns its controller, so it is disposed
/// only once the dialog is really gone.
Future<String?> askGovText(
  BuildContext context, {
  required String title,
  required String label,
  bool required = true,
  int lines = 3,
}) => showDialog<String>(
  context: context,
  builder: (_) =>
      _TextPrompt(title: title, label: label, required: required, lines: lines),
);

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({
    required this.title,
    required this.label,
    required this.required,
    required this.lines,
  });

  final String title;
  final String label;
  final bool required;
  final int lines;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 420,
      child: TextField(
        controller: _c,
        autofocus: true,
        maxLines: widget.lines,
        maxLength: 500,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: widget.label,
          border: const OutlineInputBorder(),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('cancel')),
      ),
      FilledButton(
        onPressed: !widget.required || _c.text.trim().isNotEmpty
            ? () => Navigator.pop(context, _c.text.trim())
            : null,
        style: FilledButton.styleFrom(backgroundColor: Dash.navy),
        child: Text(context.tr('pjConfirm')),
      ),
    ],
  );
}

/// Picks one of the choir's existing members, with a search box. Returns the
/// member's id, or null if backed out.
Future<GovMember?> pickGovMember(
  BuildContext context,
  List<GovMember> members, {
  Set<String> exclude = const {},
}) => showDialog<GovMember>(
  context: context,
  builder: (_) => _MemberPicker(members: members, exclude: exclude),
);

class _MemberPicker extends StatefulWidget {
  const _MemberPicker({required this.members, required this.exclude});

  final List<GovMember> members;
  final Set<String> exclude;

  @override
  State<_MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends State<_MemberPicker> {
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
        if (m.active &&
            !widget.exclude.contains(m.id) &&
            (q.isEmpty ||
                m.name.toLowerCase().contains(q) ||
                m.number.toLowerCase().contains(q)))
          m,
    ];
    return AlertDialog(
      title: Text(context.tr('gvPickMemberTitle')),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _q,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: context.tr('gvSearchMember'),
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty
                  ? Center(child: Text(context.tr('atNobody')))
                  : ListView(
                      children: [
                        for (final m in shown)
                          ListTile(
                            dense: true,
                            title: Text(m.name),
                            subtitle: Text(m.number),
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
