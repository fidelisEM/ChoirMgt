import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/event_service.dart';
import '../../services/sheet_export.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/event_directory.dart';
import '../../utils/event_helpers.dart';
import '../../utils/event_ui.dart';
import '../../widgets/dashboard/dash_basics.dart';
import '../../widgets/dashboard/dash_palette.dart';
import '../../widgets/page_column.dart';
import 'event_categories_screen.dart';
import 'event_detail_screen.dart';
import 'event_form_screen.dart';
import 'event_tile.dart';

enum _View { list, month, week, day }

/// The choir's events: counts, a searchable list, and a month, week and day
/// calendar. The database counts, filters, sorts and pages; the member's own
/// responses are added from their own registrations.
class EventsScreen extends StatefulWidget {
  const EventsScreen({
    super.key,
    this.service,
    this.testChoirId,
    this.testUserId,
    this.testCanManage,
  });

  final EventService? service;

  /// Used by tests to skip the controllers.
  final String? testChoirId;
  final String? testUserId;
  final bool? testCanManage;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  late final EventService _service = widget.service ?? EventService();
  final _search = TextEditingController();
  final _venue = TextEditingController();
  final _organizer = TextEditingController();
  Timer? _debounce;
  int _seq = 0;

  String? _choirId;
  List<EventCategory> _categories = [];
  Map<String, EventRsvp> _mine = {};
  EventSummary? _summary;
  bool _summaryLoading = true;

  EventQuery _query = const EventQuery();
  EventPage? _listed;
  List<EventModel> _calendar = [];
  bool _loading = true;
  String? _error;
  bool _denied = false;

  _View _view = _View.list;
  DateTime _focused = dateOnly(DateTime.now());
  DateTime _selectedDay = dateOnly(DateTime.now());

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
    _venue.dispose();
    _organizer.dispose();
    super.dispose();
  }

  String get _userId =>
      widget.testUserId ?? context.read<AuthController>().currentUser?.id ?? '';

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

  bool get _canCreate {
    if (widget.testCanManage != null) return widget.testCanManage!;
    final id = _choirId;
    final perms = context.read<MyChoirPermissions>();
    return perms.can(ChoirPermission.manageEvents, id) ||
        perms.can(ChoirPermission.manageRehearsals, id) ||
        perms.can(ChoirPermission.manageCommitteeEvents, id);
  }

  bool get _canSeeAttendance {
    if (widget.testCanManage != null) return widget.testCanManage!;
    final id = _choirId;
    final perms = context.read<MyChoirPermissions>();
    return perms.can(ChoirPermission.takeAttendance, id) ||
        perms.can(ChoirPermission.viewReports, id);
  }

  bool get _canManageCategories =>
      widget.testCanManage ??
      context.read<MyChoirPermissions>().can(
        ChoirPermission.assignRoles,
        _choirId,
      );

  String get _choirName => widget.testChoirId != null
      ? 'Choir'
      : context.read<ChoirController>().selectedChoir?.name ?? '';

  Future<void> _reload() =>
      Future.wait([_loadSummary(), _loadEvents(), _loadSide()]);

  Future<void> _loadSide() async {
    final id = _choirId;
    if (id == null) return;
    final results = await Future.wait([
      _service.categories(id),
      _service.myRsvps(_userId),
    ]);
    if (!mounted) return;
    setState(() {
      _categories = results[0] as List<EventCategory>;
      _mine = results[1] as Map<String, EventRsvp>;
    });
  }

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

  /// The days a calendar view shows, as [from, to).
  ({DateTime from, DateTime to}) get _calendarRange => switch (_view) {
    _View.month => () {
      final grid = monthGrid(_focused);
      return (from: grid.first, to: grid.last.add(const Duration(days: 1)));
    }(),
    _View.week => () {
      final s = startOfWeek(_focused);
      return (from: s, to: s.add(const Duration(days: 7)));
    }(),
    _ => (
      from: _selectedDay,
      to: DateTime(_selectedDay.year, _selectedDay.month, _selectedDay.day + 1),
    ),
  };

  Future<void> _loadEvents() async {
    final id = _choirId;
    if (id == null) return;
    final mine = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
      _denied = false;
    });
    try {
      if (_view == _View.list) {
        final page = await _service.page(id, _query);
        if (!mounted || mine != _seq) return;
        setState(() {
          _listed = page;
          _loading = false;
        });
      } else {
        final r = _calendarRange;
        final page = await _service.page(
          id,
          _query.copyWith(from: r.from, to: r.to, page: 0, pageSize: 200),
        );
        if (!mounted || mine != _seq) return;
        setState(() {
          _calendar = page.rows;
          _loading = false;
        });
      }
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

  void _ask(EventQuery q) {
    _query = q.copyWith(page: 0);
    _loadEvents();
  }

  void _typed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _ask(
        _query.copyWith(
          text: _search.text,
          venue: _venue.text,
          organizer: _organizer.text,
        ),
      );
    });
  }

  void _setView(_View v) {
    _view = v;
    _loadEvents();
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

  Future<void> _open(EventModel event) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EventDetailScreen(event: event)),
    );
    if (mounted) await _reload();
  }

  Future<void> _create() async {
    final choirId = _choirId;
    if (choirId == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EventFormScreen(
          choirId: choirId,
          categories: _categories,
          initialDay: _selectedDay,
        ),
      ),
    );
    if (saved == true && mounted) await _reload();
  }

  Future<void> _pickDate(bool from) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (from ? _query.from : _query.to) ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    _ask(
      from
          ? _query.copyWith(from: DateTime(d.year, d.month, d.day))
          : _query.copyWith(to: DateTime(d.year, d.month, d.day + 1)),
    );
  }

  Future<void> _export(String kind) async {
    final id = _choirId;
    if (id == null) return;
    try {
      final all = await _service.all(id, _query);
      if (all.isEmpty) {
        _toast(context.tr('evNothingToExport'), error: true);
        return;
      }
      if (!mounted) return;
      final user = context.read<AuthController>().currentUser;
      final date = DateFormat('d MMM y');
      final cat = _categories.where((c) => c.id == _query.categoryId);
      final saved = await saveSections(
        kind: kind,
        fileName: 'events_${DateFormat('yyyyMMdd').format(DateTime.now())}',
        title: '${context.tr('evEvents')}: $_choirName',
        subtitle: _choirName,
        period: date.format(DateTime.now()),
        currency: '',
        sections: eventExportSections(
          events: all,
          choirName: _choirName,
          query: _query,
          categoryName: cat.isEmpty ? null : cat.first.name,
          withAttendance: _canSeeAttendance,
          t: context.tr,
          date: date.format,
          time: DateFormat('HH:mm').format,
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
        title: Text(context.tr('evEvents')),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
        actions: [
          if (hasChoir && _canCreate)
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
          if (hasChoir && _canManageCategories)
            IconButton(
              tooltip: context.tr('evManageCategories'),
              icon: const Icon(Icons.category_outlined),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EventCategoriesScreen(choirId: _choirId!),
                  ),
                );
                if (mounted) await _reload();
              },
            ),
        ],
      ),
      floatingActionButton: hasChoir && _canCreate
          ? FloatingActionButton.extended(
              onPressed: _create,
              backgroundColor: Dash.gold,
              foregroundColor: Dash.navy,
              icon: const Icon(Icons.add),
              label: Text(context.tr('evNewEvent')),
            )
          : null,
      body: PageColumn(
        maxWidth: 1100,
        child: !hasChoir && !_loading
            ? Center(child: Text(context.tr('evNoEvents')))
            : RefreshIndicator(
                onRefresh: _reload,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = box.maxWidth >= 860;
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                      children: [
                        Text(
                          context.tr('evSubtitle'),
                          style: const TextStyle(color: Dash.mute),
                        ),
                        const SizedBox(height: 12),
                        _tiles(wide),
                        const SizedBox(height: 14),
                        _controls(wide),
                        const SizedBox(height: 12),
                        _body(),
                        if (_view == _View.list) _pager(),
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
    Widget tile(String key, IconData icon, int? v, String? phase) =>
        DashStatTile(
          label: context.tr(key),
          icon: icon,
          value: v?.toString(),
          unavailable: !_summaryLoading && v == null,
          loading: _summaryLoading,
          onTap: () {
            _view = _view == _View.list ? _view : _View.list;
            _ask(_query.copyWith(phase: phase));
          },
        );
    final tiles = [
      tile('evTotal', Icons.event, s?.total, null),
      tile('evUpcomingEvents', Icons.upcoming, s?.upcoming, 'upcoming'),
      tile('evOngoing', Icons.play_circle_outline, s?.ongoing, 'ongoing'),
      tile(
        'evCompleted',
        Icons.check_circle_outline,
        s?.completed,
        'completed',
      ),
      tile('evCancelled', Icons.event_busy, s?.cancelled, 'cancelled'),
      if ((s?.draft ?? 0) > 0)
        tile('evDrafts', Icons.edit_note, s?.draft, 'draft'),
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

  Widget _controls(bool wide) {
    final q = _query;
    final fmt = DateFormat('d MMM y');
    InputDecoration deco(String label, {IconData? icon}) => InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon, size: 18),
      isDense: true,
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    );
    final listOnly = _view == _View.list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<_View>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: _View.list,
              label: Text(context.tr('evList')),
              icon: const Icon(Icons.view_agenda_outlined),
            ),
            ButtonSegment(
              value: _View.month,
              label: Text(context.tr('evMonth')),
              icon: const Icon(Icons.calendar_month_outlined),
            ),
            ButtonSegment(
              value: _View.week,
              label: Text(context.tr('evWeek')),
              icon: const Icon(Icons.view_week_outlined),
            ),
            ButtonSegment(
              value: _View.day,
              label: Text(context.tr('evDay')),
              icon: const Icon(Icons.today_outlined),
            ),
          ],
          selected: {_view},
          onSelectionChanged: (s) => _setView(s.first),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 260,
              child: TextField(
                controller: _search,
                onChanged: (_) => _typed(),
                decoration: deco(context.tr('evSearch'), icon: Icons.search),
              ),
            ),
            SizedBox(
              width: 190,
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: q.categoryId,
                decoration: deco(context.tr('evCategory')),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(context.tr('evAllCategories')),
                  ),
                  for (final c in _categories)
                    DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => _ask(_query.copyWith(categoryId: v)),
              ),
            ),
            if (listOnly) ...[
              SizedBox(
                width: 150,
                child: TextField(
                  controller: _venue,
                  onChanged: (_) => _typed(),
                  decoration: deco(context.tr('evVenue')),
                ),
              ),
              SizedBox(
                width: 150,
                child: TextField(
                  controller: _organizer,
                  onChanged: (_) => _typed(),
                  decoration: deco(context.tr('evOrganizer')),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _pickDate(true),
                icon: const Icon(Icons.event, size: 18),
                label: Text(
                  q.from == null
                      ? context.tr('evFrom')
                      : '${context.tr('evFrom')}: ${fmt.format(q.from!)}',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _pickDate(false),
                icon: const Icon(Icons.event, size: 18),
                label: Text(
                  q.to == null
                      ? context.tr('evTo')
                      : '${context.tr('evTo')}: ${fmt.format(q.to!.subtract(const Duration(days: 1)))}',
                ),
              ),
              PopupMenuButton<EventSort>(
                tooltip: context.tr('sort'),
                onSelected: (s) => _ask(
                  _query.copyWith(
                    sort: s,
                    descending: s == _query.sort ? !_query.descending : false,
                  ),
                ),
                itemBuilder: (_) => [
                  for (final s in EventSort.values)
                    CheckedPopupMenuItem(
                      value: s,
                      checked: q.sort == s,
                      child: Text(context.tr('evSort_${s.name}')),
                    ),
                ],
                child: Chip(
                  avatar: Icon(
                    q.descending ? Icons.arrow_downward : Icons.arrow_upward,
                    size: 16,
                  ),
                  label: Text(context.tr('evSort_${q.sort.name}')),
                ),
              ),
            ],
            if (q.filtered)
              TextButton.icon(
                onPressed: () {
                  _search.clear();
                  _venue.clear();
                  _organizer.clear();
                  _ask(EventQuery(sort: q.sort, descending: q.descending));
                },
                icon: const Icon(Icons.clear),
                label: Text(context.tr('mdClear')),
              ),
          ],
        ),
        if (q.phase != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Chip(
              label: Text(context.tr('evPhase_${q.phase}')),
              onDeleted: () => _ask(_query.copyWith(phase: null)),
            ),
          ),
      ],
    );
  }

  Widget _body() {
    if (_loading && _listed == null && _calendar.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return _Message(
        icon: _denied ? Icons.lock_outline : Icons.error_outline,
        title: context.tr(_denied ? 'evDenied' : 'evLoadFailed'),
        body: _denied ? context.tr('evDeniedBody') : _error!,
        action: _denied
            ? null
            : TextButton(
                onPressed: _loadEvents,
                child: Text(context.tr('retry')),
              ),
      );
    }
    return Opacity(
      opacity: _loading ? 0.5 : 1,
      child: switch (_view) {
        _View.list => _list(),
        _View.month => _month(),
        _View.week => _week(),
        _View.day => _day(),
      },
    );
  }

  Widget _tile(EventModel e, {bool showDate = false}) => EventTile(
    event: e,
    showDate: showDate,
    myResponse: _mine[e.id],
    onTap: () => _open(e),
  );

  Widget _empty() => _Message(
    icon: Icons.event_busy_outlined,
    title: context.tr(_query.filtered ? 'evNoMatch' : 'evNoEvents'),
    body: context.tr(_query.filtered ? 'evNoMatchBody' : 'evNoEventsBody'),
  );

  Widget _list() {
    final page = _listed;
    if (page == null || page.rows.isEmpty) return _empty();
    return Column(
      children: [for (final e in page.rows) _tile(e, showDate: true)],
    );
  }

  Widget _pager() {
    final page = _listed;
    if (page == null || page.total == 0) return const SizedBox.shrink();
    final size = _query.pageSize;
    final pages = page.pages(size);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            context.tr('evTotalShown').replaceAll('{n}', '${page.total}'),
            style: const TextStyle(color: Dash.mute),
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
                        _loadEvents();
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
                        _loadEvents();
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

  // ------------------------------------------------------------ calendar

  Widget _nav(String label, VoidCallback prev, VoidCallback next) => Row(
    children: [
      IconButton(
        tooltip: context.tr('mdPrev'),
        icon: const Icon(Icons.chevron_left),
        onPressed: prev,
      ),
      Expanded(
        child: Center(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
      ),
      TextButton(
        onPressed: () {
          _focused = dateOnly(DateTime.now());
          _selectedDay = _focused;
          _loadEvents();
        },
        child: Text(context.tr('evToday')),
      ),
      IconButton(
        tooltip: context.tr('mdNext'),
        icon: const Icon(Icons.chevron_right),
        onPressed: next,
      ),
    ],
  );

  void _shift({int months = 0, int days = 0}) {
    _focused = DateTime(
      _focused.year,
      _focused.month + months,
      _focused.day + days,
    );
    if (_view == _View.day) _selectedDay = _focused;
    if (_view == _View.month && months != 0) {
      _focused = DateTime(_focused.year, _focused.month);
      _selectedDay = _focused;
    }
    _loadEvents();
  }

  Widget _month() {
    final grid = monthGrid(_focused);
    final selected = eventsOnDay(_calendar, _selectedDay);
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Column(
      children: [
        _nav(
          DateFormat('MMMM yyyy').format(_focused),
          () => _shift(months: -1),
          () => _shift(months: 1),
        ),
        Row(
          children: [
            for (final n in names)
              Expanded(
                child: Center(
                  child: Text(
                    n,
                    style: const TextStyle(color: Dash.mute, fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1,
          children: [
            for (final day in grid)
              _DayCell(
                day: day,
                inMonth: day.month == _focused.month,
                selected: isSameDay(day, _selectedDay),
                events: eventsOnDay(_calendar, day),
                onTap: () => setState(() => _selectedDay = dateOnly(day)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            DateFormat('EEEE d MMMM').format(_selectedDay),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        if (selected.isEmpty) _empty(),
        for (final e in selected) _tile(e),
      ],
    );
  }

  Widget _week() {
    final start = startOfWeek(_focused);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _nav(
          '${DateFormat('d MMM').format(start)} - ${DateFormat('d MMM yyyy').format(start.add(const Duration(days: 6)))}',
          () => _shift(days: -7),
          () => _shift(days: 7),
        ),
        for (var i = 0; i < 7; i++)
          Builder(
            builder: (context) {
              final day = DateTime(start.year, start.month, start.day + i);
              final dayEvents = eventsOnDay(_calendar, day);
              final today = isSameDay(day, DateTime.now());
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 6),
                    child: Text(
                      DateFormat('EEEE d MMM').format(day),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: today ? Dash.gold : Dash.navy,
                      ),
                    ),
                  ),
                  if (dayEvents.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text('—', style: TextStyle(color: Dash.mute)),
                    ),
                  for (final e in dayEvents) _tile(e),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _day() {
    final events = eventsOnDay(_calendar, _selectedDay);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _nav(
          DateFormat('EEEE d MMMM yyyy').format(_selectedDay),
          () => _shift(days: -1),
          () => _shift(days: 1),
        ),
        if (events.isEmpty) _empty(),
        for (final e in events) _tile(e),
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
            style: const TextStyle(color: Dash.mute),
          ),
        ],
        if (action != null) action!,
      ],
    ),
  );
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.events,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool selected;
  final List<EventModel> events;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final today = isSameDay(day, DateTime.now());
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: today ? Border.all(color: AppColors.primary) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${day.day}',
              style: TextStyle(
                color: inMonth ? AppColors.gray800 : AppColors.gray400,
                fontWeight: today ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final e in events.take(3))
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: e.isCancelled
                          ? AppColors.gray400
                          : colorFromHex(e.category?.color ?? '#94A3B8'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
