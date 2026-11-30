import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/event_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/event_helpers.dart';
import '../../utils/event_ui.dart';
import '../../widgets/page_column.dart';
import 'event_categories_screen.dart';
import 'event_detail_screen.dart';
import 'event_form_screen.dart';
import 'event_tile.dart';
import '../../widgets/ui_kit.dart';

enum _View { agenda, month, week }

/// The choir calendar: an agenda, a month grid and a week list, with the
/// member's own responses on every event.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  final _service = EventService();
  List<EventModel> _events = [];
  List<EventCategory> _categories = [];
  Map<String, EventRsvp> _mine = {};
  bool _loading = true;
  bool _history = false;
  _View _view = _View.agenda;
  String? _categoryId;
  DateTime _focused = DateTime.now();
  DateTime _selectedDay = dateOnly(DateTime.now());

  String? get _choirId {
    final choirs = context.read<ChoirController>();
    return choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final choirId = _choirId;
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    if (choirId == null) {
      setState(() => _loading = false);
      return;
    }
    final results = await Future.wait([
      _service.events(choirId),
      _service.categories(choirId),
      _service.myRsvps(userId),
    ]);
    if (!mounted) return;
    setState(() {
      _events = results[0] as List<EventModel>;
      _categories = results[1] as List<EventCategory>;
      _mine = results[2] as Map<String, EventRsvp>;
      _loading = false;
    });
  }

  bool get _canCreate {
    final id = _choirId;
    final perms = context.read<MyChoirPermissions>();
    return perms.can(ChoirPermission.manageEvents, id) ||
        perms.can(ChoirPermission.manageRehearsals, id) ||
        perms.can(ChoirPermission.manageCommitteeEvents, id);
  }

  bool get _canManageCategories => context.read<MyChoirPermissions>().can(
    ChoirPermission.assignRoles,
    _choirId,
  );

  List<EventModel> get _visible {
    final now = DateTime.now();
    return _events
        .where((e) => _categoryId == null || e.categoryId == _categoryId)
        .where((e) => _view != _View.agenda || (_history == e.isPast(now)))
        .toList();
  }

  Future<void> _open(EventModel event) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EventDetailScreen(event: event)),
    );
    await _load();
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
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('evEvents')),
        actions: [
          if (_canManageCategories)
            IconButton(
              tooltip: context.tr('evManageCategories'),
              icon: const Icon(Icons.category_outlined),
              onPressed: () async {
                final choirId = _choirId;
                if (choirId == null) return;
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EventCategoriesScreen(choirId: choirId),
                  ),
                );
                await _load();
              },
            ),
          if (_canCreate)
            IconButton(
              tooltip: context.tr('evNewEvent'),
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _create,
            ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _choirId == null
              ? Center(child: Text(context.tr('evNoEvents')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      _hero(context),
                      const SizedBox(height: 14),
                      _controls(context),
                      const SizedBox(height: 12),
                      switch (_view) {
                        _View.agenda => _agenda(context),
                        _View.month => _month(context),
                        _View.week => _week(context),
                      },
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _hero(BuildContext context) {
    final now = DateTime.now();
    final upcoming = _events.where(
      (e) => !e.isDraft && !e.isCancelled && !e.isPast(now),
    );
    final soon = upcoming.where(
      (e) => e.startsAt.isBefore(now.add(const Duration(days: 7))),
    );
    final waiting = upcoming.where(
      (e) => e.registrationRequired && _mine[e.id] == null,
    );
    return HeroHeader(
      icon: Icons.event_rounded,
      title: context.tr('evEvents'),
      subtitle: DateFormat('EEEE d MMMM').format(now),
      stats: [
        HeroStat('${upcoming.length}', context.tr('evUpcomingEvents')),
        HeroStat('${soon.length}', context.tr('evThisWeek')),
        HeroStat('${waiting.length}', context.tr('evRespondPrompt')),
      ],
    );
  }

  Widget _controls(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<_View>(
          segments: [
            ButtonSegment(
              value: _View.agenda,
              label: Text(context.tr('evAgenda')),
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
          ],
          selected: {_view},
          onSelectionChanged: (s) => setState(() => _view = s.first),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: _categoryId,
                isExpanded: true,
                decoration: const InputDecoration(isDense: true),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(context.tr('evAllCategories')),
                  ),
                  for (final c in _categories)
                    DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _categoryId = v),
              ),
            ),
            if (_view == _View.agenda) ...[
              const SizedBox(width: 12),
              FilterChip(
                label: Text(context.tr('evHistory')),
                selected: _history,
                onSelected: (v) => setState(() => _history = v),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _tile(EventModel e, {bool showDate = false}) => EventTile(
    event: e,
    showDate: showDate,
    myResponse: _mine[e.id],
    onTap: () => _open(e),
  );

  Widget _empty(BuildContext context) => EmptyState(
    icon: Icons.event_busy_outlined,
    text: context.tr('evNoEvents'),
  );

  Widget _agenda(BuildContext context) {
    final grouped = groupByDay(_visible);
    final days = grouped.keys.toList();
    if (_history) days.sort((a, b) => b.compareTo(a));
    if (days.isEmpty) return _empty(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final day in days) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(
              isSameDay(day, DateTime.now())
                  ? '${context.tr('evToday')} · ${DateFormat('d MMM').format(day)}'
                  : DateFormat('EEEE d MMMM').format(day),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.gray800,
              ),
            ),
          ),
          for (final e in grouped[day]!) _tile(e),
        ],
      ],
    );
  }

  Widget _month(BuildContext context) {
    final grid = monthGrid(_focused);
    final visible = _visible;
    final selected = eventsOnDay(visible, _selectedDay);
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(
                () => _focused = DateTime(_focused.year, _focused.month - 1),
              ),
            ),
            Expanded(
              child: Center(
                child: Text(
                  DateFormat('MMMM yyyy').format(_focused),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => setState(
                () => _focused = DateTime(_focused.year, _focused.month + 1),
              ),
            ),
          ],
        ),
        Row(
          children: [
            for (final n in names)
              Expanded(
                child: Center(
                  child: Text(
                    n,
                    style: const TextStyle(
                      color: AppColors.gray500,
                      fontSize: 12,
                    ),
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
                events: eventsOnDay(visible, day),
                onTap: () => setState(() => _selectedDay = dateOnly(day)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            DateFormat('EEEE d MMMM').format(_selectedDay),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 8),
        if (selected.isEmpty) _empty(context),
        for (final e in selected) _tile(e),
      ],
    );
  }

  Widget _week(BuildContext context) {
    final start = startOfWeek(_focused);
    final visible = _visible;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(
                () => _focused = _focused.subtract(const Duration(days: 7)),
              ),
            ),
            Expanded(
              child: Center(
                child: Text(
                  '${DateFormat('d MMM').format(start)} - ${DateFormat('d MMM yyyy').format(start.add(const Duration(days: 6)))}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => setState(
                () => _focused = _focused.add(const Duration(days: 7)),
              ),
            ),
          ],
        ),
        for (var i = 0; i < 7; i++) ...[
          Builder(
            builder: (context) {
              final day = DateTime(start.year, start.month, start.day + i);
              final dayEvents = eventsOnDay(visible, day);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 6),
                    child: Text(
                      DateFormat('EEEE d MMM').format(day),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isSameDay(day, DateTime.now())
                            ? AppColors.primary
                            : AppColors.gray800,
                      ),
                    ),
                  ),
                  if (dayEvents.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        '—',
                        style: TextStyle(color: AppColors.gray400),
                      ),
                    ),
                  for (final e in dayEvents) _tile(e),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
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
