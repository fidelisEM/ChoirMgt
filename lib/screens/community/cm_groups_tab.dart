import 'package:flutter/material.dart';

import '../../utils/app_translations.dart';
import '../../utils/community_feed.dart';
import '../../widgets/dashboard/dash_palette.dart';
import 'cm_common.dart';
import 'cm_feed_list.dart';

/// Small spaces inside the choir: voice parts, music teams, welfare teams.
/// Leaders create a group and choose its administrator; the administrator
/// adds and removes members. Only members (and leaders) can read its posts.
class CmGroupsTab extends StatelessWidget {
  const CmGroupsTab({super.key, required this.ctx});

  final CmCtx ctx;

  Future<void> _create(BuildContext context) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _GroupDialog(ctx: ctx),
    );
    if (done == true) await ctx.reload();
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: ctx.reload,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (ctx.leader)
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: () => _create(context),
              icon: const Icon(Icons.group_add, size: 18),
              label: Text(context.tr('cmNewGroup')),
              style: FilledButton.styleFrom(backgroundColor: Dash.navy),
            ),
          ),
        const SizedBox(height: 12),
        if (ctx.groups.isEmpty)
          CmMessage(
            icon: Icons.groups_outlined,
            title: context.tr('cmNoGroups'),
            body: context.tr('cmNoGroupsBody'),
          ),
        for (final g in ctx.groups)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const Icon(Icons.groups, color: Dash.navy),
              title: Text(
                g.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${g.description.isEmpty ? '' : '${g.description}\n'}'
                '${context.tr('cmMembersN').replaceAll('{n}', '${g.members}')}',
              ),
              trailing: g.mine || g.iAdmin
                  ? const Icon(Icons.chevron_right)
                  : Text(
                      context.tr('cmNotMember'),
                      style: const TextStyle(color: Dash.mute, fontSize: 12),
                    ),
              onTap: g.mine || g.iAdmin
                  ? () async {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => CmGroupScreen(ctx: ctx, group: g),
                        ),
                      );
                      await ctx.reload();
                    }
                  : null,
            ),
          ),
      ],
    ),
  );
}

class _GroupDialog extends StatefulWidget {
  const _GroupDialog({required this.ctx});

  final CmCtx ctx;

  @override
  State<_GroupDialog> createState() => _GroupDialogState();
}

class _GroupDialogState extends State<_GroupDialog> {
  final _name = TextEditingController();
  final _desc = TextEditingController();
  String? _admin;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.tr('gvNameRequired'));
      return;
    }
    if (_admin == null) {
      setState(() => _error = context.tr('cmPickAdmin'));
      return;
    }
    setState(() => _saving = true);
    final c = widget.ctx;
    final err = await c.service.createGroup(
      choirId: c.choirId,
      name: _name.text,
      description: _desc.text,
      adminUserId: _admin!,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err.contains('duplicate') ? context.tr('cmGroupExists') : err;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('cmNewGroup')),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.tr('cmGroupName'),
                border: const OutlineInputBorder(),
              ),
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
            DropdownButtonFormField<String?>(
              initialValue: _admin,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: context.tr('cmGroupAdmin'),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final m in widget.ctx.members)
                  DropdownMenuItem(
                    value: m.userId,
                    child: Text(m.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _admin = v),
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
        child: Text(context.tr('evSave')),
      ),
    ],
  );
}

/// One group: its posts, and its members for the people who run it.
class CmGroupScreen extends StatefulWidget {
  const CmGroupScreen({super.key, required this.ctx, required this.group});

  final CmCtx ctx;
  final CommunityGroup group;

  @override
  State<CmGroupScreen> createState() => _CmGroupScreenState();
}

class _CmGroupScreenState extends State<CmGroupScreen> {
  List<Map<String, dynamic>> _people = [];

  CmCtx get c => widget.ctx;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await c.service.groupPeople(widget.group.id);
    if (mounted) setState(() => _people = p);
  }

  Future<void> _add() async {
    final taken = {for (final p in _people) '${p['user_id']}'};
    final free = [
      for (final m in c.members)
        if (!taken.contains(m.userId)) m,
    ];
    final m = await showDialog<CmMember>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text(d.tr('cmAddMember')),
        children: [
          SizedBox(
            width: 360,
            height: 340,
            child: ListView(
              children: [
                for (final x in free)
                  ListTile(
                    dense: true,
                    title: Text(x.name),
                    onTap: () => Navigator.pop(d, x),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (m == null) return;
    final err = await c.service.addGroupMember(widget.group.id, m.userId, c.me);
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  Future<void> _remove(Map<String, dynamic> p) async {
    final err = await c.service.removeGroupMember(
      widget.group.id,
      '${p['user_id']}',
    );
    if (!mounted) return;
    if (err != null) c.toast(context, err, error: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: Dash.paper,
        appBar: AppBar(
          title: Text(g.name),
          backgroundColor: Dash.navy,
          foregroundColor: Colors.white,
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Dash.gold,
            tabs: [
              Tab(text: context.tr('cmGroupPosts')),
              Tab(text: context.tr('cmGroupMembers')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            CmFeedList(ctx: c, groupId: g.id),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (g.iAdmin)
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: _add,
                      icon: const Icon(Icons.person_add_alt, size: 18),
                      label: Text(context.tr('cmAddMember')),
                      style: FilledButton.styleFrom(backgroundColor: Dash.navy),
                    ),
                  ),
                for (final p in _people)
                  ListTile(
                    leading: CmAvatar(
                      name: '${p['name'] ?? ''}',
                      photo: p['photo'] as String?,
                    ),
                    title: Text('${p['name'] ?? ''}'),
                    subtitle: Text(
                      context.tr(
                        p['role'] == 'admin'
                            ? 'cmGroupAdminRole'
                            : 'cmGroupMemberRole',
                      ),
                    ),
                    trailing:
                        (g.iAdmin && p['role'] != 'admin') ||
                            '${p['user_id']}' == c.me
                        ? IconButton(
                            tooltip: context.tr('cmRemove'),
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: () => _remove(p),
                          )
                        : null,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
