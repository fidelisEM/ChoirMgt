import '../../theme/app_colors.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/attendance_summary_service.dart';
import '../../services/sheet_export.dart';
import '../../utils/app_translations.dart';
import '../../utils/attendance_figures.dart';
import '../../utils/choir_permissions.dart';
import '../../widgets/dashboard/dash_basics.dart';
import '../../widgets/dashboard/dash_palette.dart';
import '../../widgets/page_column.dart';
import 'session_detail_screen.dart';
import 'take_attendance_screen.dart';

/// Attendance for the chosen choir: totals for a period, the history of
/// sessions, and trends. The database counts and pages; saving and correcting
/// marks stays in the existing Take Attendance and Session screens.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, this.service, this.testChoirId});

  final AttendanceSummaryService? service;

  /// Used by tests to skip the choir controller.
  final String? testChoirId;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  late final AttendanceSummaryService _svc =
      widget.service ?? AttendanceSummaryService();
  final _search = TextEditingController();
  Timer? _debounce;
  int _seq = 0;

  String? _choirId;
  AttendancePeriod _period = AttendancePeriod.month;
  DateTime? _from, _to;
  String? _type;
  int _page = 0;
  int _size = 20;

  AttendanceSummary? _summary;
  bool _summaryLoading = true;
  SessionPage? _sessions;
  bool _loading = true;
  String? _error;
  bool _denied = false;
  AttendanceAnalytics? _analytics;
  bool _analyticsLoading = true;

  static const _types = ['rehearsal', 'service', 'meeting', 'other'];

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
    if (!mounted) return;
    final choirs = context.read<ChoirController>();
    final user = context.read<AuthController>().currentUser;
    await choirs.initialize();
    if (!mounted) return;
    if (choirs.choirs.isEmpty && user != null) {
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

  /// Picks one of the person's choirs when none is chosen yet.
  Future<void> _pickChoir(ChoirModel choir) async {
    context.read<ChoirController>().selectChoir(choir);
    setState(() {
      _choirId = choir.id;
      _loading = true;
    });
    await _reload();
    if (mounted) setState(() => _loading = false);
  }

  String get _choirName => widget.testChoirId != null
      ? 'Choir'
      : context.read<ChoirController>().selectedChoir?.name ?? '';

  bool get _canTake =>
      widget.testChoirId != null || context.can(ChoirPermission.takeAttendance);

  DateSpan get _span =>
      periodSpan(_period, DateTime.now(), customFrom: _from, customTo: _to);

  Future<void> _reload() =>
      Future.wait([_loadSummary(), _loadSessions(), _loadAnalytics()]);

  Future<void> _loadSummary() async {
    final id = _choirId;
    if (id == null) return;
    setState(() => _summaryLoading = true);
    final s = await _svc.summary(id, _span);
    if (!mounted || id != _choirId) return;
    setState(() {
      _summary = s;
      _summaryLoading = false;
    });
  }

  Future<void> _loadAnalytics() async {
    final id = _choirId;
    if (id == null) return;
    setState(() => _analyticsLoading = true);
    final a = await _svc.analytics(id, _span);
    if (!mounted || id != _choirId) return;
    setState(() {
      _analytics = a;
      _analyticsLoading = false;
    });
  }

  Future<void> _loadSessions() async {
    final id = _choirId;
    if (id == null) return;
    final mine = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
      _denied = false;
    });
    try {
      final page = await _svc.sessions(
        id,
        span: _span,
        query: _search.text,
        type: _type,
        page: _page,
        size: _size,
      );
      if (!mounted || mine != _seq) return;
      setState(() {
        _sessions = page;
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

  void _setPeriod(AttendancePeriod p) {
    _period = p;
    _page = 0;
    _reload();
  }

  Future<void> _pickCustom() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
      initialDateRange: DateTimeRange(start: _span.from, end: _span.to),
    );
    if (range == null) return;
    _from = range.start;
    _to = range.end;
    _setPeriod(AttendancePeriod.custom);
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _page = 0;
      _loadSessions();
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

  AttendanceSessionModel _model(SessionRow s) => AttendanceSessionModel(
    id: s.id,
    choirId: _choirId ?? '',
    leaderId: '',
    date: s.date,
    startTime: s.date,
    eventType: EventType.values.firstWhere(
      (t) => t.name == s.type,
      orElse: () => EventType.other,
    ),
    title: s.title,
    createdAt: s.date,
  );

  Future<void> _take() async {
    await Get.to(() => const TakeAttendanceScreen());
    if (mounted) _reload();
  }

  Future<void> _open(SessionRow s) async {
    await Get.to(() => SessionDetailScreen(session: _model(s)));
    if (mounted) _reload();
  }

  Future<void> _edit(SessionRow s) async {
    await Get.to(() => TakeAttendanceScreen(existingSession: _model(s)));
    if (mounted) _reload();
  }

  String get _periodLabel {
    final f = DateFormat('d MMM y');
    final s = _span;
    return s.from == s.to
        ? f.format(s.from)
        : '${f.format(s.from)} – ${f.format(s.to)}';
  }

  Future<void> _export(String kind) async {
    final id = _choirId;
    final summary = _summary;
    if (id == null || summary == null) {
      _toast(context.tr('atNothingToExport'), error: true);
      return;
    }
    try {
      final all = <SessionRow>[];
      for (var p = 0; ; p++) {
        final page = await _svc.sessions(
          id,
          span: _span,
          query: _search.text,
          type: _type,
          page: p,
          size: 100,
        );
        all.addAll(page.rows);
        if (all.length >= page.total || page.rows.isEmpty) break;
      }
      final members = _analytics?.members ?? const <MemberPerformance>[];
      if (!mounted) return;
      final date = DateFormat('d MMM y');
      final user = context.read<AuthController>().currentUser;
      final saved = await saveSections(
        kind: kind,
        fileName: 'attendance_${DateFormat('yyyyMMdd').format(DateTime.now())}',
        title: '${context.tr('attendance')}: $_choirName',
        subtitle: '$_choirName · $_periodLabel',
        period: _periodLabel,
        currency: '',
        sections: attendanceExportSections(
          choirName: _choirName,
          periodLabel: _periodLabel,
          summary: summary,
          sessions: all,
          members: members,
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
        title: Text(context.tr('attendance')),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
        actions: [
          if (hasChoir)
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
      floatingActionButton: hasChoir && _canTake
          ? FloatingActionButton.extended(
              onPressed: _take,
              backgroundColor: Dash.gold,
              foregroundColor: Dash.navy,
              icon: const Icon(Icons.how_to_reg),
              label: Text(context.tr('atTake')),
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
                          context.tr('atSubtitle'),
                          style: TextStyle(color: Dash.mute),
                        ),
                        const SizedBox(height: 12),
                        _periodBar(),
                        const SizedBox(height: 12),
                        _tiles(wide),
                        const SizedBox(height: 20),
                        _historyHeader(),
                        const SizedBox(height: 10),
                        _history(wide),
                        _pager(),
                        const SizedBox(height: 24),
                        _analyticsSection(wide),
                      ],
                    );
                  },
                ),
              ),
      ),
    );
  }

  Widget _periodBar() {
    const order = [
      AttendancePeriod.today,
      AttendancePeriod.week,
      AttendancePeriod.month,
      AttendancePeriod.lastMonth,
      AttendancePeriod.year,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final p in order)
              ChoiceChip(
                label: Text(context.tr('atPeriod_${p.name}')),
                selected: _period == p,
                onSelected: (_) => _setPeriod(p),
              ),
            ChoiceChip(
              avatar: const Icon(Icons.date_range, size: 16),
              label: Text(context.tr('atPeriod_custom')),
              selected: _period == AttendancePeriod.custom,
              onSelected: (_) => _pickCustom(),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${context.tr('atPeriod')}: $_periodLabel',
          style: TextStyle(fontSize: 12, color: Dash.mute),
        ),
      ],
    );
  }

  Widget _tiles(bool wide) {
    final s = _summary;
    final c = s?.counts;
    Widget tile(String key, IconData icon, String? value, {String? sub}) =>
        DashStatTile(
          label: context.tr(key),
          icon: icon,
          value: value,
          subtitle: sub,
          unavailable: !_summaryLoading && value == null,
          loading: _summaryLoading,
        );
    String? n(int? v) => v?.toString();
    final tiles = [
      tile(
        'atMembers',
        Icons.groups,
        n(s?.members),
        sub: context.tr('atMembersNote'),
      ),
      tile('atPresent', Icons.check_circle_outline, n(c?.present)),
      tile('atLate', Icons.schedule, n(c?.late)),
      tile('atAbsent', Icons.cancel_outlined, n(c?.absent)),
      tile('atExcused', Icons.event_available, n(c?.excused)),
      tile(
        'atRate',
        Icons.percent,
        c == null || c.rate == null ? null : '${c.rate!.toStringAsFixed(1)}%',
        sub: c == null
            ? null
            : context.tr('atRateNote').replaceAll('{n}', '${s?.sessions ?? 0}'),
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

  Widget _historyHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('atHistory'),
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: Dash.navy,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                decoration: InputDecoration(
                  hintText: context.tr('atSearchHint'),
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: AppColors.surface,
                ),
              ),
            ),
            SizedBox(
              width: 180,
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _type,
                decoration: InputDecoration(
                  labelText: context.tr('atType'),
                  isDense: true,
                  border: const OutlineInputBorder(),
                  filled: true,
                  fillColor: AppColors.surface,
                ),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(context.tr('mdAll')),
                  ),
                  for (final t in _types)
                    DropdownMenuItem(
                      value: t,
                      child: Text(context.tr('atType_$t')),
                    ),
                ],
                onChanged: (v) {
                  _type = v;
                  _page = 0;
                  _loadSessions();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _history(bool wide) {
    if (_loading && _sessions == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return _Message(
        icon: _denied ? Icons.lock_outline : Icons.error_outline,
        title: context.tr(_denied ? 'atDenied' : 'atLoadFailed'),
        body: _denied ? context.tr('atDeniedBody') : _error!,
        action: _denied
            ? null
            : TextButton(
                onPressed: _loadSessions,
                child: Text(context.tr('retry')),
              ),
      );
    }
    final page = _sessions;
    if (page == null || page.rows.isEmpty) {
      final filtered = _search.text.trim().isNotEmpty || _type != null;
      return _Message(
        icon: Icons.event_busy,
        title: context.tr(filtered ? 'atNoMatch' : 'atNone'),
        body: context.tr(filtered ? 'atNoMatchBody' : 'atNoneBody'),
      );
    }
    final date = DateFormat('d MMM y');
    return Opacity(
      opacity: _loading ? 0.5 : 1,
      child: Column(
        children: [
          for (final s in page.rows)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _open(s),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              [
                                context.tr('atType_${s.type}'),
                                date.format(s.date),
                                if (s.recordedBy != null &&
                                    s.recordedBy!.isNotEmpty)
                                  '${context.tr('atRecordedBy')}: ${s.recordedBy}',
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: Dash.mute),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 10,
                              runSpacing: 2,
                              children: [
                                _count(
                                  Dash.present,
                                  'atPresent',
                                  s.counts.present,
                                ),
                                _count(Dash.late, 'atLate', s.counts.late),
                                _count(
                                  Dash.absent,
                                  'atAbsent',
                                  s.counts.absent,
                                ),
                                _count(
                                  Dash.excused,
                                  'atExcused',
                                  s.counts.excused,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          s.counts.rate == null
                              ? '—'
                              : '${s.counts.rate!.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Dash.navy,
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (a) => a == 'edit' ? _edit(s) : _open(s),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'view',
                            child: Text(context.tr('atOpen')),
                          ),
                          if (_canTake)
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(context.tr('atCorrect')),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _count(Color color, String key, int n) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text('${context.tr(key)} $n', style: const TextStyle(fontSize: 12)),
    ],
  );

  Widget _pager() {
    final page = _sessions;
    if (page == null || page.total == 0) return const SizedBox.shrink();
    final pages = page.pages(_size);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          context.tr('atTotalSessions').replaceAll('{n}', '${page.total}'),
          style: TextStyle(color: Dash.mute),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<int>(
              value: _size,
              items: [
                for (final s in [10, 20, 50])
                  DropdownMenuItem(value: s, child: Text('$s')),
              ],
              onChanged: (v) {
                if (v == null) return;
                _size = v;
                _page = 0;
                _loadSessions();
              },
            ),
            IconButton(
              tooltip: context.tr('mdPrev'),
              onPressed: _page > 0
                  ? () {
                      _page--;
                      _loadSessions();
                    }
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Text('${_page + 1} / $pages'),
            IconButton(
              tooltip: context.tr('mdNext'),
              onPressed: _page + 1 < pages
                  ? () {
                      _page++;
                      _loadSessions();
                    }
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    );
  }

  // ----------------------------------------------------------- analytics

  Widget _analyticsSection(bool wide) {
    final a = _analytics;
    final head = Text(
      context.tr('atAnalytics'),
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: Dash.navy,
      ),
    );
    if (_analyticsLoading && a == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          head,
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }
    if (a == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          head,
          _Message(
            icon: Icons.error_outline,
            title: context.tr('atLoadFailed'),
            body: '',
            action: TextButton(
              onPressed: _loadAnalytics,
              child: Text(context.tr('retry')),
            ),
          ),
        ],
      );
    }
    if (a.weeks.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          head,
          _Message(
            icon: Icons.insights,
            title: context.tr('atNoData'),
            body: context.tr('atNoDataBody'),
          ),
        ],
      );
    }
    final lists = memberLists(a.members);
    final cards = <Widget>[
      _panel(context.tr('atTrend'), _weekBars(a.weeks)),
      _panel(context.tr('atByType'), _typeTable(a.types)),
      _panel(
        context.tr('atHighest'),
        _memberList(lists.highest, rate: true, note: lists.tooFewMarks),
      ),
      _panel(
        context.tr('atLowest'),
        _memberList(lists.lowest, rate: true, note: lists.tooFewMarks),
      ),
      _panel(
        context.tr('atRepeatAbsent'),
        _memberList(lists.repeatedAbsences, count: (m) => m.counts.absent),
      ),
      _panel(
        context.tr('atFrequentLate'),
        _memberList(lists.frequentLate, count: (m) => m.counts.late),
      ),
      _panel(
        context.tr('atExcusedList'),
        _memberList(lists.excused, count: (m) => m.counts.excused),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        head,
        const SizedBox(height: 4),
        Text(
          context
              .tr('atRankNote')
              .replaceAll('{n}', '$minMarksToRank')
              .replaceAll('{k}', '$repeatThreshold'),
          style: TextStyle(fontSize: 12, color: Dash.mute),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            final cols = wide ? 2 : 1;
            final w = (box.maxWidth - (cols - 1) * 12) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [for (final c in cards) SizedBox(width: w, child: c)],
            );
          },
        ),
      ],
    );
  }

  Widget _panel(String title, Widget child) => Container(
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
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, color: Dash.navy),
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );

  Widget _weekBars(List<WeekPoint> weeks) {
    final most = weeks
        .map((w) => w.counts.total)
        .fold<int>(1, (a, b) => a > b ? a : b);
    final f = DateFormat('d MMM');
    return Column(
      children: [
        for (final w in weeks)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Text(
                    f.format(w.week),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      double part(int n) => box.maxWidth * n / most;
                      return Row(
                        children: [
                          _seg(Dash.present, part(w.counts.present)),
                          _seg(Dash.late, part(w.counts.late)),
                          _seg(Dash.excused, part(w.counts.excused)),
                          _seg(Dash.absent, part(w.counts.absent)),
                        ],
                      );
                    },
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    w.counts.rate == null
                        ? '—'
                        : '${w.counts.rate!.toStringAsFixed(0)}%',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          children: [
            _count(
              Dash.present,
              'atPresent',
              weeks.fold(0, (a, w) => a + w.counts.present),
            ),
            _count(
              Dash.late,
              'atLate',
              weeks.fold(0, (a, w) => a + w.counts.late),
            ),
            _count(
              Dash.excused,
              'atExcused',
              weeks.fold(0, (a, w) => a + w.counts.excused),
            ),
            _count(
              Dash.absent,
              'atAbsent',
              weeks.fold(0, (a, w) => a + w.counts.absent),
            ),
          ],
        ),
      ],
    );
  }

  Widget _seg(Color c, double w) => Container(height: 14, width: w, color: c);

  Widget _typeTable(List<TypePoint> types) => Column(
    children: [
      for (final t in types)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('atType_${t.type}')),
          subtitle: Text(
            '${context.tr('atSessions')} ${t.sessions} · '
            '${context.tr('atPresent')} ${t.counts.present} · '
            '${context.tr('atLate')} ${t.counts.late} · '
            '${context.tr('atAbsent')} ${t.counts.absent} · '
            '${context.tr('atExcused')} ${t.counts.excused}',
          ),
          trailing: Text(
            t.counts.rate == null
                ? '—'
                : '${t.counts.rate!.toStringAsFixed(1)}%',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: Dash.navy,
            ),
          ),
        ),
    ],
  );

  Widget _memberList(
    List<MemberPerformance> list, {
    bool rate = false,
    int Function(MemberPerformance)? count,
    int note = 0,
  }) {
    if (list.isEmpty) {
      return Text(context.tr('atNobody'), style: TextStyle(color: Dash.mute));
    }
    return Column(
      children: [
        for (final m in list)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '${m.memberId} · ${context.tr('atMarks').replaceAll('{n}', '${m.counts.total}')}',
            ),
            trailing: Text(
              rate
                  ? (m.counts.rate == null
                        ? '—'
                        : '${m.counts.rate!.toStringAsFixed(0)}%')
                  : '${count!(m)}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Dash.navy,
              ),
            ),
          ),
        if (note > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              context.tr('atTooFew').replaceAll('{n}', '$note'),
              style: TextStyle(fontSize: 11, color: Dash.mute),
            ),
          ),
      ],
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
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Dash.navy,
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
          icon: Icons.groups_outlined,
          title: context.tr('memberSelectChoirPrompt'),
          body: context.tr('memberChooseChoirHint'),
        ),
        for (final c in choirs)
          ListTile(
            leading: Icon(Icons.music_note, color: Dash.navy),
            title: Text(c.name),
            onTap: () => onPicked(c),
          ),
      ],
    );
  }
}
