import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/choir_controller.dart';
import '../../services/global_search_service.dart';
import '../../utils/app_translations.dart';
import '../../widgets/dashboard/dash_palette.dart';
import '../../widgets/page_column.dart';

/// Searches the choir's members, events, projects and songs, the music
/// library and the choirs at once. Tapping a result opens the part of the
/// app it belongs to.
class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({
    super.key,
    this.initialQuery = '',
    required this.onOpenTab,
    this.allowedTabs,
    this.service,
    this.choirId,
  });

  final String initialQuery;

  /// Opens a dashboard tab.
  final void Function(int tab) onOpenTab;

  /// The tabs this person can open; results elsewhere are not searched.
  final Set<int>? allowedTabs;
  final GlobalSearchService? service;

  /// The choir to search, for tests; otherwise the chosen one.
  final String? choirId;

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  late final GlobalSearchService _service =
      widget.service ?? GlobalSearchService();
  late final TextEditingController _text = TextEditingController(
    text: widget.initialQuery,
  );
  Timer? _debounce;
  SearchResults? _results;
  bool _searching = false;
  int _ticket = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().length >= GlobalSearchService.minLength) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _run());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  String? get _choirId {
    if (widget.choirId != null) return widget.choirId;
    final c = context.read<ChoirController>();
    return (c.selectedChoir ?? (c.choirs.isEmpty ? null : c.choirs.first))?.id;
  }

  void _changed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _run);
    setState(() {});
  }

  Future<void> _run() async {
    final q = _text.text.trim();
    if (q.length < GlobalSearchService.minLength) {
      setState(() {
        _results = null;
        _searching = false;
      });
      return;
    }
    final ticket = ++_ticket;
    setState(() => _searching = true);
    final allowed = widget.allowedTabs;
    final r = await _service.search(
      q,
      choirId: _choirId,
      only: allowed == null
          ? null
          : {
              for (final g in SearchGroup.values)
                if (allowed.contains(g.tab)) g,
            },
    );
    // A newer search has started: this answer is out of date.
    if (!mounted || ticket != _ticket) return;
    setState(() {
      _results = r;
      _searching = false;
    });
  }

  String _label(SearchGroup g) => context.tr(switch (g) {
    SearchGroup.choirs => 'gsChoirs',
    SearchGroup.members => 'gsMembers',
    SearchGroup.songs => 'gsSongs',
    SearchGroup.library => 'gsLibrary',
    SearchGroup.events => 'gsEvents',
    SearchGroup.projects => 'gsProjects',
  });

  IconData _icon(SearchGroup g) => switch (g) {
    SearchGroup.choirs => Icons.church_outlined,
    SearchGroup.members => Icons.person_outline,
    SearchGroup.songs => Icons.queue_music_outlined,
    SearchGroup.library => Icons.library_music_outlined,
    SearchGroup.events => Icons.event_outlined,
    SearchGroup.projects => Icons.assignment_outlined,
  };

  void _open(SearchGroup g) {
    Navigator.of(context).pop();
    widget.onOpenTab(g.tab);
  }

  @override
  Widget build(BuildContext context) {
    final r = _results;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
        title: TextField(
          key: const Key('globalSearchField'),
          controller: _text,
          autofocus: true,
          onChanged: _changed,
          onSubmitted: (_) => _run(),
          style: const TextStyle(color: Colors.white),
          cursorColor: Colors.white,
          decoration: InputDecoration(
            border: InputBorder.none,
            filled: false,
            hintText: context.tr('gsHint'),
            hintStyle: const TextStyle(color: Colors.white70),
          ),
        ),
      ),
      body: PageColumn(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_searching) const LinearProgressIndicator(),
            if (_text.text.trim().length < GlobalSearchService.minLength)
              _note(context.tr('gsTypeMore'))
            else if (r != null) ...[
              if (_choirId == null) _note(context.tr('gsNoChoir')),
              if (r.isEmpty && r.failed.isEmpty && !_searching)
                _note(context.tr('gsNoResults')),
              for (final g in SearchGroup.values)
                if (r.failed.contains(g))
                  _failed(g)
                else if ((r.hits[g] ?? const []).isNotEmpty)
                  _section(g, r.hits[g]!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: Dash.mute),
    ),
  );

  Widget _failed(SearchGroup g) => ListTile(
    leading: Icon(Icons.error_outline, color: Dash.mute),
    title: Text('${_label(g)}: ${context.tr('gsFailed')}'),
  );

  Widget _section(SearchGroup g, List<SearchHit> hits) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Container(
      decoration: BoxDecoration(
        color: Dash.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Dash.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                _label(g),
                style: TextStyle(fontWeight: FontWeight.w700, color: Dash.mute),
              ),
            ),
            for (final h in hits)
              ListTile(
                leading: Icon(_icon(g), color: Dash.navyLight),
                title: Text(h.title),
                subtitle: h.subtitle.isEmpty ? null : Text(h.subtitle),
                onTap: () => _open(g),
              ),
          ],
        ),
      ),
    ),
  );
}
