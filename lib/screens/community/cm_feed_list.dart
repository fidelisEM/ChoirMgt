import '../../theme/app_colors.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';
import 'cm_composer_screen.dart';
import 'cm_post_card.dart';
import 'cm_post_screen.dart';

/// A page-by-page list of posts: the main feed, the prayer and welfare space,
/// or one group's posts. Search, filters and sorting go to the database; the
/// reader only ever receives posts they may read.
class CmFeedList extends StatefulWidget {
  const CmFeedList({
    super.key,
    required this.ctx,
    this.prayer = false,
    this.groupId,
    this.header,
  });

  final CmCtx ctx;

  /// Show the prayer and welfare posts instead of the main feed.
  final bool prayer;
  final String? groupId;

  /// Shown above the list (for example the pinned announcements).
  final Widget? header;

  @override
  State<CmFeedList> createState() => _CmFeedListState();
}

class _CmFeedListState extends State<CmFeedList> {
  final _search = TextEditingController();
  Timer? _debounce;
  int _seq = 0;
  String _filter = 'all';
  FeedSort _sort = FeedSort.newest;
  bool _drafts = false;
  final List<CommunityPost> _posts = [];
  int _total = 0;
  int _page = 0;
  bool _loading = true;
  bool _more = false;
  String? _error;

  CmCtx get c => widget.ctx;

  List<String>? get _kinds => widget.groupId != null
      ? null
      : widget.prayer
      ? prayerKinds
      : (feedFilters[_filter] ?? mainFeedKinds);

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    final mine = ++_seq;
    if (reset) _page = 0;
    setState(() {
      if (reset) {
        _loading = true;
        _error = null;
      } else {
        _more = true;
      }
    });
    try {
      final page = await c.service.feed(
        c.choirId,
        FeedQuery(
          kinds: _kinds,
          groupId: widget.groupId,
          text: _search.text,
          sort: _sort,
          drafts: _drafts,
          page: _page,
        ),
      );
      if (!mounted || mine != _seq) return;
      setState(() {
        if (reset) _posts.clear();
        _posts.addAll(page.rows);
        _total = page.total;
        _loading = false;
        _more = false;
      });
    } catch (e) {
      if (!mounted || mine != _seq) return;
      setState(() {
        _error = '$e';
        _loading = false;
        _more = false;
      });
    }
  }

  void _typed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load(reset: true);
    });
  }

  Future<void> _compose() async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CmComposerScreen(
          ctx: c,
          prayer: widget.prayer,
          groupId: widget.groupId,
        ),
      ),
    );
    if (done == true) await _load(reset: true);
  }

  Future<void> _open(CommunityPost p) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CmPostScreen(ctx: c, post: p),
      ),
    );
    if (mounted) await _load(reset: true);
  }

  Future<void> _react(int i, String? reaction) async {
    final p = _posts[i];
    setState(() => _posts[i] = p.withReaction(reaction));
    final err = await c.service.react(p.id, c.me, reaction);
    if (!mounted) return;
    if (err != null) {
      setState(() => _posts[i] = p);
      c.toast(context, err, error: true);
    }
  }

  Future<void> _report(CommunityPost p) async {
    final r = await askReport(context);
    if (r == null) return;
    final err = await c.service.report(
      reporterId: c.me,
      reason: r.reason,
      details: r.details,
      postId: p.id,
    );
    if (!mounted) return;
    c.toast(
      context,
      err == null
          ? context.tr('cmReportSent')
          : (err.contains('duplicate') ? context.tr('cmAlreadyReported') : err),
      error: err != null && !err.contains('duplicate'),
    );
    await _load(reset: true);
  }

  Future<void> _edit(CommunityPost p) async {
    final text = await askCmText(
      context,
      title: context.tr('cmEditPost'),
      label: context.tr('cmWrite'),
      initial: p.body,
      lines: 6,
      max: maxBodyLength,
    );
    if (text == null) return;
    final err = await c.service.editPost(
      p.id,
      title: p.title,
      body: text,
      publish: p.isDraft ? true : null,
    );
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load(reset: true);
  }

  Future<void> _withdraw(CommunityPost p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(d.tr('cmWithdraw')),
        content: Text(d.tr('cmWithdrawBody')),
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
    final err = await c.service.withdrawPost(p.id);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load(reset: true);
  }

  Future<void> _hide(CommunityPost p) async {
    final why = await askCmText(
      context,
      title: context.tr('cmHidePost'),
      label: context.tr('pjReason'),
    );
    if (why == null) return;
    final err = await c.service.moderate('post', p.id, 'hide', note: why);
    if (!mounted) return;
    c.toast(context, err ?? context.tr('cmHiddenDone'), error: err != null);
    await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final grouped = widget.groupId != null;
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          if (widget.header != null) widget.header!,
          CmCard(
            child: InkWell(
              onTap: _compose,
              child: Row(
                children: [
                  CmAvatar(name: c.myName),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.tr(
                        widget.prayer ? 'cmSharePrayer' : 'cmShareSomething',
                      ),
                      style: TextStyle(color: Dash.mute),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _compose,
                    icon: const Icon(Icons.edit, size: 16),
                    label: Text(
                      context.tr(
                        widget.prayer ? 'cmNewPrayer' : 'cmCreatePost',
                      ),
                    ),
                    style: FilledButton.styleFrom(backgroundColor: Dash.navy),
                  ),
                ],
              ),
            ),
          ),
          if (widget.prayer)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                context.tr('cmPrayerIntro'),
                style: TextStyle(color: Dash.mute, fontSize: 12),
              ),
            ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _search,
                  onChanged: _typed,
                  decoration: InputDecoration(
                    hintText: context.tr('cmSearchHint'),
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: AppColors.surface,
                  ),
                ),
              ),
              DropdownButton<FeedSort>(
                value: _sort,
                underline: const SizedBox.shrink(),
                items: [
                  for (final s in FeedSort.values)
                    DropdownMenuItem(
                      value: s,
                      child: Text(context.tr('cmSort_${s.name}')),
                    ),
                ],
                onChanged: (v) {
                  _sort = v ?? FeedSort.newest;
                  _load(reset: true);
                },
              ),
              FilterChip(
                label: Text(context.tr('cmMyDrafts')),
                selected: _drafts,
                onSelected: (v) {
                  _drafts = v;
                  _load(reset: true);
                },
              ),
            ],
          ),
          if (!widget.prayer && !grouped) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final k in feedFilters.keys)
                  ChoiceChip(
                    label: Text(context.tr('cmFilter_$k')),
                    selected: _filter == k,
                    onSelected: (_) {
                      _filter = k;
                      _load(reset: true);
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            CmMessage(
              icon: Icons.error_outline,
              title: context.tr('cmLoadFailed'),
              body: _error!,
              action: TextButton(
                onPressed: () => _load(reset: true),
                child: Text(context.tr('retry')),
              ),
            )
          else if (_posts.isEmpty)
            CmMessage(
              icon: Icons.forum_outlined,
              title: context.tr(
                _search.text.trim().isNotEmpty || _filter != 'all' || _drafts
                    ? 'cmNoMatch'
                    : 'cmNoPosts',
              ),
              body: context.tr('cmNoPostsBody'),
            )
          else ...[
            for (var i = 0; i < _posts.length; i++)
              CmPostCard(
                key: ValueKey('post-${_posts[i].id}'),
                ctx: c,
                post: _posts[i],
                onReact: _posts[i].isDraft ? null : (r) => _react(i, r),
                onOpen: () => _open(_posts[i]),
                onReport: () => _report(_posts[i]),
                onEdit: () => _edit(_posts[i]),
                onWithdraw: () => _withdraw(_posts[i]),
                onModerate: () => _hide(_posts[i]),
              ),
            if (_posts.length < _total)
              Center(
                child: _more
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(),
                      )
                    : TextButton(
                        onPressed: () {
                          _page++;
                          _load();
                        },
                        child: Text(context.tr('cmLoadMore')),
                      ),
              ),
          ],
        ],
      ),
    );
  }
}
