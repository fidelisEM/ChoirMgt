import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/member_directory_service.dart';
import '../../services/sheet_export.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/member_directory.dart';
import '../../utils/voice_part.dart';
import '../../widgets/dashboard/dash_basics.dart';
import '../../widgets/dashboard/dash_palette.dart';
import '../../widgets/member_dialogs.dart';
import '../../widgets/page_column.dart';
import 'add_member_screen.dart';
import 'edit_member_screen.dart';
import 'member_detail_screen.dart';

/// The choir's members: counts, search, filters, a table (cards on a phone),
/// pages, and changes to one or many members. The database searches, sorts and
/// pages; this screen only asks and shows.
class MembersListScreen extends StatefulWidget {
  const MembersListScreen({super.key, this.directory, this.testChoirId});

  final MemberDirectoryService? directory;

  /// Used by tests to skip the choir controller.
  final String? testChoirId;

  @override
  State<MembersListScreen> createState() => _MembersListScreenState();
}

class _MembersListScreenState extends State<MembersListScreen> {
  late final MemberDirectoryService _dir =
      widget.directory ?? MemberDirectoryService();
  final _search = TextEditingController();
  Timer? _debounce;
  int _seq = 0;

  MemberQuery _query = const MemberQuery();
  MemberPage? _page;
  MemberSummary? _summary;
  bool _loading = true;
  bool _summaryLoading = true;
  String? _error;
  bool _denied = false;
  String? _choirId;
  final Set<String> _selected = {};

  static const _sizes = [10, 20, 50, 100];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (widget.testChoirId != null) {
      _choirId = widget.testChoirId;
      return _reload();
    }
    final choirs = context.read<ChoirController>();
    final auth = context.read<AuthController>();
    final user = auth.currentUser;
    if (user != null && choirs.choirs.isEmpty) {
      await choirs.loadChoirs(userId: user.id, adminView: user.isAdmin);
    }
    if (!mounted) return;
    _choirId = choirs.selectedChoir?.id;
    if (_choirId == null) {
      setState(() => _loading = false);
      return;
    }
    await _reload();
  }

  String? get _choirName => widget.testChoirId != null
      ? 'Choir'
      : context.read<ChoirController>().selectedChoir?.name;

  bool get _canManage =>
      widget.testChoirId != null || context.can(ChoirPermission.manageMembers);

  Future<void> _reload() async {
    await Future.wait([_loadPage(), _loadSummary()]);
  }

  Future<void> _loadSummary() async {
    final id = _choirId;
    if (id == null) return;
    setState(() => _summaryLoading = true);
    final s = await _dir.summary(id);
    if (!mounted || id != _choirId) return;
    setState(() {
      _summary = s;
      _summaryLoading = false;
    });
  }

  Future<void> _loadPage() async {
    final id = _choirId;
    if (id == null) return;
    final mine = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
      _denied = false;
    });
    try {
      final page = await _dir.page(id, _query);
      if (!mounted || mine != _seq) return;
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || mine != _seq) return;
      final text = '$e';
      setState(() {
        _loading = false;
        _denied = text.contains('42501') || text.contains('Not allowed');
        _error = text;
      });
    }
  }

  /// Changing what is asked goes back to the first page and clears picks.
  void _ask(MemberQuery q) {
    _query = q.copyWith(page: 0);
    _selected.clear();
    _loadPage();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _ask(_query.copyWith(text: text));
    });
  }

  void _goToPage(int p) {
    _query = _query.copyWith(page: p);
    _loadPage();
  }

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Dash.absent : Dash.navy,
      ),
    );
  }

  // ------------------------------------------------------------ actions

  Future<void> _add() async {
    final id = _choirId;
    if (id == null) return;
    final done = await Get.to(
      () => AddMemberScreen(choirId: id, choirName: _choirName ?? ''),
    );
    if (done == true) _reload();
  }

  Future<void> _open(MemberRow m) async {
    await Get.to(() => MemberDetailScreen(member: m.toDetailMap()));
    if (mounted) _reload();
  }

  Future<void> _edit(MemberRow m) async {
    await Get.to(() => EditMemberScreen(member: m.toDetailMap()));
    if (mounted) _reload();
  }

  Future<void> _changeStatus(List<MemberRow> rows) async {
    if (rows.isEmpty) return;
    final choice = await showMemberStatusDialog(
      context,
      count: rows.length,
      name: rows.length == 1 ? rows.first.name : null,
      current: rows.length == 1 ? rows.first.status : null,
    );
    if (choice == null) return;
    final r = await _dir.setStatus(
      [for (final m in rows) m.id],
      choice.status,
      reason: choice.reason,
    );
    if (r.error != null) {
      _toast(r.error!, error: true);
      return;
    }
    _toast(context.tr('mdChanged').replaceAll('{n}', '${r.changed}'));
    _selected.clear();
    _reload();
  }

  Future<void> _changeVoice(List<MemberRow> rows) async {
    if (rows.isEmpty) return;
    final choice = await showMemberVoiceDialog(context, count: rows.length);
    if (choice == null) return;
    final r = await _dir.setVoicePart([
      for (final m in rows) m.id,
    ], choice.voice);
    if (r.error != null) {
      _toast(r.error!, error: true);
      return;
    }
    _toast(context.tr('mdChanged').replaceAll('{n}', '${r.changed}'));
    _selected.clear();
    _reload();
  }

  /// Exports the picked members, or every member matching the filters.
  Future<void> _export(String kind, {required bool picked}) async {
    final id = _choirId;
    if (id == null) return;
    try {
      var rows = await _dir.all(id, _query);
      if (picked) rows = rows.where((m) => _selected.contains(m.id)).toList();
      if (rows.isEmpty) {
        _toast(context.tr('memberNoMembersToExport'), error: true);
        return;
      }
      if (!mounted) return;
      final date = DateFormat('d MMM y');
      final user = context.read<AuthController>().currentUser;
      final sections = memberExportSections(
        rows: rows,
        choirName: _choirName ?? '',
        query: _query,
        contact: _page?.canSeeContact ?? false,
        t: context.tr,
        date: date.format,
        exportedBy: user?.fullName ?? '',
        exportedAt: DateTime.now(),
      );
      final saved = await saveSections(
        kind: kind,
        fileName: 'members_${DateFormat('yyyyMMdd').format(DateTime.now())}',
        title: '${context.tr('members')}: ${_choirName ?? ''}',
        subtitle: _choirName ?? '',
        period: date.format(DateTime.now()),
        currency: '',
        sections: sections,
      );
      _toast(
        saved != null
            ? context.tr('memberExportSuccess')
            : context.tr('memberExportFailed'),
        error: saved == null,
      );
    } catch (e) {
      _toast('${context.tr('memberExportFailedWithError')}: $e', error: true);
    }
  }

  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? _query.joinedFrom : _query.joinedTo) ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
    );
    if (d == null) return;
    _ask(from ? _query.copyWith(joinedFrom: d) : _query.copyWith(joinedTo: d));
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final hasChoir = _choirId != null;
    return Scaffold(
      backgroundColor: Dash.paper,
      appBar: AppBar(
        title: Text(context.tr('members')),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
        actions: [
          if (hasChoir && _canManage) ...[
            PopupMenuButton<String>(
              tooltip: context.tr('memberExportMembers'),
              icon: const Icon(Icons.download),
              onSelected: (k) => _export(k, picked: false),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'pdf',
                  child: Text(context.tr('memberExportAsPdf')),
                ),
                PopupMenuItem(
                  value: 'xlsx',
                  child: Text(context.tr('memberExportAsExcel')),
                ),
                PopupMenuItem(
                  value: 'csv',
                  child: Text(context.tr('memberExportAsCsv')),
                ),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: hasChoir && _canManage
          ? FloatingActionButton.extended(
              onPressed: _add,
              backgroundColor: Dash.gold,
              foregroundColor: Dash.navy,
              icon: const Icon(Icons.person_add),
              label: Text(context.tr('addMember')),
            )
          : null,
      body: PageColumn(
        maxWidth: 1200,
        child: !hasChoir && !_loading
            ? _NoChoir(onPicked: _pickChoir)
            : RefreshIndicator(
                onRefresh: _reload,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = box.maxWidth >= 860;
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                      children: [
                        Text(
                          context.tr('mdSubtitle'),
                          style: const TextStyle(color: Dash.mute),
                        ),
                        const SizedBox(height: 12),
                        _tiles(wide),
                        const SizedBox(height: 16),
                        _filters(wide),
                        const SizedBox(height: 12),
                        if (_selected.isNotEmpty) _bulkBar(),
                        _content(wide),
                        _pager(),
                      ],
                    );
                  },
                ),
              ),
      ),
    );
  }

  void _pickChoir(ChoirModel choir) {
    context.read<ChoirController>().selectChoir(choir);
    _choirId = choir.id;
    _summary = null;
    _ask(const MemberQuery());
    _loadSummary();
  }

  Widget _tiles(bool wide) {
    final s = _summary;
    String? fmt(int? v) => v?.toString();
    Widget tile(
      String key,
      IconData icon,
      int? value, {
      String? filter,
      VoidCallback? onTap,
    }) => DashStatTile(
      label: context.tr(key),
      icon: icon,
      value: fmt(value),
      unavailable: !_summaryLoading && value == null,
      loading: _summaryLoading,
      onTap: onTap,
    );
    final tiles = [
      tile(
        'mdTotal',
        Icons.groups,
        s?.total,
        onTap: () => _ask(_query.copyWith(status: null)),
      ),
      tile(
        'mdActive',
        Icons.check_circle_outline,
        s?.active,
        onTap: () => _ask(_query.copyWith(status: 'active')),
      ),
      tile(
        'mdInactive',
        Icons.pause_circle_outline,
        s?.inactive,
        onTap: () => _ask(_query.copyWith(status: 'inactive')),
      ),
      tile(
        'mdSuspended',
        Icons.block,
        s?.suspended,
        onTap: () => _ask(_query.copyWith(status: 'suspended')),
      ),
      tile(
        'mdPending',
        Icons.hourglass_empty,
        s?.pending,
        onTap: () => Get.toNamed('/join-requests'),
      ),
      tile(
        'mdNew',
        Icons.person_add_alt,
        s?.newMembers,
        onTap: () => _ask(
          _query.copyWith(
            status: 'active',
            joinedFrom: DateTime.now().subtract(const Duration(days: 30)),
          ),
        ),
      ),
    ];
    final cols = wide ? 6 : 2;
    return LayoutBuilder(
      builder: (context, box) {
        final w = (box.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final t in tiles) SizedBox(width: w, child: t)],
        );
      },
    );
  }

  Widget _filters(bool wide) {
    final q = _query;
    Widget drop<T>(
      String label,
      T? value,
      List<DropdownMenuItem<T?>> items,
      ValueChanged<T?> on,
    ) => SizedBox(
      width: wide ? 180 : double.infinity,
      child: DropdownButtonFormField<T?>(
        isExpanded: true,
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: const OutlineInputBorder(),
          filled: true,
          fillColor: Colors.white,
        ),
        items: items,
        onChanged: on,
      ),
    );
    final dateFmt = DateFormat('d MMM y');
    final children = <Widget>[
      drop<String>(context.tr('status'), q.status, [
        DropdownMenuItem(value: null, child: Text(context.tr('mdAll'))),
        for (final s in memberStatuses)
          DropdownMenuItem(value: s, child: Text(context.tr('mdStatus_$s'))),
      ], (v) => _ask(_query.copyWith(status: v))),
      drop<String>(context.tr('mdVoice'), q.voice, [
        DropdownMenuItem(value: null, child: Text(context.tr('mdAll'))),
        for (final v in voiceParts)
          DropdownMenuItem(value: v, child: Text(context.tr('mdVoice_$v'))),
        DropdownMenuItem(value: 'none', child: Text(context.tr('mdVoiceNone'))),
      ], (v) => _ask(_query.copyWith(voice: v))),
      drop<String>(context.tr('mdRoleFilter'), q.role, [
        DropdownMenuItem(value: null, child: Text(context.tr('mdAll'))),
        for (final r in MemberRole.values)
          DropdownMenuItem(
            value: r.name,
            child: Text(context.tr('mdRole_${r.name}')),
          ),
      ], (v) => _ask(_query.copyWith(role: v))),
      OutlinedButton.icon(
        onPressed: () => _pickDate(true),
        icon: const Icon(Icons.event, size: 18),
        label: Text(
          q.joinedFrom == null
              ? context.tr('mdJoinedFrom')
              : '${context.tr('mdJoinedFrom')}: ${dateFmt.format(q.joinedFrom!)}',
        ),
      ),
      OutlinedButton.icon(
        onPressed: () => _pickDate(false),
        icon: const Icon(Icons.event, size: 18),
        label: Text(
          q.joinedTo == null
              ? context.tr('mdJoinedTo')
              : '${context.tr('mdJoinedTo')}: ${dateFmt.format(q.joinedTo!)}',
        ),
      ),
      PopupMenuButton<MemberSort>(
        tooltip: context.tr('sort'),
        onSelected: (s) => _ask(
          _query.copyWith(
            sort: s,
            descending: s == _query.sort ? !_query.descending : false,
          ),
        ),
        itemBuilder: (_) => [
          for (final s in MemberSort.values)
            CheckedPopupMenuItem(
              value: s,
              checked: q.sort == s,
              child: Text(context.tr('mdSort_${s.name}')),
            ),
        ],
        child: Chip(
          avatar: Icon(
            q.descending ? Icons.arrow_downward : Icons.arrow_upward,
            size: 16,
          ),
          label: Text(context.tr('mdSort_${q.sort.name}')),
        ),
      ),
      if (q.filtered)
        TextButton.icon(
          onPressed: () {
            _search.clear();
            _ask(MemberQuery(sort: q.sort, descending: q.descending));
          },
          icon: const Icon(Icons.clear),
          label: Text(context.tr('mdClear')),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _search,
          onChanged: _onSearch,
          decoration: InputDecoration(
            hintText: context.tr(
              _page?.canSeeContact ?? true
                  ? 'mdSearchHint'
                  : 'mdSearchHintNoContact',
            ),
            prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(),
            filled: true,
            fillColor: Colors.white,
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: children),
      ],
    );
  }

  Widget _bulkBar() {
    final rows =
        _page?.rows.where((m) => _selected.contains(m.id)).toList() ??
        const <MemberRow>[];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Dash.goldSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            context.tr('mdSelected').replaceAll('{n}', '${rows.length}'),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Dash.navy,
            ),
          ),
          if (_canManage) ...[
            TextButton(
              onPressed: () => _changeStatus(rows),
              child: Text(context.tr('mdStatusTitle')),
            ),
            TextButton(
              onPressed: () => _changeVoice(rows),
              child: Text(context.tr('mdVoiceTitle')),
            ),
          ],
          PopupMenuButton<String>(
            onSelected: (k) => _export(k, picked: true),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pdf',
                child: Text(context.tr('memberExportAsPdf')),
              ),
              PopupMenuItem(
                value: 'xlsx',
                child: Text(context.tr('memberExportAsExcel')),
              ),
              PopupMenuItem(
                value: 'csv',
                child: Text(context.tr('memberExportAsCsv')),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                context.tr('memberExportMembers'),
                style: const TextStyle(
                  color: Dash.navyLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: () => setState(_selected.clear),
            child: Text(context.tr('mdClear')),
          ),
        ],
      ),
    );
  }

  Widget _content(bool wide) {
    if (_loading && _page == null) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return _Message(
        icon: _denied ? Icons.lock_outline : Icons.error_outline,
        title: context.tr(_denied ? 'mdDenied' : 'memberErrorLoadingMembers'),
        body: _denied ? context.tr('mdDeniedBody') : _error!,
        action: _denied
            ? null
            : TextButton(
                onPressed: _loadPage,
                child: Text(context.tr('retry')),
              ),
      );
    }
    final page = _page;
    if (page == null || page.rows.isEmpty) {
      return _Message(
        icon: Icons.people_outline,
        title: context.tr(
          _query.filtered ? 'memberNoMatchingMembers' : 'memberNoMembersFound',
        ),
        body: context.tr(
          _query.filtered ? 'memberAdjustSearchPrompt' : 'memberAddFirstPrompt',
        ),
      );
    }
    return Opacity(
      opacity: _loading ? 0.5 : 1,
      child: wide ? _table(page) : _cards(page),
    );
  }

  Color _statusColor(String s) => switch (s) {
    'active' => Dash.present,
    'suspended' => Dash.absent,
    _ => Dash.mute,
  };

  Widget _statusChip(String s) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: _statusColor(s).withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      context.tr('mdStatus_$s'),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _statusColor(s),
      ),
    ),
  );

  String _roles(MemberRow m) {
    final names = [
      for (final r in m.roleNames)
        if (r != MemberRole.choir.name) context.tr('mdRole_$r'),
    ];
    final text = names.isEmpty ? context.tr('mdRole_choir') : names.join(', ');
    return m.position == null ? text : '$text · ${m.position}';
  }

  Widget _avatar(MemberRow m) => CircleAvatar(
    radius: 18,
    backgroundColor: Dash.goldSoft,
    foregroundImage: m.photo == null || m.photo!.isEmpty
        ? null
        : NetworkImage(m.photo!),
    child: Text(
      m.name.isEmpty ? '?' : m.name.characters.first.toUpperCase(),
      style: const TextStyle(color: Dash.navy, fontWeight: FontWeight.w700),
    ),
  );

  Widget _menu(MemberRow m) => PopupMenuButton<String>(
    tooltip: context.tr('mdActions'),
    onSelected: (a) {
      switch (a) {
        case 'view':
          _open(m);
        case 'edit':
          _edit(m);
        case 'status':
          _changeStatus([m]);
        case 'voice':
          _changeVoice([m]);
      }
    },
    itemBuilder: (_) => [
      PopupMenuItem(value: 'view', child: Text(context.tr('mdViewProfile'))),
      if (_canManage) ...[
        PopupMenuItem(value: 'edit', child: Text(context.tr('mdEdit'))),
        PopupMenuItem(
          value: 'status',
          child: Text(context.tr('mdStatusTitle')),
        ),
        PopupMenuItem(value: 'voice', child: Text(context.tr('mdVoiceTitle'))),
      ],
    ],
  );

  Widget _table(MemberPage page) {
    final contact = page.canSeeContact;
    final date = DateFormat('d MMM y');
    final allPicked = page.rows.every((m) => _selected.contains(m.id));
    return Card(
      elevation: 0,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 860),
          child: DataTable(
            showCheckboxColumn: false,
            headingRowColor: const WidgetStatePropertyAll(Dash.paper),
            columns: [
              DataColumn(
                label: Checkbox(
                  value: allPicked,
                  onChanged: (v) => setState(() {
                    for (final m in page.rows) {
                      v == true ? _selected.add(m.id) : _selected.remove(m.id);
                    }
                  }),
                ),
              ),
              DataColumn(label: Text(context.tr('mdMember'))),
              DataColumn(label: Text(context.tr('mdMemberId'))),
              DataColumn(label: Text(context.tr('mdVoice'))),
              DataColumn(label: Text(context.tr('mdRoles'))),
              if (contact) DataColumn(label: Text(context.tr('phone'))),
              DataColumn(label: Text(context.tr('mdJoined'))),
              DataColumn(label: Text(context.tr('status'))),
              const DataColumn(label: SizedBox()),
            ],
            rows: [
              for (final m in page.rows)
                DataRow(
                  selected: _selected.contains(m.id),
                  onSelectChanged: (_) => _open(m),
                  cells: [
                    DataCell(
                      Checkbox(
                        value: _selected.contains(m.id),
                        onChanged: (v) => setState(
                          () => v == true
                              ? _selected.add(m.id)
                              : _selected.remove(m.id),
                        ),
                      ),
                    ),
                    DataCell(
                      Row(
                        children: [
                          _avatar(m),
                          const SizedBox(width: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 200),
                            child: Text(
                              m.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    DataCell(Text(m.memberId)),
                    DataCell(
                      Text(
                        m.voicePart == null
                            ? '—'
                            : context.tr('mdVoice_${m.voicePart}'),
                      ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Text(_roles(m), overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    if (contact) DataCell(Text(m.phone ?? '—')),
                    DataCell(
                      Text(m.joined == null ? '—' : date.format(m.joined!)),
                    ),
                    DataCell(_statusChip(m.status)),
                    DataCell(_menu(m)),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cards(MemberPage page) {
    final date = DateFormat('d MMM y');
    return Column(
      children: [
        for (final m in page.rows)
          Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _open(m),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                child: Row(
                  children: [
                    Checkbox(
                      value: _selected.contains(m.id),
                      onChanged: (v) => setState(
                        () => v == true
                            ? _selected.add(m.id)
                            : _selected.remove(m.id),
                      ),
                    ),
                    _avatar(m),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            [
                              m.memberId,
                              if (m.voicePart != null)
                                context.tr('mdVoice_${m.voicePart}'),
                              if (m.joined != null) date.format(m.joined!),
                            ].where((x) => x.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Dash.mute,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _statusChip(m.status),
                              Text(
                                _roles(m),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Dash.mute,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    _menu(m),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _pager() {
    final page = _page;
    if (page == null || page.total == 0) return const SizedBox.shrink();
    final size = _query.pageSize;
    final pages = page.pages(size);
    final from = _query.page * size + 1;
    final to = (_query.page * size + page.rows.length).clamp(from, page.total);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Text(
            context
                .tr('mdShowing')
                .replaceAll('{a}', '$from')
                .replaceAll('{b}', '$to')
                .replaceAll('{n}', '${page.total}'),
            style: const TextStyle(color: Dash.mute),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(context.tr('mdPerPage')),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: size,
                items: [
                  for (final s in _sizes)
                    DropdownMenuItem(value: s, child: Text('$s')),
                ],
                onChanged: (v) =>
                    v == null ? null : _ask(_query.copyWith(pageSize: v)),
              ),
              IconButton(
                tooltip: context.tr('mdPrev'),
                onPressed: _query.page > 0
                    ? () => _goToPage(_query.page - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${_query.page + 1} / $pages'),
              IconButton(
                tooltip: context.tr('mdNext'),
                onPressed: _query.page + 1 < pages
                    ? () => _goToPage(_query.page + 1)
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

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      children: [
        Icon(icon, size: 56, color: Dash.mute),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: Dash.navy,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Dash.mute),
        ),
        if (action != null) action!,
      ],
    ),
  );
}

/// Shown when no choir is chosen yet: the person's choirs to pick from.
class _NoChoir extends StatelessWidget {
  const _NoChoir({required this.onPicked});

  final ValueChanged<ChoirModel> onPicked;

  @override
  Widget build(BuildContext context) {
    final choirs = context.watch<ChoirController>().choirs;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Message(
          icon: Icons.people_outline,
          title: context.tr('memberSelectChoirPrompt'),
          body: context.tr('memberChooseChoirHint'),
        ),
        for (final c in choirs)
          ListTile(
            leading: const Icon(Icons.music_note, color: Dash.navy),
            title: Text(c.name),
            onTap: () => onPicked(c),
          ),
      ],
    );
  }
}
