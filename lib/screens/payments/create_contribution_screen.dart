import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_model.dart';
import '../../models/models.dart';
import '../../services/contribution_service.dart';
import '../../services/member_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/currency_utils.dart';
import '../../utils/member_role_labels.dart';
import '../../utils/voice_part.dart';
import '../../widgets/page_column.dart';

/// Who a contribution is asked of.
enum _Audience { everyone, group, chosen }

class _Person {
  _Person({
    required this.id,
    required this.name,
    required this.reg,
    required this.role,
    required this.voice,
  });

  final String id;
  final String name;
  final String reg;
  final String role;
  final String? voice;
  bool included = false;
  bool edited = false;
  final TextEditingController amount = TextEditingController();
}

/// Creates a monthly or special contribution and says who owes how much.
/// Returns true (via Get.back) when one was created.
class CreateContributionScreen extends StatefulWidget {
  const CreateContributionScreen({super.key, required this.choir});
  final ChoirModel choir;

  @override
  State<CreateContributionScreen> createState() =>
      _CreateContributionScreenState();
}

class _CreateContributionScreenState extends State<CreateContributionScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _defaultAmount = TextEditingController();

  ContributionKind _kind = ContributionKind.monthly;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _due;
  String _currency = CurrencyUtils.getDefaultCurrency();
  _Audience _audience = _Audience.everyone;
  String? _group;

  final List<_Person> _people = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _due = DateTime(_month.year, _month.month + 1, 0);
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _defaultAmount.dispose();
    for (final p in _people) {
      p.amount.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await MemberService().getChoirMembersWithUserInfo(
      widget.choir.id,
    );
    for (final r in rows) {
      if ((r['status'] ?? 'active') != 'active') continue;
      final users = r['users'] as Map?;
      _people.add(
        _Person(
          id: r['id'] as String,
          name: '${users?['full_name'] ?? r['registration_number'] ?? ''}',
          reg: '${r['registration_number'] ?? ''}',
          role: '${r['role'] ?? 'choir'}',
          voice: voicePartFromMetadata(r['metadata']),
        ),
      );
    }
    _people.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _applyAudience();
    });
  }

  /// The groups a contribution can be asked of: each voice part and each role
  /// that at least one member has.
  List<MapEntry<String, String>> get _groups {
    final voices = {
      for (final p in _people)
        if (p.voice != null) p.voice!,
    };
    final roles = {for (final p in _people) p.role};
    return [
      for (final v in voiceParts)
        if (voices.contains(v))
          MapEntry('voice:$v', voicePartLabel(context, v)),
      for (final r in MemberRole.values)
        if (roles.contains(r.name))
          MapEntry('role:${r.name}', memberRoleLabel(context, r)),
    ];
  }

  bool _inGroup(_Person p) {
    final g = _group;
    if (g == null) return false;
    return g.startsWith('voice:')
        ? p.voice == g.substring(6)
        : p.role == g.substring(5);
  }

  void _applyAudience() {
    for (final p in _people) {
      p.included = switch (_audience) {
        _Audience.everyone => true,
        _Audience.group => _inGroup(p),
        _Audience.chosen => p.included,
      };
    }
    _fillAmounts();
  }

  /// Puts the default amount into every amount the person has not typed.
  void _fillAmounts() {
    final text = _defaultAmount.text.trim();
    for (final p in _people) {
      if (!p.edited) p.amount.text = text;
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
    final chosen = _people.where((p) => p.included).toList();
    if (chosen.isEmpty) {
      return setState(() => _error = context.tr('ctSelectOne'));
    }
    final amounts = <String, double>{};
    for (final p in chosen) {
      final v = double.tryParse(p.amount.text.trim().replaceAll(',', ''));
      if (v == null || v <= 0) {
        return setState(() => _error = context.tr('ctEnterAmounts'));
      }
      amounts[p.id] = v;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await ContributionService().create(
      choirId: widget.choir.id,
      kind: _kind,
      title: title,
      description: _description.text.trim(),
      period: _kind == ContributionKind.monthly ? _month : null,
      dueDate: _due,
      currency: _currency,
      defaultAmount: double.tryParse(_defaultAmount.text.trim()),
      amountByMember: amounts,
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

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM y');
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('ctNewContribution')),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SegmentedButton<ContributionKind>(
                    segments: [
                      ButtonSegment(
                        value: ContributionKind.monthly,
                        label: Text(context.tr('ctMonthly')),
                        icon: const Icon(Icons.calendar_month),
                      ),
                      ButtonSegment(
                        value: ContributionKind.special,
                        label: Text(context.tr('ctSpecial')),
                        icon: const Icon(Icons.volunteer_activism),
                      ),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (s) => setState(() => _kind = s.first),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _title,
                    decoration: InputDecoration(
                      labelText: context.tr('ctTitleLabel'),
                      hintText: _suggestedTitle(),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _description,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: context.tr('description'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      if (_kind == ContributionKind.monthly)
                        OutlinedButton.icon(
                          onPressed: _pickMonth,
                          icon: const Icon(Icons.calendar_month),
                          label: Text(
                            '${context.tr('ctPeriodLabel')}: ${DateFormat('MMMM y').format(_month)}',
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: _pickDue,
                        icon: const Icon(Icons.event),
                        label: Text(
                          '${context.tr('ctDueDateLabel')}: ${_due == null ? '-' : fmt.format(_due!)}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _defaultAmount,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: context.tr('ctDefaultAmount'),
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(_fillAmounts),
                        ),
                      ),
                      const SizedBox(width: 12),
                      DropdownButton<String>(
                        value: _currency,
                        items: [
                          for (final c in CurrencyUtils.currencies.keys)
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (c) =>
                            setState(() => _currency = c ?? _currency),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    context.tr('ctWho'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<_Audience>(
                    segments: [
                      ButtonSegment(
                        value: _Audience.everyone,
                        label: Text(context.tr('ctAllMembers')),
                      ),
                      ButtonSegment(
                        value: _Audience.group,
                        label: Text(context.tr('ctGroup')),
                      ),
                      ButtonSegment(
                        value: _Audience.chosen,
                        label: Text(context.tr('ctChosenMembers')),
                      ),
                    ],
                    selected: {_audience},
                    onSelectionChanged: (s) => setState(() {
                      _audience = s.first;
                      if (_audience == _Audience.chosen) {
                        for (final p in _people) {
                          p.included = false;
                        }
                      }
                      _applyAudience();
                    }),
                  ),
                  if (_audience == _Audience.group) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _group,
                      hint: Text(context.tr('ctChooseGroup')),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final g in _groups)
                          DropdownMenuItem(value: g.key, child: Text(g.value)),
                      ],
                      onChanged: (g) => setState(() {
                        _group = g;
                        _applyAudience();
                      }),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    '${_people.where((p) => p.included).length} ${context.tr('ctMembersIncluded')}',
                    style: const TextStyle(color: AppColors.gray600),
                  ),
                  const SizedBox(height: 4),
                  for (final p in _people)
                    Row(
                      children: [
                        Checkbox(
                          value: p.included,
                          onChanged: (v) => setState(() {
                            p.included = v ?? false;
                            if (_audience != _Audience.chosen) {
                              _audience = _Audience.chosen;
                            }
                          }),
                        ),
                        Expanded(
                          child: Text(
                            p.name.isEmpty ? p.reg : p.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: p.amount,
                            enabled: p.included,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => p.edited = true,
                          ),
                        ),
                      ],
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.check),
                    label: Text(context.tr('ctCreate')),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
