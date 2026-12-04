import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';

/// One post: who wrote it, what kind it is, who can read it, the text, a
/// picture or document, the reactions and the comment count.
class CmPostCard extends StatefulWidget {
  const CmPostCard({
    super.key,
    required this.ctx,
    required this.post,
    this.onReact,
    this.onOpen,
    this.onReport,
    this.onEdit,
    this.onWithdraw,
    this.onModerate,
    this.full = false,
  });

  final CmCtx ctx;
  final CommunityPost post;

  /// The tapped reaction; the card shows it at once and the parent saves it.
  final void Function(String? reaction)? onReact;
  final VoidCallback? onOpen;
  final VoidCallback? onReport;
  final VoidCallback? onEdit;
  final VoidCallback? onWithdraw;
  final VoidCallback? onModerate;

  /// The whole text, as on the post's own page.
  final bool full;

  @override
  State<CmPostCard> createState() => _CmPostCardState();
}

class _CmPostCardState extends State<CmPostCard> {
  Future<String?>? _url;

  CommunityPost get p => widget.post;

  @override
  void initState() {
    super.initState();
    if (p.mediaPath != null) _url = widget.ctx.service.mediaUrl(p.mediaPath!);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final mine = p.authorId == widget.ctx.me;
    final color = kindColor(p.kind);
    final badge = p.visibility == 'choir'
        ? null
        : context.tr('cmVis_${p.visibility}');
    return CmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CmAvatar(name: p.authorName, photo: p.authorPhoto),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.authorName,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${timeAgo(context, p.createdAt, now)}'
                      '${p.editedAt == null ? '' : ' · ${context.tr('cmEdited')}'}',
                      style: const TextStyle(fontSize: 12, color: Dash.mute),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: context.tr('mdActions'),
                onSelected: (v) {
                  switch (v) {
                    case 'edit':
                      widget.onEdit?.call();
                    case 'withdraw':
                      widget.onWithdraw?.call();
                    case 'report':
                      widget.onReport?.call();
                    case 'moderate':
                      widget.onModerate?.call();
                  }
                },
                itemBuilder: (_) => [
                  if (mine && widget.onEdit != null)
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(context.tr('cmEditPost')),
                    ),
                  if (mine && widget.onWithdraw != null)
                    PopupMenuItem(
                      value: 'withdraw',
                      child: Text(context.tr('cmWithdraw')),
                    ),
                  if (!mine && widget.onReport != null)
                    PopupMenuItem(
                      value: 'report',
                      enabled: !p.iReported,
                      child: Text(
                        p.iReported
                            ? context.tr('cmReported')
                            : context.tr('cmReport'),
                      ),
                    ),
                  if (!mine &&
                      widget.ctx.moderator &&
                      widget.onModerate != null)
                    PopupMenuItem(
                      value: 'moderate',
                      child: Text(context.tr('cmHide')),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _chip(context.tr('cmKind_${p.kind}'), color),
              if (badge != null)
                _chip(badge, Dash.mute, icon: Icons.lock_outline),
              if (p.groupName != null)
                _chip(
                  p.groupName!,
                  Dash.navyLight,
                  icon: Icons.groups_outlined,
                ),
              if (p.isDraft) _chip(context.tr('evDraft'), Dash.late),
            ],
          ),
          if (p.aboutName != null && p.aboutName!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                context.tr('cmCelebrating').replaceAll('{name}', p.aboutName!),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Dash.gold,
                ),
              ),
            ),
          if (p.title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                p.title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Dash.navy,
                ),
              ),
            ),
          if (p.body.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                p.body,
                maxLines: widget.full ? null : 8,
                overflow: widget.full
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
              ),
            ),
          if (_url != null) _media(context),
          const SizedBox(height: 10),
          if (widget.onReact != null) _reactionBar(context),
          Row(
            children: [
              if (p.reactionTotal > 0)
                Text(
                  [
                    for (final r in reactionKinds)
                      if ((p.reactions[r] ?? 0) > 0)
                        '${p.reactions[r]} ${context.tr('cmReaction_$r')}',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: Dash.mute),
                ),
              const Spacer(),
              if (p.commentsEnabled && !p.isDraft)
                TextButton.icon(
                  onPressed: widget.onOpen,
                  icon: const Icon(Icons.chat_bubble_outline, size: 16),
                  label: Text(
                    p.commentCount == 0
                        ? context.tr('cmComment')
                        : context
                              .tr('cmCommentsN')
                              .replaceAll('{n}', '${p.commentCount}'),
                  ),
                )
              else if (!p.commentsEnabled)
                Text(
                  context.tr('cmCommentsOff'),
                  style: const TextStyle(fontSize: 12, color: Dash.mute),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color c, {IconData? icon}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: c.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: c),
          const SizedBox(width: 3),
        ],
        Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c),
        ),
      ],
    ),
  );

  Widget _media(BuildContext context) => FutureBuilder<String?>(
    future: _url,
    builder: (context, snap) {
      final url = snap.data;
      if (snap.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(12),
          child: LinearProgressIndicator(),
        );
      }
      if (url == null) {
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            context.tr('cmMediaUnavailable'),
            style: const TextStyle(color: Dash.mute),
          ),
        );
      }
      if (p.mediaKind == 'image') {
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              url,
              fit: BoxFit.cover,
              width: double.infinity,
              height: widget.full ? null : 240,
              errorBuilder: (_, __, ___) =>
                  Text(context.tr('cmMediaUnavailable')),
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: OutlinedButton.icon(
          onPressed: () =>
              launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.description_outlined, size: 18),
          label: Text(p.mediaName ?? context.tr('cmDocument')),
        ),
      );
    },
  );

  Widget _reactionBar(BuildContext context) => Wrap(
    spacing: 2,
    children: [
      for (final r in reactionKinds)
        Tooltip(
          message: context.tr('cmReaction_$r'),
          child: IconButton(
            key: ValueKey('react-$r'),
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                widget.onReact!(nextReaction(mine: p.myReaction, tapped: r)),
            icon: Icon(
              p.myReaction == r ? reactionIconOn(r) : reactionIcon(r),
              size: 20,
              color: p.myReaction == r ? Dash.gold : Dash.mute,
            ),
          ),
        ),
    ],
  );

  void openUrl(String u) => launchUrl(Uri.parse(u));
}
