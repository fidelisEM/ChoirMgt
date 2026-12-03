import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_model.dart';
import '../../models/models.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/currency_utils.dart';
import '../../utils/member_role_labels.dart';
import '../../utils/row_search.dart';
import '../../utils/voice_part.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// Who within the chosen people the contribution is asked of.
enum _Audience { everyone, group, chosen }

/// The name shown for a collecting level.
String scopeLevelLabel(BuildContext context, String level) {
  switch (level) {
    case 'parish':
      return context.tr('ctLevelParish');
    case 'decania':
      return context.tr('ctLevelDecania');
    case 'diocese':
      return context.tr('ctLevelJimbo');
    case 'national':
      return context.tr('ctLevelTaifa');
    default:
      return context.tr('ctLevelChoir');
  }
}

/// One line of the list: a member or a choir that can be asked.
class _Row {
  _Row({
    required this.id,
    required this.title,
    required this.subtitle,
    this.role,
    this.voice,
  });

  final String id;
  final String title;
  final String subtitle;
  final String? role;
  final String? voice;
  bool included = false;
  bool edited = false;
  final TextEditingController amount = TextEditingController();
}

/// Creates a monthly or special contribution at the level the Treasurer
/// collects at, asked of individual members or (from the parish up) of whole
/// choirs. Returns true (via Get.back) when one was created.
class CreateContributionScreen extends StatefulWidget {
  const CreateContributionScreen({
    super.key,
    required this.choir,
    required this.levels,
    this.initialLevel,
  });

  /// The choir the Treasurer acts from.
  final ChoirModel choir;

  /// The levels they may collect at, narrowest first.
  final List<String> levels;
  final String? initialLevel;

  @override
  State<CreateContributionScreen> createState() =>
      _CreateContributionScreenState();
}

class _CreateContributionScreenState extends State<CreateContributionScreen> {
  final _service = ContributionService();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _defaultAmount = TextEditingController();
  final _search = TextEditingController();

  /// How many people are drawn at a time: drawing a whole unit makes every key
  /// press slow.
  static const _pageSize = 50;
  int _limit = _pageSize;
  String _query = '';
  Timer? _searchTimer;

  late String _level =
      widget.initialLevel != null && widget.levels.contains(widget.initialLevel)
      ? widget.initialLevel!
      : widget.levels.first;
  ContributionTarget _target = ContributionTarget.members;
  ContributionKind _kind = ContributionKind.monthly;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _due;
  String _currency = CurrencyUtils.getDefaultCurrency();
  _Audience _audience = _Audience.everyone;
  String? _group;

  List<_Row> _rows = [];

  /// The choirs the chosen level covers, shown so it is clear who is included.
  List<ScopeChoir> _unitChoirs = [];

  /// Choirs left out of the unit; only filled in for global admins.
  List<ScopeChoir> _excluded = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _choirsMode => _target == ContributionTarget.choirs;

  @override
  void initState() {
    super.initState();
    _due = DateTime(_month.year, _month.month + 1, 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRows());
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _title.dispose();
    _description.dispose();
    _defaultAmount.dispose();
    _search.dispose();
    for (final r in _rows) {
      r.amount.dispose();
    }
    super.dispose();
  }

  Future<void> _loadRows() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final old = _rows;
    final List<_Row> rows;
    final unitChoirs = await _service.scopeChoirs(widget.choir.id, _level);
    final excluded = _level == 'choir'
        ? const <ScopeChoir>[]
        : await _service.scopeExcluded(widget.choir.id, _level);
    final unitMembers = _choirsMode
        ? const <ScopeMember>[]
        : await _service.scopeMembers(widget.choir.id, _level);
    if (!mounted) return;
    if (_choirsMode) {
      final choirs = unitChoirs;
      rows = [
        for (final c in choirs)
          _Row(
            id: c.id,
            title: c.name,
            subtitle: [
              if (c.parish.isNotEmpty) c.parish,
              if (c.decania.isNotEmpty) c.decania,
              '${c.memberCount} ${context.tr('ctMembersShort')}',
            ].join(' · '),
          ),
      ];
    } else {
      final members = unitMembers;
      rows = [
        for (final m in members)
          _Row(
            id: m.id,
            title: m.name,
            subtitle: m.choirName,
            role: m.role,
            voice: m.voicePart,
          ),
      ];
    }
    setState(() {
      _unitChoirs = unitChoirs;
      _excluded = excluded;
      _rows = rows;
      _loading = false;
      _applyAudience();
    });
    for (final r in old) {
      r.amount.dispose();
    }
  }

  List<MapEntry<String, String>> get _groups {
    final voices = {
      for (final r in _rows)
        if (r.voice != null) r.voice!,
    };
    final roles = {
      for (final r in _rows)
        if (r.role != null) r.role!,
    };
    return [
      for (final v in voiceParts)
        if (voices.contains(v))
          MapEntry('voice:$v', voicePartLabel(context, v)),
      for (final r in MemberRole.values)
        if (roles.contains(r.name))
          MapEntry('role:${r.name}', memberRoleLabel(context, r)),
    ];
  }

  bool _inGroup(_Row r) {
    final g = _group;
    if (g == null) return false;
    return g.startsWith('voice:')
        ? r.voice == g.substring(6)
        : r.role == g.substring(5);
  }

  void _applyAudience() {
    for (final r in _rows) {
      r.included = switch (_audience) {
        _Audience.everyone => true,
        _Audience.group => _inGroup(r),
        _Audience.chosen => r.included,
      };
    }
    _fillAmounts();
  }

  /// Puts the default amount into every amount the person has not typed.
  void _fillAmounts() {
    final text = _defaultAmount.text.trim();
    for (final r in _rows) {
      if (!r.edited) r.amount.text = text;
    }
  }

  String _suggestedTitle() {
    if (_kind == ContributionKind.special) return '';
    return '${context.tr('ctMonthlyTitle')} ${DateFormat('MMMM y').format(_month)}';
  }

  Future<void> _pickMonth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _month,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: context.tr('ctPeriodLabel'),
    );
    if (picked == null) return;
    setState(() {
      _month = DateTime(picked.year, picked.month);
      _due = DateTime(picked.year, picked.month + 1, 0);
    });
  }

  Future<void> _pickDue() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _save() async {
    final title = _title.text.trim().isEmpty
        ? _suggestedTitle()
        : _title.text.trim();
    if (title.isEmpty) {
      return setState(() => _error = context.tr('ctEnterTitle'));
    }
    final chosen = _rows.where((r) => r.included).toList();
    if (chosen.isEmpty) {
      return setState(
        () => _error = context.tr(
          _choirsMode ? 'ctSelectOneChoir' : 'ctSelectOne',
        ),
      );
    }
    final amounts = <String, double>{};
    for (final r in chosen) {
      final v = double.tryParse(r.amount.text.trim().replaceAll(',', ''));
      if (v == null || v <= 0) {
        return setState(() => _error = context.tr('ctEnterAmounts'));
      }
      amounts[r.id] = v;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await _service.create(
      anchorChoir: widget.choir.id,
      scopeLevel: _level,
      target: _target,
      kind: _kind,
      title: title,
      description: _description.text.trim(),
      period: _kind == ContributionKind.monthly ? _month : null,
      dueDate: _due,
      currency: _currency,
      defaultAmount: double.tryParse(_defaultAmount.text.trim()),
      amountById: amounts,
    );
    if (!mounted) return;
    if (error == null) {
      Get.back(result: true);
      Get.snackbar(
        context.tr('choirSuccessTitle'),
        context.tr('ctCreated'),
        backgroundColor: AppColors.success,
        colorText: Colors.white,
      );
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  /// A place name for the list of left-out choirs; empty ones are marked.
  String _part(String v) => v.trim().isEmpty ? '(-)' : v;

  /// Says which unit this level covers and which choirs are in it; warns when
  /// only the Treasurer's own choir matches, which usually means the other
  /// choirs spell their parish, diocese or country differently.
  Widget _unitCard() {
    final c = widget.choir;
    final value = switch (_level) {
      'parish' => c.parish,
      'decania' => c.decania,
      'diocese' => c.diocese,
      _ => c.country,
    };
    final alone = !_loading && _unitChoirs.length <= 1;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (alone ? AppColors.warning : Sky.strong).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: (alone ? AppColors.warning : Sky.strong).withValues(
            alpha: 0.3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${scopeLevelLabel(context, _level)}: ${(value ?? '').isEmpty ? '-' : value}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          if (_loading)
            Text(context.tr('ctLoadingUnit'))
          else ...[
            Text(
              '${_unitChoirs.length} ${context.tr('ctChoirsShort')}: ${_unitChoirs.map((e) => e.name).join(', ')}',
              style: const TextStyle(fontSize: 12),
            ),
            if (_excluded.isNotEmpty)
              Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.zero,
                  title: Text(
                    '${_excluded.length} ${context.tr('ctChoirsNotIncluded')}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  children: [
                    for (final e in _excluded)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '${e.name}: ${_part(e.country)} / ${_part(e.diocese)} / ${_part(e.decania)} / ${_part(e.parish)}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    Text(
                      context.tr('ctExcludedLegend'),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.gray600,
                      ),
                    ),
                  ],
                ),
              ),
            if (alone)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  context.tr('ctOnlyYourChoir'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _choiceTile({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: selected ? Sky.tint : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? Sky.strong : Sky.line,
              width: selected ? 2 : 1,
            ),
            boxShadow: selected ? Sky.shadow : null,
          ),
          child: Column(
            children: [
              Icon(icon, size: 28, color: selected ? Sky.deep : Sky.mute),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? Sky.ink : Sky.mute,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM y');
    final found = searchRows<_Row>(
      _rows,
      _query,
      (r) => [r.title, r.subtitle],
      limit: _limit,
    );
    final shown = found.shown;
    final includedCount = _rows.where((r) => r.included).length;
    var step = 0;

    final field = InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Sky.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Sky.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Sky.strong, width: 2),
      ),
    );

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(
          context,
        ).colorScheme.copyWith(primary: Sky.strong, secondary: Sky.main),
        inputDecorationTheme: field,
        checkboxTheme: CheckboxThemeData(
          fillColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Sky.strong : null,
          ),
        ),
      ),
      child: Scaffold(
        backgroundColor: Sky.bg,
        appBar: AppBar(
          title: Text(context.tr('ctNewContribution')),
          backgroundColor: Sky.strong,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: PageColumn(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.levels.length > 1)
                SkySection(
                  number: ++step,
                  title: context.tr('ctCollectAt'),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final l in widget.levels)
                        SkyChip(
                          label: scopeLevelLabel(context, l),
                          icon: Icons.account_tree_outlined,
                          selected: _level == l,
                          onTap: () => setState(() {
                            _level = l;
                            if (l == 'choir') {
                              _target = ContributionTarget.members;
                            }
                            _audience = _Audience.everyone;
                            _loadRows();
                          }),
                        ),
                    ],
                  ),
                ),
              if (_level != 'choir')
                SkySection(
                  number: ++step,
                  title: context.tr('ctCollectFrom'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _unitCard(),
                      Row(
                        children: [
                          _choiceTile(
                            icon: Icons.groups,
                            label: context.tr('ctFromChoirs'),
                            selected: _choirsMode,
                            onTap: () => setState(() {
                              _target = ContributionTarget.choirs;
                              _audience = _Audience.everyone;
                              _loadRows();
                            }),
                          ),
                          const SizedBox(width: 12),
                          _choiceTile(
                            icon: Icons.person,
                            label: context.tr('ctFromMembers'),
                            selected: !_choirsMode,
                            onTap: () => setState(() {
                              _target = ContributionTarget.members;
                              _audience = _Audience.everyone;
                              _loadRows();
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.tr('ctSeparateNote'),
                        style: const TextStyle(fontSize: 12, color: Sky.mute),
                      ),
                    ],
                  ),
                ),
              SkySection(
                number: ++step,
                title: context.tr('ctDetails'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkyToggle<ContributionKind>(
                      options: [
                        SkyOption(
                          ContributionKind.monthly,
                          context.tr('ctMonthly'),
                          Icons.calendar_month,
                        ),
                        SkyOption(
                          ContributionKind.special,
                          context.tr('ctSpecial'),
                          Icons.volunteer_activism,
                        ),
                      ],
                      value: _kind,
                      onChanged: (k) => setState(() => _kind = k),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _title,
                      decoration: InputDecoration(
                        labelText: context.tr('ctTitleLabel'),
                        hintText: _suggestedTitle(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _description,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: context.tr('description'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (_kind == ContributionKind.monthly)
                          SkyChip(
                            label:
                                '${context.tr('ctPeriodLabel')}: ${DateFormat('MMMM y').format(_month)}',
                            icon: Icons.calendar_month,
                            selected: false,
                            onTap: _pickMonth,
                          ),
                        SkyChip(
                          label:
                              '${context.tr('ctDueDateLabel')}: ${_due == null ? '-' : fmt.format(_due!)}',
                          icon: Icons.event,
                          selected: false,
                          onTap: _pickDue,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _defaultAmount,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: InputDecoration(
                              labelText: context.tr(
                                _choirsMode
                                    ? 'ctDefaultAmountChoir'
                                    : 'ctDefaultAmount',
                              ),
                            ),
                            onChanged: (_) => setState(_fillAmounts),
                          ),
                        ),
                        const SizedBox(width: 12),
                        DropdownButton<String>(
                          value: _currency,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final c in CurrencyUtils.currencies.keys)
                              DropdownMenuItem(value: c, child: Text(c)),
                          ],
                          onChanged: (c) =>
                              setState(() => _currency = c ?? _currency),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SkySection(
                number: ++step,
                title: context.tr(_choirsMode ? 'ctWhichChoirs' : 'ctWho'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkyToggle<_Audience>(
                      options: [
                        SkyOption(
                          _Audience.everyone,
                          context.tr(
                            _choirsMode ? 'ctAllChoirs' : 'ctAllMembers',
                          ),
                        ),
                        if (_groups.isNotEmpty)
                          SkyOption(_Audience.group, context.tr('ctGroup')),
                        SkyOption(
                          _Audience.chosen,
                          context.tr(
                            _choirsMode ? 'ctChosenChoirs' : 'ctChosenMembers',
                          ),
                        ),
                      ],
                      value: _audience,
                      onChanged: (a) => setState(() {
                        _audience = a;
                        if (_audience == _Audience.chosen) {
                          for (final r in _rows) {
                            r.included = false;
                          }
                        }
                        _applyAudience();
                      }),
                    ),
                    if (_audience == _Audience.group && _groups.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: _group,
                        hint: Text(context.tr('ctChooseGroup')),
                        items: [
                          for (final g in _groups)
                            DropdownMenuItem(
                              value: g.key,
                              child: Text(g.value),
                            ),
                        ],
                        onChanged: (g) => setState(() {
                          _group = g;
                          _applyAudience();
                        }),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (_rows.length > 8)
                      TextField(
                        controller: _search,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: context.tr('ctSearchHint'),
                          isDense: true,
                        ),
                        // Wait until typing pauses, then search once.
                        onChanged: (text) {
                          _searchTimer?.cancel();
                          _searchTimer = Timer(
                            const Duration(milliseconds: 250),
                            () {
                              if (!mounted) return;
                              setState(() {
                                _query = text;
                                _limit = _pageSize;
                              });
                            },
                          );
                        },
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 150),
                            child: Text(
                              '$includedCount ${context.tr(_choirsMode ? 'ctChoirsIncluded' : 'ctMembersIncluded')}',
                              key: ValueKey(includedCount),
                              style: const TextStyle(
                                color: Sky.deep,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            for (final r in found.matches) {
                              r.included = true;
                            }
                            _audience = _Audience.chosen;
                          }),
                          child: Text(context.tr('msgSelectAll')),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            for (final r in found.matches) {
                              r.included = false;
                            }
                            _audience = _Audience.chosen;
                          }),
                          child: Text(context.tr('msgClearAll')),
                        ),
                      ],
                    ),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: CircularProgressIndicator(color: Sky.strong),
                        ),
                      )
                    else if (_rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(context.tr('ctNobodyInScope')),
                      )
                    else
                      for (final r in shown)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                          decoration: BoxDecoration(
                            color: r.included ? Sky.tint : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: r.included ? Sky.soft : Sky.line,
                            ),
                          ),
                          child: Row(
                            children: [
                              Checkbox(
                                value: r.included,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                onChanged: (v) => setState(() {
                                  r.included = v ?? false;
                                  _audience = _Audience.chosen;
                                }),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.title,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: Sky.ink,
                                      ),
                                    ),
                                    if (r.subtitle.isNotEmpty)
                                      Text(
                                        r.subtitle,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Sky.mute,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 112,
                                child: TextField(
                                  controller: r.amount,
                                  enabled: r.included,
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.right,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    suffixText: '',
                                  ),
                                  onChanged: (_) => r.edited = true,
                                ),
                              ),
                            ],
                          ),
                        ),
                    if (found.remaining > 0)
                      TextButton(
                        onPressed: () => setState(() => _limit += _pageSize),
                        child: Text(
                          '${context.tr('ctShowMore')} (${found.remaining})',
                        ),
                      ),
                  ],
                ),
              ),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
              SkyButton(
                expand: true,
                icon: Icons.check_circle_outline,
                label: context.tr('ctCreate'),
                onPressed: _saving || _loading ? null : _save,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
