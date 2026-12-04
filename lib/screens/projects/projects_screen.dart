import '../../theme/app_colors.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/project_service.dart';
import '../../services/sheet_export.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/project_directory.dart';
import '../../widgets/dashboard/dash_basics.dart';
import '../../widgets/dashboard/dash_palette.dart';
import '../../widgets/page_column.dart';
import 'project_detail_screen.dart';
import 'project_form_screen.dart';

/// The status colour for text and small pills: the same hues, but the navy
/// ones turn light on dark so they stay readable. [projectStatusColor] is for
/// fills with white text on top.
Color projectStatusInk(ProjectStatus status) => switch (status) {
  ProjectStatus.approved || ProjectStatus.planned => Dash.accent,
  ProjectStatus.active => Dash.heading,
  _ => projectStatusColor(status),
};

Color projectStatusColor(ProjectStatus status) {
  switch (status) {
    case ProjectStatus.draft:
      return Dash.mute;
    case ProjectStatus.submitted:
    case ProjectStatus.underReview:
      return Dash.gold;
    case ProjectStatus.approved:
    case ProjectStatus.planned:
      return Dash.navyLight;
    case ProjectStatus.rejected:
    case ProjectStatus.cancelled:
      return Dash.absent;
    case ProjectStatus.active:
      return Dash.navy;
    case ProjectStatus.onHold:
      return Dash.late;
    case ProjectStatus.completed:
      return Dash.present;
  }
}

/// The choir's projects: counts, money by currency for people who may see it,
/// and a searchable, paged list. The database counts, filters, sorts and pages.
class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({
    super.key,
    this.service,
    this.testChoirId,
    this.testLeader,
    this.testCanManage,
  });

  final ProjectService? service;

  /// Used by tests to skip the controllers.
  final String? testChoirId;
  final bool? testLeader;
  final bool? testCanManage;

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  late final ProjectService _service = widget.service ?? ProjectService();
  final _search = TextEditingController();
  Timer? _debounce;
  int _seq = 0;

  String? _choirId;
  ProjectQuery _query = const ProjectQuery();
  ProjectSummary? _summary;
  bool _summaryLoading = true;
  ProjectPage? _page;
  bool _loading = true;
  String? _error;
  bool _denied = false;

  static const _statuses = [
    'proposed',
    'draft',
    'submitted',
    'under_review',
    'approved',
    'rejected',
    'active',
    'on_hold',
    'completed',
    'cancelled',
  ];
  static const _sizes = [10, 20, 50];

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
    } else {
      final choirs = context.read<ChoirController>();
      _choirId =
          choirs.selectedChoir?.id ??
          (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
    }
    if (_choirId == null) {
      setState(() => _loading = false);
      return;
    }
    await _reload();
  }

  bool get _canManage =>
      widget.testCanManage ??
      context.read<MyChoirPermissions>().can(
        ChoirPermission.manageProjects,
        _choirId,
      );

  bool get _leader =>
      widget.testLeader ??
      (_canManage ||
          context.read<MyChoirPermissions>().can(
            ChoirPermission.overseeProjects,
            _choirId,
          ));

  String get _choirName => widget.testChoirId != null
      ? 'Choir'
      : context.read<ChoirController>().selectedChoir?.name ?? '';

  Future<void> _reload() => Future.wait([_loadSummary(), _loadPage()]);

  Future<void> _loadSummary() async {
    final id = _choirId;
    if (id == null) return;
    setState(() => _summaryLoading = true);
    final s = await _service.summary(id);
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
      final page = await _service.page(id, _query);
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

  void _ask(ProjectQuery q) {
    _query = q.copyWith(page: 0);
    _loadPage();
  }

  void _typed(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _ask(_query.copyWith(text: text));
    });
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(m),
        backgroundColor: error ? Dash.absent : Dash.navy,
      ),
    );
  }

  Future<void> _create() async {
    final id = _choirId;
    if (id == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProjectFormScreen(choirId: id)),
    );
    if (saved == true && mounted) await _reload();
  }

  Future<void> _open(ProjectModel p) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ProjectDetailScreen(project: p)),
    );
    if (mounted) await _reload();
  }

  Future<void> _pickDate(bool from) async {
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? _query.from : _query.to) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    _ask(from ? _query.copyWith(from: d) : _query.copyWith(to: d));
  }

  Future<void> _export(String kind) async {
    final id = _choirId;
    if (id == null) return;
    try {
      final all = await _service.all(id, _query);
      if (all.isEmpty) {
        _toast(context.tr('pjNothingToExport'), error: true);
        return;
      }
      if (!mounted) return;
      final user = context.read<AuthController>().currentUser;
      final date = DateFormat('d MMM y');
      final saved = await saveSections(
        kind: kind,
        fileName: 'projects_${DateFormat('yyyyMMdd').format(DateTime.now())}',
        title: '${context.tr('pjProjects')}: $_choirName',
        subtitle: _choirName,
        period: date.format(DateTime.now()),
        currency: '',
        sections: projectExportSections(
          projects: all,
          choirName: _choirName,
          query: _query,
          totals: _summary?.money,
          withMoney: _leader,
          t: context.tr,
          date: date.format,
          exportedBy: user?.fullName ?? '',
          exportedAt: DateTime.now(),
        ),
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

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final hasChoir = _choirId != null;
    return Scaffold(
      backgroundColor: Dash.paper,
      appBar: AppBar(
        title: Text(context.tr('pjProjects')),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
        actions: [
          if (hasChoir && _leader)
            PopupMenuButton<String>(
              tooltip: context.tr('memberExportMembers'),
              icon: const Icon(Icons.download),
              onSelected: _export,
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
      ),
      floatingActionButton: hasChoir && _canManage
          ? FloatingActionButton.extended(
              onPressed: _create,
              backgroundColor: Dash.gold,
              foregroundColor: Dash.navy,
              icon: const Icon(Icons.add),
              label: Text(context.tr('pjNew')),
            )
          : null,
      body: PageColumn(
        maxWidth: 1100,
        child: !hasChoir && !_loading
            ? Center(child: Text(context.tr('pjNone')))
            : RefreshIndicator(
                onRefresh: _reload,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = box.maxWidth >= 860;
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                      children: [
                        Text(
                          context.tr('pjSubtitle'),
                          style: TextStyle(color: Dash.mute),
                        ),
                        const SizedBox(height: 12),
                        _tiles(wide),
                        if (_leader) ..._moneyPanel(),
                        const SizedBox(height: 14),
                        _filters(),
                        const SizedBox(height: 12),
                        _body(wide),
                        _pager(),
                      ],
                    );
                  },
                ),
              ),
      ),
    );
  }

  Widget _tiles(bool wide) {
    final s = _summary;
    Widget tile(
      String key,
      IconData icon,
      int? v,
      ProjectQuery Function() next,
    ) => DashStatTile(
      label: context.tr(key),
      icon: icon,
      value: v?.toString(),
      unavailable: !_summaryLoading && v == null,
      loading: _summaryLoading,
      onTap: () => _ask(next()),
    );
    final tiles = [
      tile(
        'pjTotal',
        Icons.assignment_outlined,
        s?.total,
        () => const ProjectQuery(),
      ),
      if (_leader)
        tile(
          'pjProposed',
          Icons.lightbulb_outline,
          s?.proposed,
          () => _query.copyWith(status: 'proposed', attention: false),
        ),
      tile(
        'pjActive',
        Icons.play_circle_outline,
        s?.active,
        () => _query.copyWith(status: 'active', attention: false),
      ),
      tile(
        'pjCompleted',
        Icons.check_circle_outline,
        s?.completed,
        () => _query.copyWith(status: 'completed', attention: false),
      ),
      if (_leader)
        tile(
          'pjAttention',
          Icons.priority_high,
          s?.attention,
          () => _query.copyWith(status: null, attention: true),
        ),
    ];
    final cols = wide ? tiles.length : 2;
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

  /// Money, one block per currency. Currencies are never added together.
  List<Widget> _moneyPanel() {
    final money = _summary?.money;
    if (money == null || money.isEmpty) return const [];
    return [
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Dash.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('pjMoneyByCurrency'),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: Dash.heading,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('pjMoneyNote'),
              style: TextStyle(fontSize: 12, color: Dash.mute),
            ),
            const SizedBox(height: 8),
            for (final m in money)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Wrap(
                  spacing: 18,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Chip(
                      label: Text(
                        m.currency,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      backgroundColor: Dash.goldSoft,
                    ),
                    _fig('pjApprovedBudget', formatMoney(m.budget, m.currency)),
                    _fig('pjReceived', formatMoney(m.received, m.currency)),
                    _fig('pjSpentLabel', formatMoney(m.spent, m.currency)),
                    _fig(
                      'pjRemainingFunds',
                      formatMoney(m.remaining, m.currency),
                      warn: m.remaining < 0,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _fig(String key, String value, {bool warn = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(context.tr(key), style: TextStyle(fontSize: 11, color: Dash.mute)),
      Text(
        value,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: warn ? Dash.absent : Dash.heading,
        ),
      ),
    ],
  );

  Widget _filters() {
    final q = _query;
    final fmt = DateFormat('d MMM y');
    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      isDense: true,
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: AppColors.surface,
    );
    final currencies = [
      for (final m in _summary?.money ?? const <CurrencyMoney>[]) m.currency,
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 280,
          child: TextField(
            controller: _search,
            onChanged: _typed,
            decoration: deco(
              context.tr('pjSearch'),
            ).copyWith(prefixIcon: const Icon(Icons.search, size: 18)),
          ),
        ),
        SizedBox(
          width: 190,
          child: DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: q.status,
            decoration: deco(context.tr('evStatus')),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(context.tr('mdAll')),
              ),
              for (final s in _statuses)
                if (_leader ||
                    !{
                      'proposed',
                      'draft',
                      'submitted',
                      'under_review',
                      'rejected',
                      'cancelled',
                    }.contains(s))
                  DropdownMenuItem<String?>(
                    value: s,
                    child: Text(context.tr('pjStatus_$s')),
                  ),
            ],
            onChanged: (v) =>
                _ask(_query.copyWith(status: v, attention: false)),
          ),
        ),
        SizedBox(
          width: 170,
          child: DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: q.area,
            decoration: deco(context.tr('pjArea')),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(context.tr('mdAll')),
              ),
              for (final a in projectAreas)
                DropdownMenuItem<String?>(
                  value: a,
                  child: Text(context.tr('pjArea_$a')),
                ),
            ],
            onChanged: (v) => _ask(_query.copyWith(area: v)),
          ),
        ),
        if (_leader && currencies.length > 1)
          SizedBox(
            width: 130,
            child: DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: q.currency,
              decoration: deco(context.tr('pjCurrency')),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(context.tr('mdAll')),
                ),
                for (final c in currencies)
                  DropdownMenuItem<String?>(value: c, child: Text(c)),
              ],
              onChanged: (v) => _ask(_query.copyWith(currency: v)),
            ),
          ),
        OutlinedButton.icon(
          onPressed: () => _pickDate(true),
          icon: const Icon(Icons.event, size: 18),
          label: Text(
            q.from == null
                ? context.tr('pjStartsFrom')
                : '${context.tr('pjStartsFrom')}: ${fmt.format(q.from!)}',
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => _pickDate(false),
          icon: const Icon(Icons.event, size: 18),
          label: Text(
            q.to == null
                ? context.tr('pjStartsTo')
                : '${context.tr('pjStartsTo')}: ${fmt.format(q.to!)}',
          ),
        ),
        PopupMenuButton<ProjectSort>(
          tooltip: context.tr('sort'),
          onSelected: (s) => _ask(
            _query.copyWith(
              sort: s,
              descending: s == _query.sort ? !_query.descending : false,
            ),
          ),
          itemBuilder: (_) => [
            for (final s in ProjectSort.values)
              CheckedPopupMenuItem(
                value: s,
                checked: q.sort == s,
                child: Text(context.tr('pjSort_${s.name}')),
              ),
          ],
          child: Chip(
            avatar: Icon(
              q.descending ? Icons.arrow_downward : Icons.arrow_upward,
              size: 16,
            ),
            label: Text(context.tr('pjSort_${q.sort.name}')),
          ),
        ),
        if (q.attention)
          InputChip(
            label: Text(context.tr('pjAttention')),
            onDeleted: () => _ask(_query.copyWith(attention: false)),
          ),
        if (q.filtered)
          TextButton.icon(
            onPressed: () {
              _search.clear();
              _ask(ProjectQuery(sort: q.sort, descending: q.descending));
            },
            icon: const Icon(Icons.clear),
            label: Text(context.tr('mdClear')),
          ),
      ],
    );
  }

  Widget _body(bool wide) {
    if (_loading && _page == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return _Message(
        icon: _denied ? Icons.lock_outline : Icons.error_outline,
        title: context.tr(_denied ? 'pjDenied' : 'pjLoadFailed'),
        body: _denied ? context.tr('pjDeniedBody') : _error!,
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
        icon: Icons.assignment_outlined,
        title: context.tr(_query.filtered ? 'pjNoMatch' : 'pjNone'),
        body: context.tr(_query.filtered ? 'pjNoMatchBody' : 'pjNoneBody'),
      );
    }
    return Opacity(
      opacity: _loading ? 0.5 : 1,
      child: LayoutBuilder(
        builder: (context, box) {
          final cols = wide ? 2 : 1;
          final w = (box.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final p in page.rows) SizedBox(width: w, child: _card(p)),
            ],
          );
        },
      ),
    );
  }

  Widget _card(ProjectModel p) {
    final color = projectStatusInk(p.status);
    final progress = (p.progress ?? p.manualProgress).clamp(0, 100);
    final fmt = DateFormat('d MMM y');
    final raised = fundraisingPercent(p.fundraisingTarget, p.received ?? 0);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(p),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: Dash.heading,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      context.tr('pjStatus_${p.status.value}'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                [
                  if (p.code != null) p.code!,
                  context.tr('pjArea_${p.area}'),
                  if (p.priority == 'high' || p.priority == 'urgent')
                    context.tr('pjPriority_${p.priority}'),
                ].join(' · '),
                style: TextStyle(fontSize: 12, color: Dash.mute),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress / 100,
                        minHeight: 8,
                        color: color,
                        backgroundColor: Dash.line,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$progress%',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                [
                  if ((p.coordinator ?? '').isNotEmpty) p.coordinator!,
                  if (p.startsOn != null) fmt.format(p.startsOn!),
                  if (p.endsOn != null) '→ ${fmt.format(p.endsOn!)}',
                ].join('  '),
                style: TextStyle(fontSize: 12, color: Dash.mute),
              ),
              if (p.tasksTotal != null && (p.tasksTotal ?? 0) > 0)
                Text(
                  '${context.tr('pjTasks')} ${p.tasksDone}/${p.tasksTotal}'
                  '${(p.overdueTasks ?? 0) > 0 ? ' · ${context.tr('pjOverdue')} ${p.overdueTasks}' : ''}',
                  style: TextStyle(fontSize: 12, color: Dash.mute),
                ),
              if (p.budget != null && p.budget! > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${context.tr('pjApprovedBudget')}: ${formatMoney(p.budget!, p.currency)}'
                    '${p.spent != null ? ' · ${context.tr('pjSpentLabel')}: ${formatMoney(p.spent!, p.currency)}' : ''}',
                    style: TextStyle(fontSize: 12, color: Dash.heading),
                  ),
                ),
              if (raised != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '${context.tr('pjFundraising')}: ${raised.toStringAsFixed(0)}%',
                    style: TextStyle(fontSize: 12, color: Dash.heading),
                  ),
                ),
              if (p.attention)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.priority_high,
                        size: 14,
                        color: Dash.absent,
                      ),
                      Text(
                        context.tr('pjAttention'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Dash.absent,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pager() {
    final page = _page;
    if (page == null || page.total == 0) return const SizedBox.shrink();
    final size = _query.pageSize;
    final pages = page.pages(size);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            context.tr('pjTotalShown').replaceAll('{n}', '${page.total}'),
            style: TextStyle(color: Dash.mute),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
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
                    ? () {
                        _query = _query.copyWith(page: _query.page - 1);
                        _loadPage();
                      }
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${_query.page + 1} / $pages'),
              IconButton(
                tooltip: context.tr('mdNext'),
                onPressed: _query.page + 1 < pages
                    ? () {
                        _query = _query.copyWith(page: _query.page + 1);
                        _loadPage();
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
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Icon(icon, size: 48, color: Dash.mute),
        const SizedBox(height: 10),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Dash.heading,
          ),
        ),
        if (body.isNotEmpty) ...[
          const SizedBox(height: 6),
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
