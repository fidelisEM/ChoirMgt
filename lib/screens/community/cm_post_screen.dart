import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';
import 'cm_post_card.dart';

/// One post with its whole text and its discussion: comments, one level of
/// replies, editing and withdrawing your own, and reporting others'.
class CmPostScreen extends StatefulWidget {
  const CmPostScreen({super.key, required this.ctx, required this.post});

  final CmCtx ctx;
  final CommunityPost post;

  @override
  State<CmPostScreen> createState() => _CmPostScreenState();
}

class _CmPostScreenState extends State<CmPostScreen> {
  late CommunityPost _post = widget.post;
  List<CommunityComment> _comments = [];
  final _input = TextEditingController();
  CommunityComment? _replyTo;
  bool _loading = true;
  bool _sending = false;

  CmCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final list = await c.service.comments(_post.id);
    if (!mounted) return;
    setState(() {
      _comments = list;
      _loading = false;
    });
  }

  Future<void> _react(String? reaction) async {
    final before = _post;
    setState(() => _post = _post.withReaction(reaction));
    final err = await c.service.react(_post.id, c.me, reaction);
    if (!mounted) return;
    if (err != null) {
      setState(() => _post = before);
      c.toast(context, err, error: true);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    final err = await c.service.addComment(
      _post.id,
      c.me,
      text,
      parentId: _replyTo?.id,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (err != null) {
      c.toast(context, err, error: true);
      return;
    }
    _input.clear();
    setState(() => _replyTo = null);
    await _load();
  }

  Future<void> _report({String? commentId}) async {
    final r = await askReport(context);
    if (r == null) return;
    final err = await c.service.report(
      reporterId: c.me,
      reason: r.reason,
      details: r.details,
      postId: commentId == null ? _post.id : null,
      commentId: commentId,
    );
    if (!mounted) return;
    c.toast(
      context,
      err == null
          ? context.tr('cmReportSent')
          : (err.contains('duplicate') ? context.tr('cmAlreadyReported') : err),
      error: err != null && !err.contains('duplicate'),
    );
    await _load();
  }

  Future<void> _editComment(CommunityComment k) async {
    final text = await askCmText(
      context,
      title: context.tr('cmEditComment'),
      label: context.tr('cmComment'),
      initial: k.body ?? '',
      max: 1000,
    );
    if (text == null) return;
    final err = await c.service.editComment(k.id, text);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _withdrawComment(CommunityComment k) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(d.tr('cmWithdrawComment')),
        content: Text(d.tr('cmWithdrawCommentBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(d.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(d.tr('pjConfirm')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final err = await c.service.withdrawComment(k.id);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _moderateComment(CommunityComment k) async {
    final why = await askCmText(
      context,
      title: context.tr('cmHideComment'),
      label: context.tr('pjReason'),
    );
    if (why == null) return;
    final err = await c.service.moderate('comment', k.id, 'hide', note: why);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y, HH:mm');
    final threads = threaded(_comments);
    return Scaffold(
      backgroundColor: Dash.paper,
      appBar: AppBar(
        title: Text(context.tr('cmPost')),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CmPostCard(
                  ctx: c,
                  post: _post,
                  full: true,
                  onReact: _post.isDraft ? null : _react,
                  onReport: () => _report(),
                ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (threads.isEmpty)
                  CmMessage(
                    icon: Icons.chat_bubble_outline,
                    title: context.tr('cmNoComments'),
                  )
                else
                  for (final k in threads)
                    Padding(
                      padding: EdgeInsets.only(
                        left: k.parentId == null ? 0 : 32,
                      ),
                      child: CmCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CmAvatar(
                                  name: k.authorName,
                                  photo: k.authorPhoto,
                                  radius: 14,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${k.authorName} · ${f.format(k.createdAt)}${k.editedAt == null ? '' : ' · ${context.tr('cmEdited')}'}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Dash.mute,
                                    ),
                                  ),
                                ),
                                if (k.isPublished || k.authorId == c.me)
                                  PopupMenuButton<String>(
                                    onSelected: (v) {
                                      switch (v) {
                                        case 'edit':
                                          _editComment(k);
                                        case 'withdraw':
                                          _withdrawComment(k);
                                        case 'report':
                                          _report(commentId: k.id);
                                        case 'hide':
                                          _moderateComment(k);
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      if (k.authorId == c.me &&
                                          k.isPublished) ...[
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text(
                                            context.tr('cmEditComment'),
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'withdraw',
                                          child: Text(context.tr('cmWithdraw')),
                                        ),
                                      ] else if (k.authorId != c.me &&
                                          k.isPublished) ...[
                                        PopupMenuItem(
                                          value: 'report',
                                          enabled: !k.iReported,
                                          child: Text(
                                            k.iReported
                                                ? context.tr('cmReported')
                                                : context.tr('cmReport'),
                                          ),
                                        ),
                                        if (c.moderator)
                                          PopupMenuItem(
                                            value: 'hide',
                                            child: Text(context.tr('cmHide')),
                                          ),
                                      ],
                                    ],
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            if (k.isPublished ||
                                (k.body != null && k.authorId == c.me))
                              Text(k.body ?? '')
                            else
                              Text(
                                context.tr(
                                  k.status == 'hidden'
                                      ? 'cmCommentHidden'
                                      : 'cmCommentWithdrawn',
                                ),
                                style: const TextStyle(
                                  color: Dash.mute,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            if (k.isPublished &&
                                k.parentId == null &&
                                _post.commentsEnabled)
                              TextButton(
                                onPressed: () => setState(() => _replyTo = k),
                                child: Text(context.tr('cmReply')),
                              ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
          if (_post.commentsEnabled && !_post.isDraft)
            SafeArea(
              top: false,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_replyTo != null)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              context
                                  .tr('cmReplyingTo')
                                  .replaceAll('{name}', _replyTo!.authorName),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Dash.mute,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => _replyTo = null),
                            icon: const Icon(Icons.close, size: 16),
                          ),
                        ],
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 1000,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: context.tr('cmWriteComment'),
                              counterText: '',
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: context.tr('cmSend'),
                          onPressed: _sending || _input.text.trim().isEmpty
                              ? null
                              : _send,
                          icon: const Icon(Icons.send, color: Dash.navy),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
