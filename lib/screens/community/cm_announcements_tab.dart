import '../../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';

/// Official announcements: clearly different from ordinary posts. Leaders
/// publish, edit, pin and archive them; everyone in the choir reads them.
/// Archived means switched off or past its expiry; nothing is erased.
class CmAnnouncementsTab extends StatefulWidget {
  const CmAnnouncementsTab({super.key, required this.ctx});

  final CmCtx ctx;

  @override
  State<CmAnnouncementsTab> createState() => _CmAnnouncementsTabState();
}

class _CmAnnouncementsTabState extends State<CmAnnouncementsTab> {
  List<Announcement> _rows = [];
  bool _archived = false;
  bool _leader = false;
  bool _loading = true;
  String? _error;
  int _total = 0;
  int _page = 0;
  static const _size = 20;

  CmCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await c.service.announcements(
        c.choirId,
        archived: _archived,
        page: _page,
        size: _size,
      );
      if (!mounted) return;
      setState(() {
        _rows = r.rows;
        _total = r.total;
        _leader = r.leader;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _edit([Announcement? a]) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _AnnouncementDialog(ctx: c, announcement: a),
    );
    if (done == true) await _load();
  }

  Future<void> _pin(Announcement a) async {
    final err = await c.service.pinAnnouncement(a.id, !a.pinned);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _archive(Announcement a, bool archive) async {
    final err = await c.service.archiveAnnouncement(a.id, archive);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM y, HH:mm');
    final now = DateTime.now();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              FilterChip(
                label: Text(context.tr('cmArchive')),
                selected: _archived,
                onSelected: (v) {
                  _archived = v;
                  _page = 0;
                  _load();
                },
              ),
              if (_leader)
                FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.campaign_outlined, size: 18),
                  label: Text(context.tr('cmNewAnnouncement')),
                  style: FilledButton.styleFrom(backgroundColor: Dash.navy),
                ),
            ],
          ),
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
                onPressed: _load,
                child: Text(context.tr('retry')),
              ),
            )
          else if (_rows.isEmpty)
            CmMessage(
              icon: Icons.campaign_outlined,
              title: context.tr(
                _archived ? 'cmNoArchived' : 'cmNoAnnouncements',
              ),
              body: context.tr('cmNoAnnouncementsBody'),
            )
          else
            for (final a in _rows)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Dash.line),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 5,
                        color: switch (a.priority) {
                          'urgent' => Dash.absent,
                          'important' => Dash.gold,
                          _ => Dash.navy,
                        },
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.campaign,
                                    size: 18,
                                    color: Dash.navy,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    context.tr('cmOfficial'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Dash.navy,
                                    ),
                                  ),
                                  if (a.pinned) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.push_pin,
                                      size: 14,
                                      color: Dash.gold,
                                    ),
                                    Text(
                                      context.tr('cmPinned'),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Dash.gold,
                                      ),
                                    ),
                                  ],
                                  if (a.priority != 'normal') ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      context.tr('cmPriority_${a.priority}'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: a.priority == 'urgent'
                                            ? Dash.absent
                                            : Dash.gold,
                                      ),
                                    ),
                                  ],
                                  const Spacer(),
                                  if (_leader)
                                    PopupMenuButton<String>(
                                      onSelected: (v) {
                                        switch (v) {
                                          case 'edit':
                                            _edit(a);
                                          case 'pin':
                                            _pin(a);
                                          case 'archive':
                                            _archive(a, true);
                                          case 'restore':
                                            _archive(a, false);
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        if (!_archived) ...[
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: Text(context.tr('cmEdit')),
                                          ),
                                          PopupMenuItem(
                                            value: 'pin',
                                            child: Text(
                                              context.tr(
                                                a.pinned ? 'cmUnpin' : 'cmPin',
                                              ),
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'archive',
                                            child: Text(
                                              context.tr('cmArchiveIt'),
                                            ),
                                          ),
                                        ] else
                                          PopupMenuItem(
                                            value: 'restore',
                                            child: Text(
                                              context.tr('cmRestore'),
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                a.subject,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Dash.navy,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(a.content),
                              const SizedBox(height: 8),
                              Text(
                                [
                                  a.senderName,
                                  f.format(a.createdAt),
                                  if (a.updatedAt != null)
                                    context.tr('cmEdited'),
                                  if (a.expiresAt != null)
                                    '${context.tr(a.isExpired(now) ? 'cmExpired' : 'cmExpires')} ${f.format(a.expiresAt!)}',
                                ].join(' · '),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Dash.mute,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          if (_total > _size)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  onPressed: _page > 0
                      ? () {
                          _page--;
                          _load();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${_page + 1} / ${(_total + _size - 1) ~/ _size}'),
                IconButton(
                  onPressed: (_page + 1) * _size < _total
                      ? () {
                          _page++;
                          _load();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _AnnouncementDialog extends StatefulWidget {
  const _AnnouncementDialog({required this.ctx, this.announcement});

  final CmCtx ctx;
  final Announcement? announcement;

  @override
  State<_AnnouncementDialog> createState() => _AnnouncementDialogState();
}

class _AnnouncementDialogState extends State<_AnnouncementDialog> {
  late final _subject = TextEditingController(
    text: widget.announcement?.subject ?? '',
  );
  late final _content = TextEditingController(
    text: widget.announcement?.content ?? '',
  );
  late String _priority = widget.announcement?.priority ?? 'normal';
  late DateTime? _expires = widget.announcement?.expiresAt;
  bool _pin = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_subject.text.trim().isEmpty || _content.text.trim().isEmpty) {
      setState(() => _error = context.tr('cmAnnouncementEmpty'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final c = widget.ctx;
    final a = widget.announcement;
    final err = a == null
        ? await c.service.publishAnnouncement(
            choirId: c.choirId,
            subject: _subject.text,
            content: _content.text,
            priority: _priority,
            expires: _expires,
            pin: _pin,
          )
        : await c.service.updateAnnouncement(
            a.id,
            subject: _subject.text,
            content: _content.text,
            priority: _priority,
            expires: _expires,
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
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      context.tr(
        widget.announcement == null
            ? 'cmNewAnnouncement'
            : 'cmEditAnnouncement',
      ),
    ),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _subject,
              autofocus: true,
              maxLength: 200,
              decoration: InputDecoration(
                labelText: context.tr('evTitle'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _content,
              minLines: 4,
              maxLines: 8,
              decoration: InputDecoration(
                labelText: context.tr('cmMessage'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _priority,
              decoration: InputDecoration(
                labelText: context.tr('cmPriority'),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final p in const ['normal', 'important', 'urgent'])
                  DropdownMenuItem(
                    value: p,
                    child: Text(context.tr('cmPriority_$p')),
                  ),
              ],
              onChanged: (v) => setState(() => _priority = v ?? 'normal'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate:
                            _expires ??
                            DateTime.now().add(const Duration(days: 7)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2100),
                      );
                      if (d != null)
                        setState(
                          () => _expires = DateTime(
                            d.year,
                            d.month,
                            d.day,
                            23,
                            59,
                          ),
                        );
                    },
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(
                      _expires == null
                          ? context.tr('cmNoExpiry')
                          : '${context.tr('cmExpires')} ${DateFormat('d MMM y').format(_expires!)}',
                    ),
                  ),
                ),
                if (_expires != null)
                  IconButton(
                    onPressed: () => setState(() => _expires = null),
                    icon: const Icon(Icons.clear),
                  ),
              ],
            ),
            if (widget.announcement == null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('cmPinToTop')),
                value: _pin,
                onChanged: (v) => setState(() => _pin = v),
              ),
            if (widget.announcement == null)
              Text(
                context.tr('cmAnnouncementNotifies'),
                style: TextStyle(fontSize: 11, color: Dash.mute),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Dash.absent),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(context.tr('cancel')),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        style: FilledButton.styleFrom(backgroundColor: Dash.navy),
        child: Text(
          context.tr(widget.announcement == null ? 'cmPublish' : 'evSave'),
        ),
      ),
    ],
  );
}
