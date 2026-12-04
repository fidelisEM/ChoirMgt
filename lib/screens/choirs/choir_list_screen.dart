import '../../theme/app_colors.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/join_request_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/choir_directory_service.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_directory.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/helpers.dart';
import '../../widgets/choir_card.dart';
import '../../widgets/dashboard/dash_basics.dart';
import '../../widgets/dashboard/dash_palette.dart';
import '../../widgets/join_request_sheet.dart';
import '../../widgets/page_column.dart';
import 'choir_detail_screen.dart';
import 'choir_locations_screen.dart';
import 'choir_public_detail_screen.dart';
import 'create_choir_screen.dart';
import 'edit_choir_screen.dart';
import 'join_requests_screen.dart';
import 'request_choir_screen.dart';

/// Where choirs are found and managed: every registered choir can be searched
/// and filtered, people can ask to join, see the choirs they belong to and
/// switch between them, and those allowed can manage a choir. The list is read
/// a page at a time from the database, so nothing depends on what is already
/// on the screen.
class ChoirListScreen extends StatefulWidget {
  const ChoirListScreen({super.key, this.directory, this.testUserId});

  /// For tests: where choirs are read from.
  final ChoirDirectoryService? directory;

  /// For tests: who is signed in, when there is no signed-in account.
  @visibleForTesting
  final String? testUserId;

  @override
  State<ChoirListScreen> createState() => _ChoirListScreenState();
}

class _ChoirListScreenState extends State<ChoirListScreen> {
  late final ChoirDirectoryService _directory =
      widget.directory ?? ChoirDirectoryService();
  final _joins = JoinRequestController();
  final _search = TextEditingController();
  Timer? _debounce;

  ChoirFilter _filter = ChoirFilter.all;
  String? _diocese;
  String? _parish;

  List<ChoirModel> _items = [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  String? _busyChoir;

  ChoirRelations _relations = const ChoirRelations();
  ChoirFacets _facets = const ChoirFacets({});
  int? _total;
  bool _totalFailed = false;

  String? get _userId =>
      widget.testUserId ?? context.read<AuthController>().currentUser?.id;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _joins.dispose();
    super.dispose();
  }

  /// Loads everything the first time, and again on a refresh.
  Future<void> _start() async {
    if (!mounted) return;
    final auth = context.read<AuthController>();
    final choirs = context.read<ChoirController>();
    final user = auth.currentUser;
    setState(() {
      _loading = true;
      _error = null;
    });
    // The choirs this person looks after, for what they may manage here.
    if (user != null) {
      await choirs.loadChoirs(userId: user.id, adminView: auth.isAdmin);
    }
    final id = _userId;
    final results = await Future.wait([
      id == null ? Future.value(const ChoirRelations()) : _relationsOf(id),
      _directory.totalActive(),
      _directory.facets(),
    ]);
    if (!mounted) return;
    setState(() {
      _relations = results[0] as ChoirRelations;
      _total = results[1] as int?;
      _totalFailed = _total == null;
      _facets = results[2] as ChoirFacets;
    });
    await _reload();
  }

  Future<ChoirRelations> _relationsOf(String id) async {
    try {
      return await _directory.relations(id);
    } catch (e) {
      debugPrint('Choirs: relations: $e');
      return _relations;
    }
  }

  /// Starts again from the first page with the current search and filters.
  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 0;
    });
    try {
      final page = await _directory.search(
        query: _search.text,
        filter: _filter,
        diocese: _diocese,
        parish: _parish,
        relations: _queryRelations(),
      );
      if (!mounted) return;
      setState(() {
        _items = page.choirs;
        _hasMore = page.hasMore;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Choirs: search: $e');
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await _directory.search(
        query: _search.text,
        filter: _filter,
        diocese: _diocese,
        parish: _parish,
        relations: _queryRelations(),
        page: _page + 1,
      );
      if (!mounted) return;
      setState(() {
        _page++;
        _items = [..._items, ...page.choirs];
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      debugPrint('Choirs: more: $e');
      if (!mounted) return;
      setState(() => _loadingMore = false);
      Helpers.showErrorSnackbar(context.tr('chLoadFailed'));
    }
  }

  /// Search after typing pauses, so each key press does not ask the database.
  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
    setState(() {}); // for the clear button
  }

  Future<void> _refreshRelations() async {
    final id = _userId;
    if (id == null) return;
    final next = await _relationsOf(id);
    if (!mounted) return;
    setState(() => _relations = next);
  }

  // ------------------------------------------------------ who may do what
  bool _isOwner(ChoirModel choir, AuthController auth) =>
      auth.isAdmin ||
      choir.adminId == auth.currentUser?.id ||
      choir.leaderId == auth.currentUser?.id;

  /// Edit, switch on or off, and see the members of a choir: its admin and
  /// leader, account Admins, and anyone whose role lets them manage members.
  bool _canManage(ChoirModel choir, AuthController auth) =>
      _isOwner(choir, auth) ||
      context.read<MyChoirPermissions>().can(
        ChoirPermission.manageMembers,
        choir.id,
      );

  bool _canApprove(ChoirModel choir) => context.read<MyChoirPermissions>().can(
    ChoirPermission.approveJoinRequests,
    choir.id,
  );

  /// The relations with the choirs this person manages added, so the
  /// "choirs I manage" list and the count above it always agree.
  ChoirRelations _queryRelations() {
    final auth = context.read<AuthController>();
    final choirs = context.read<ChoirController>();
    return _relations.withManaged({
      for (final c in choirs.choirs)
        if (_canManage(c, auth)) c.id,
    });
  }

  ChoirRelation _relation(ChoirModel choir, AuthController auth) => relationOf(
    choir: choir,
    isMember: _relations.memberOf.contains(choir.id),
    isManager: _canManage(choir, auth),
    hasPending: _relations.pending.containsKey(choir.id),
  );

  // --------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('choirs')),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
        actions: [
          Consumer<AuthController>(
            builder: (context, auth, _) => auth.isAdmin
                ? IconButton(
                    tooltip: context.tr('clTitle'),
                    icon: const Icon(Icons.travel_explore),
                    onPressed: () => Get.to(() => const ChoirLocationsScreen()),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
      body: Container(
        color: Dash.paper,
        child: PageColumn(
          maxWidth: 1100,
          child: Consumer3<AuthController, ChoirController, MyChoirPermissions>(
            builder: (context, auth, choirs, _, _) => RefreshIndicator(
              onRefresh: _start,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  _header(auth),
                  const SizedBox(height: 14),
                  _summary(auth, choirs),
                  const SizedBox(height: 14),
                  _searchBox(),
                  const SizedBox(height: 10),
                  _filters(),
                  const SizedBox(height: 14),
                  _body(auth, choirs),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(AuthController auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('choirs'),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Dash.navy,
                    ),
                  ),
                  Text(
                    context.tr('chSubtitle'),
                    style: TextStyle(color: Dash.mute),
                  ),
                ],
              ),
            ),
            // Account Admins add a choir directly; everyone else sends a
            // request, which an Admin approves before the choir exists.
            FilledButton.icon(
              onPressed: _createOrRequest,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                context.tr(
                  auth.isAdmin ? 'choirCreateButton' : 'chRequestChoir',
                ),
              ),
              style: FilledButton.styleFrom(backgroundColor: Dash.navy),
            ),
          ],
        ),
      ],
    );
  }

  Widget _summary(AuthController auth, ChoirController choirs) {
    final managed = [
      for (final c in choirs.choirs)
        if (_canManage(c, auth)) c,
    ].length;
    final tiles = <Widget>[
      DashStatTile(
        label: context.tr('chSumTotal'),
        icon: Icons.church_rounded,
        value: _total?.toString(),
        unavailable: _totalFailed,
        loading: _loading && _total == null && !_totalFailed,
        onTap: () => _setFilter(ChoirFilter.all),
      ),
      DashStatTile(
        label: context.tr('chSumMine'),
        icon: Icons.groups_rounded,
        value: '${_relations.memberOf.length}',
        onTap: () => _setFilter(ChoirFilter.mine),
      ),
      DashStatTile(
        label: context.tr('chSumPending'),
        icon: Icons.hourglass_top_rounded,
        value: '${_relations.pending.length}',
        onTap: () => _setFilter(ChoirFilter.pending),
      ),
      if (managed > 0)
        DashStatTile(
          label: context.tr('chSumManage'),
          icon: Icons.admin_panel_settings_rounded,
          value: '$managed',
          onTap: () => _setFilter(ChoirFilter.managed),
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 700 ? tiles.length : 2;
        final rows = <Widget>[];
        for (var i = 0; i < tiles.length; i += columns) {
          final row = tiles.skip(i).take(columns).toList();
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < row.length; j++) ...[
                    if (j > 0) const SizedBox(width: 12),
                    Expanded(child: row[j]),
                  ],
                ],
              ),
            ),
          );
          if (i + columns < tiles.length) rows.add(const SizedBox(height: 12));
        }
        return Column(children: rows);
      },
    );
  }

  Widget _searchBox() {
    return TextField(
      controller: _search,
      onChanged: _onSearchChanged,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) {
        _debounce?.cancel();
        _reload();
      },
      decoration: InputDecoration(
        hintText: context.tr('chSearchHint'),
        prefixIcon: const Icon(Icons.search),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Dash.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Dash.line),
        ),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _search.clear();
                  _debounce?.cancel();
                  _reload();
                },
              ),
      ),
    );
  }

  void _setFilter(ChoirFilter f) {
    if (_filter == f) return;
    setState(() => _filter = f);
    _reload();
  }

  Widget _filters() {
    final dioceses = _facets.dioceses;
    final parishes = _facets.parishes(_diocese);
    final anyPlaceFilter = _diocese != null || _parish != null;
    Widget place(
      String hint,
      List<String> options,
      String? value,
      ValueChanged<String?> onChanged,
    ) {
      return SizedBox(
        width: 220,
        child: DropdownButtonFormField<String?>(
          initialValue: options.contains(value) ? value : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: hint,
            isDense: true,
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Dash.line),
            ),
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(context.tr('chAny')),
            ),
            for (final o in options)
              DropdownMenuItem<String?>(
                value: o,
                child: Text(o, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: onChanged,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final f in ChoirFilter.values)
              if (f != ChoirFilter.managed ||
                  _queryRelations().managed.isNotEmpty)
                ChoiceChip(
                  label: Text(context.tr('chFilter2_${f.name}')),
                  selected: _filter == f,
                  selectedColor: Dash.goldSoft,
                  onSelected: (_) => _setFilter(f),
                ),
          ],
        ),
        if (dioceses.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              place(context.tr('chDiocese'), dioceses, _diocese, (v) {
                setState(() {
                  _diocese = v;
                  _parish = null; // a parish belongs to one diocese
                });
                _reload();
              }),
              if (parishes.isNotEmpty)
                place(context.tr('chParish'), parishes, _parish, (v) {
                  setState(() => _parish = v);
                  _reload();
                }),
              if (anyPlaceFilter)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _diocese = null;
                      _parish = null;
                    });
                    _reload();
                  },
                  child: Text(context.tr('chClearFilters')),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _body(AuthController auth, ChoirController choirs) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator(color: Dash.navyLight)),
      );
    }
    if (_error != null) {
      return DashPanel(
        title: context.tr('chLoadFailed'),
        icon: Icons.cloud_off_rounded,
        unavailable: true,
        onRetry: _reload,
        child: const SizedBox.shrink(),
      );
    }
    if (_items.isEmpty) {
      return DashMessage(
        icon: Icons.search_off_rounded,
        text: context.tr(switch ((_filter, _search.text.trim().isNotEmpty)) {
          (_, true) => 'chEmptySearch',
          (ChoirFilter.mine, _) => 'chEmptyMine',
          (ChoirFilter.managed, _) => 'chEmptyMine',
          (ChoirFilter.pending, _) => 'chEmptyPending',
          (ChoirFilter.available, _) => 'chEmptyAvailable',
          _ => 'chEmptyNone',
        }),
      );
    }
    final cards = [for (final c in _items) _card(c, auth, choirs)];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 860;
        Widget list;
        if (wide) {
          final left = <Widget>[], right = <Widget>[];
          for (var i = 0; i < cards.length; i++) {
            (i.isEven ? left : right).add(cards[i]);
          }
          list = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Column(children: left)),
              const SizedBox(width: 14),
              Expanded(child: Column(children: right)),
            ],
          );
        } else {
          list = Column(children: cards);
        }
        return Column(
          children: [
            list,
            if (_hasMore)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: OutlinedButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: _loadingMore
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(context.tr('chLoadMore')),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _card(ChoirModel choir, AuthController auth, ChoirController choirs) {
    final relation = _relation(choir, auth);
    return ChoirCard(
      choir: choir,
      relation: relation,
      roles: _relations.roles[choir.id] ?? const [],
      selected: choirs.selectedChoir?.id == choir.id,
      busy: _busyChoir == choir.id,
      actions: actionsFor(relation, canApproveRequests: _canApprove(choir)),
      onAction: (a) => _act(choir, relation, a),
    );
  }

  // --------------------------------------------------------------- actions
  Future<void> _act(
    ChoirModel choir,
    ChoirRelation relation,
    ChoirAction action,
  ) async {
    switch (action) {
      case ChoirAction.openDashboard:
        await context.read<ChoirController>().selectChoir(choir);
        Get.offAllNamed('/dashboard');
      case ChoirAction.viewChoir:
      case ChoirAction.viewMembers:
        await context.read<ChoirController>().selectChoir(choir);
        await Get.to(() => ChoirDetailScreen(choir: choir));
        await _reload();
      case ChoirAction.viewDetails:
        await Get.to(
          () => ChoirPublicDetailScreen(
            choir: choir,
            relation: relation,
            onAction: (a) => _publicAction(choir, a),
          ),
        );
      case ChoirAction.requestToJoin:
        await _requestToJoin(choir);
      case ChoirAction.cancelRequest:
        await _cancelRequest(choir);
      case ChoirAction.manage:
        await _manage(choir);
      case ChoirAction.manageRequests:
        await Get.to(
          () => JoinRequestsScreen(choirId: choir.id, choirName: choir.name),
        );
        await _refreshRelations();
    }
  }

  /// The join and cancel buttons on the details screen.
  Future<bool> _publicAction(ChoirModel choir, ChoirAction action) =>
      action == ChoirAction.requestToJoin
      ? _requestToJoin(choir)
      : _cancelRequest(choir);

  /// Shows the form, then sends the request. Returns whether it was sent.
  Future<bool> _requestToJoin(ChoirModel choir) async {
    final userId = _userId;
    if (userId == null) return false;
    final message = await showJoinRequestSheet(
      context,
      choir: choir,
      user: context.read<AuthController>().currentUser,
    );
    if (message == null || !mounted) return false;

    setState(() => _busyChoir = choir.id);
    await _joins.loadMyRequests(userId);
    final outcome = await _joins.requestToJoin(
      choirId: choir.id,
      userId: userId,
      message: message.isEmpty ? null : message,
    );
    await _refreshRelations();
    if (!mounted) return false;
    setState(() => _busyChoir = null);
    switch (outcome) {
      case JoinOutcome.sent:
        Helpers.showSuccessSnackbar(context.tr('chJoinSent'));
        if (_filter == ChoirFilter.available) await _reload();
        return true;
      case JoinOutcome.alreadyPending:
        Helpers.showInfoSnackbar(context.tr('chJoinAlready'));
      case JoinOutcome.alreadyMember:
        Helpers.showInfoSnackbar(context.tr('chJoinMember'));
      case JoinOutcome.failed:
        Helpers.showErrorSnackbar(context.tr('chJoinFailed'));
    }
    return false;
  }

  Future<bool> _cancelRequest(ChoirModel choir) async {
    final userId = _userId;
    final requestId = _relations.pending[choir.id];
    if (userId == null || requestId == null) return false;
    final go = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(d.tr('chCancelTitle')),
        content: Text(choir.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(d.tr('chKeep')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(d.tr('chActCancel')),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return false;
    setState(() => _busyChoir = choir.id);
    final ok = await _joins.cancel(requestId, userId);
    await _refreshRelations();
    if (!mounted) return false;
    setState(() => _busyChoir = null);
    if (ok) {
      Helpers.showSuccessSnackbar(context.tr('chJoinCancelled'));
      if (_filter == ChoirFilter.pending) await _reload();
    } else {
      Helpers.showErrorSnackbar(context.tr('chCancelFailed'));
    }
    return ok;
  }

  Future<void> _createOrRequest() async {
    final admin = context.read<AuthController>().isAdmin;
    await Get.to(
      () => admin ? const CreateChoirScreen() : const RequestChoirScreen(),
    );
    await _start();
  }

  /// What can be done to a choir by those who manage it. A choir is switched
  /// off, never deleted from here, so its history stays.
  Future<void> _manage(ChoirModel choir) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(sheet.tr('chManageEdit')),
              onTap: () => Navigator.pop(sheet, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.groups_rounded),
              title: Text(sheet.tr('chManageMembers')),
              onTap: () => Navigator.pop(sheet, 'members'),
            ),
            ListTile(
              leading: Icon(
                choir.isActive
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
              ),
              title: Text(
                sheet.tr(choir.isActive ? 'chDeactivate' : 'chReactivate'),
              ),
              onTap: () => Navigator.pop(
                sheet,
                choir.isActive ? 'deactivate' : 'reactivate',
              ),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'edit':
        final result = await Get.to(() => EditChoirScreen(choir: choir));
        if (result == true) await _start();
      case 'members':
        await context.read<ChoirController>().selectChoir(choir);
        await Get.to(() => ChoirDetailScreen(choir: choir));
        await _reload();
      case 'deactivate':
        await _deactivate(choir);
      case 'reactivate':
        await _setActive(choir, true);
    }
  }

  Future<void> _deactivate(ChoirModel choir) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(d.tr('chDeactivateTitle')),
        content: Text('${choir.name}\n\n${d.tr('chDeactivateBody')}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(d.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(d.tr('chDeactivate')),
          ),
        ],
      ),
    );
    if (go == true) await _setActive(choir, false);
  }

  Future<void> _setActive(ChoirModel choir, bool active) async {
    final ok = await context.read<ChoirController>().setChoirActive(
      choir.id,
      active,
    );
    if (!mounted) return;
    if (ok) {
      Helpers.showSuccessSnackbar(
        context.tr(active ? 'chReactivated' : 'chDeactivated'),
      );
      await _start();
    } else {
      Helpers.showErrorSnackbar(context.tr('chChangeFailed'));
    }
  }
}
