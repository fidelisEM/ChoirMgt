import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../models/year_statement_model.dart';
import '../../services/contribution_service.dart';
import '../../services/finance_service.dart';
import '../../services/sheet_export.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/year_statement_sheet.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import '../../widgets/report_section_card.dart';
import '../../widgets/search_picker.dart';

/// Someone a statement can be made for.
class StatementSubject {
  const StatementSubject({
    required this.kind,
    required this.id,
    required this.label,
  });

  /// 'member' or 'choir'.
  final String kind;
  final String id;
  final String label;
}

/// The year-end statement of account: what was asked, what was paid and
/// receipted, what was still owed on 31 December, and what was reversed, worked
/// out from the records for one calendar year. A member sees their own;
/// a treasurer picks a member or a choir in their unit. It can be saved as a
/// PDF, Excel or CSV file for a parish council or an auditor.
class YearStatementScreen extends StatefulWidget {
  /// A member's own statement: one entry for each choir they belong to.
  const YearStatementScreen.mine({
    super.key,
    required List<StatementSubject> this.fixed,
  }) : choir = null;

  /// A treasurer's statements: the person or choir is chosen on the screen.
  const YearStatementScreen.forTreasurer({
    super.key,
    required ChoirModel this.choir,
  }) : fixed = null;

  final List<StatementSubject>? fixed;
  final ChoirModel? choir;

  @override
  State<YearStatementScreen> createState() => _YearStatementScreenState();
}

class _YearStatementScreenState extends State<YearStatementScreen> {
  final _finance = FinanceService();
  late int _year = DateTime.now().year;
  String _kind = 'member';
  String? _subjectId;
  List<ScopeMember> _members = [];
  List<ScopeChoir> _choirs = [];
  YearStatement? _statement;
  bool _loading = false;
  bool _noScope = false;
  String? _error;

  bool get _fixed => widget.fixed != null;

  @override
  void initState() {
    super.initState();
    if (_fixed) {
      _subjectId = widget.fixed!.first.id;
      _kind = widget.fixed!.first.kind;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    } else {
      _loadScope();
    }
  }

  Future<void> _loadScope() async {
    final service = ContributionService();
    final anchor = widget.choir!.id;
    final levels = await service.scopeLevelsFor(anchor);
    if (levels.isEmpty) {
      if (mounted) setState(() => _noScope = true);
      return;
    }
    final widest = levels.last;
    final members = await service.scopeMembers(anchor, widest);
    final choirs = await service.scopeChoirs(anchor, widest);
    if (!mounted) return;
    setState(() {
      _members = members;
      _choirs = choirs;
    });
  }

  Future<void> _load() async {
    final id = _subjectId;
    if (id == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _finance.yearStatement(
      kind: _kind,
      subjectId: id,
      year: _year,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _statement = result.statement;
      _error = result.error;
    });
  }

  Future<void> _export(YearStatement s, String kind) async {
    final title = '${context.tr('ysTitle')} ${s.year}';
    final subtitle = [
      s.name,
      if (s.registration.isNotEmpty) s.registration,
      if (s.kind == 'member') s.choir,
      if (s.parish.isNotEmpty) s.parish,
    ].join(' · ');
    final safe = s.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    final saved = await saveSections(
      kind: kind,
      fileName: 'statement_${s.year}_$safe',
      title: title,
      subtitle: subtitle,
      period: '${s.year}',
      currency: s.currencies.join(', '),
      sections: yearStatementSections(s, context.tr),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: saved == null ? AppColors.error : AppColors.success,
        content: Text(
          saved == null
              ? context.tr('ctExportFailed')
              : context.tr('ctExported'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _statement;
    final now = DateTime.now().year;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('ysTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        actions: [
          if (s != null && !s.isEmpty)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              onSelected: (v) => _export(s, v),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'pdf',
                  child: Text(context.tr('trExportPdf')),
                ),
                PopupMenuItem(
                  value: 'xlsx',
                  child: Text(context.tr('ctExportExcel')),
                ),
                PopupMenuItem(
                  value: 'csv',
                  child: Text(context.tr('ctExportCsv')),
                ),
              ],
            ),
        ],
      ),
      body: PageColumn(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var y = now; y > now - 6; y--)
                  SkyChip(
                    label: '$y',
                    selected: _year == y,
                    onTap: () {
                      setState(() => _year = y);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_fixed && widget.fixed!.length > 1)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in widget.fixed!)
                    SkyChip(
                      label: f.label,
                      selected: _subjectId == f.id,
                      onTap: () {
                        setState(() {
                          _subjectId = f.id;
                          _kind = f.kind;
                        });
                        _load();
                      },
                    ),
                ],
              ),
            if (!_fixed) ..._pickers(),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(
                  child: CircularProgressIndicator(color: Sky.strong),
                ),
              )
            else if (_error != null)
              SkyCard(accent: AppColors.error, child: Text(_error!))
            else if (s != null)
              ..._content(s)
            else if (!_fixed && !_noScope)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(context.tr('ysPick'))),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _pickers() {
    if (_noScope) {
      return [
        SkyCard(
          accent: AppColors.warning,
          child: Text(context.tr('ysNoScope')),
        ),
      ];
    }
    return [
      Wrap(
        spacing: 8,
        children: [
          SkyChip(
            label: context.tr('ysMember'),
            icon: Icons.person_outline,
            selected: _kind == 'member',
            onTap: () => setState(() {
              _kind = 'member';
              _subjectId = null;
              _statement = null;
            }),
          ),
          SkyChip(
            label: context.tr('ysChoir'),
            icon: Icons.groups_outlined,
            selected: _kind == 'choir',
            onTap: () => setState(() {
              _kind = 'choir';
              _subjectId = null;
              _statement = null;
            }),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_kind == 'member')
        SearchPickerField<String>(
          key: const ValueKey('pick-member'),
          label: context.tr('ysMember'),
          icon: Icons.person_outline,
          items: [
            for (final m in _members)
              PickerItem(
                value: m.id,
                title: m.name.isEmpty ? m.registrationNumber : m.name,
                subtitle: '${m.choirName} · ${m.registrationNumber}',
              ),
          ],
          value: _subjectId,
          onChanged: (v) {
            setState(() => _subjectId = v);
            _load();
          },
        )
      else
        SearchPickerField<String>(
          key: const ValueKey('pick-choir'),
          label: context.tr('ysChoir'),
          icon: Icons.groups_outlined,
          items: [
            for (final c in _choirs)
              PickerItem(value: c.id, title: c.name, subtitle: c.parish),
          ],
          value: _subjectId,
          onChanged: (v) {
            setState(() => _subjectId = v);
            _load();
          },
        ),
    ];
  }

  List<Widget> _content(YearStatement s) {
    return [
      SkyCard(
        gradient: Sky.hero,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${context.tr('ysTitle')} ${s.year}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Sky.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.name,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Sky.ink,
              ),
            ),
            Text(
              [
                if (s.registration.isNotEmpty) s.registration,
                s.choir,
                if (s.parish.isNotEmpty) s.parish,
              ].where((x) => x.isNotEmpty).join(' · '),
              style: const TextStyle(color: Sky.mute),
            ),
            if (s.generatedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${context.tr('ysPrepared')} ${DateFormat('d MMM y').format(s.generatedAt!)}',
                  style: const TextStyle(fontSize: 11, color: Sky.mute),
                ),
              ),
          ],
        ),
      ),
      if (s.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Center(child: Text(context.tr('ysNothing'))),
        )
      else
        for (final section in yearStatementSections(s, context.tr))
          ReportSectionCard(section: section),
    ];
  }
}
