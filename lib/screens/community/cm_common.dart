import '../../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/community_feed_service.dart';
import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';

/// A choir member as the pickers need them.
class CmMember {
  const CmMember({required this.userId, required this.name});

  final String userId;
  final String name;
}

/// What every community tab needs: who the person is, what they may do, the
/// service, and how to reload. Built again when the choir changes.
class CmCtx {
  CmCtx({
    required this.choirId,
    required this.me,
    required this.myName,
    required this.leader,
    required this.moderator,
    required this.service,
    required this.members,
    required this.groups,
    required this.reload,
  });

  final String choirId;
  final String me;
  final String myName;

  /// May publish announcements, leadership posts and create groups.
  final bool leader;

  /// May review reports and hide content.
  final bool moderator;
  final CommunityFeedService service;
  final List<CmMember> members;
  final List<CommunityGroup> groups;
  final Future<void> Function() reload;

  void toast(BuildContext context, String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Dash.absent : Dash.navy,
      ),
    );
  }
}

IconData reactionIcon(String r) => switch (r) {
  'like' => Icons.thumb_up_alt_outlined,
  'love' => Icons.favorite_border,
  'celebrate' => Icons.celebration_outlined,
  'support' => Icons.volunteer_activism_outlined,
  _ => Icons.spa_outlined,
};

IconData reactionIconOn(String r) => switch (r) {
  'like' => Icons.thumb_up_alt,
  'love' => Icons.favorite,
  'celebrate' => Icons.celebration,
  'support' => Icons.volunteer_activism,
  _ => Icons.spa,
};

Color kindColor(String kind) => switch (kind) {
  'celebration' || 'achievement' => Dash.gold,
  'prayer' || 'thanksgiving' || 'encouragement' => Dash.navyLight,
  'welfare' => Dash.late,
  'event_highlight' => Dash.present,
  _ => Dash.navy,
};

/// "just now", "5 min ago", "3 h ago", or the date.
String timeAgo(BuildContext context, DateTime when, DateTime now) {
  final d = now.difference(when);
  if (d.inMinutes < 1) return context.tr('cmJustNow');
  if (d.inMinutes < 60) {
    return context.tr('cmMinAgo').replaceAll('{n}', '${d.inMinutes}');
  }
  if (d.inHours < 24) {
    return context.tr('cmHourAgo').replaceAll('{n}', '${d.inHours}');
  }
  return DateFormat('d MMM y, HH:mm').format(when);
}

class CmAvatar extends StatelessWidget {
  const CmAvatar({super.key, required this.name, this.photo, this.radius = 20});

  final String name;
  final String? photo;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    backgroundColor: Dash.goldSoft,
    foregroundImage: photo == null || photo!.isEmpty
        ? null
        : NetworkImage(photo!),
    child: Text(
      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
      style: const TextStyle(color: Dash.navy, fontWeight: FontWeight.w700),
    ),
  );
}

class CmMessage extends StatelessWidget {
  const CmMessage({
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

/// A white card with a thin border, the community's building block.
class CmCard extends StatelessWidget {
  const CmCard({super.key, required this.child, this.margin});

  final Widget child;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: margin ?? const EdgeInsets.only(bottom: 12),
    child: Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Dash.line),
      ),
      child: Padding(padding: const EdgeInsets.all(14), child: child),
    ),
  );
}

/// Asks for text; the dialog owns its controller.
Future<String?> askCmText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  bool required = true,
  int lines = 3,
  int max = 500,
}) => showDialog<String>(
  context: context,
  builder: (_) => _CmPrompt(
    title: title,
    label: label,
    initial: initial,
    required: required,
    lines: lines,
    max: max,
  ),
);

class _CmPrompt extends StatefulWidget {
  const _CmPrompt({
    required this.title,
    required this.label,
    required this.initial,
    required this.required,
    required this.lines,
    required this.max,
  });

  final String title;
  final String label;
  final String initial;
  final bool required;
  final int lines;
  final int max;

  @override
  State<_CmPrompt> createState() => _CmPromptState();
}

class _CmPromptState extends State<_CmPrompt> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 440,
      child: TextField(
        controller: _c,
        autofocus: true,
        maxLines: widget.lines,
        maxLength: widget.max,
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

/// Choose a reason (and an optional explanation) for a report.
Future<({String reason, String? details})?> askReport(BuildContext context) =>
    showDialog<({String reason, String? details})>(
      context: context,
      builder: (_) => const _ReportDialog(),
    );

class _ReportDialog extends StatefulWidget {
  const _ReportDialog();

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _details = TextEditingController();
  String? _reason;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('cmReportTitle')),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final r in reportReasons)
                    RadioListTile<String>(
                      dense: true,
                      title: Text(context.tr('cmReason_$r')),
                      value: r,
                    ),
                ],
              ),
            ),
            TextField(
              controller: _details,
              maxLines: 2,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: context.tr('cmReportDetails'),
                border: const OutlineInputBorder(),
              ),
            ),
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
        onPressed: _reason == null
            ? null
            : () => Navigator.pop(context, (
                reason: _reason!,
                details: _details.text.trim().isEmpty
                    ? null
                    : _details.text.trim(),
              )),
        style: FilledButton.styleFrom(backgroundColor: Dash.navy),
        child: Text(context.tr('cmSendReport')),
      ),
    ],
  );
}
