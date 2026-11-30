import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_schedule_model.dart';
import '../../models/models.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/currency_utils.dart';
import '../../utils/member_summaries.dart';
import '../../utils/schedule_rules.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// Monthly contributions that create themselves: set the title, the amount each
/// member pays and the due day once, and each month's contribution appears,
/// with an obligation for every active member. Stopping a schedule never
/// touches the contributions already made.
class SchedulesScreen extends StatefulWidget {
  const SchedulesScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<SchedulesScreen> createState() => _SchedulesScreenState();
}

class _SchedulesScreenState extends State<SchedulesScreen> {
  final _service = ContributionService();
  List<ContributionSchedule> _schedules = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _service.schedules(widget.choir.id);
    if (!mounted) return;
    setState(() {
      _schedules = list;
      _loading = false;
    });
  }

  void _say(String? error, String okKey) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error == null ? AppColors.success : AppColors.error,
        content: Text(error ?? context.tr(okKey)),
      ),
    );
  }

  Future<void> _toggle(ContributionSchedule s, bool on) async {
    final error = await _service.setScheduleActive(s.id, on);
    if (!mounted) return;
    _say(error, on ? 'scResumed' : 'scStopped');
    await _load();
  }

  Future<void> _new() async {
    final title = TextEditingController(text: 'Monthly dues {month} {year}');
    final amount = TextEditingController();
    var currency = CurrencyUtils.getDefaultCurrency();
    var dueDay = 5;
    var start = DateTime.now();
    String? problem;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) {
          final preview = scheduleTitle(
            title.text.isEmpty ? '…' : title.text,
            monthStart(start),
          );
          return AlertDialog(
            title: Text(context.tr('scNew')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('scHelp'),
                    style: const TextStyle(fontSize: 12, color: Sky.mute),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: title,
                    onChanged: (_) => setLocal(() {}),
                    decoration: InputDecoration(
                      labelText: context.tr('scTitle'),
                      helperText: '${context.tr('scExample')}: $preview',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: amount,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d*$'),
                            ),
                          ],
                          decoration: InputDecoration(
                            labelText: context.tr('scAmount'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: currency,
                        items: [
                          for (final c
                              in CurrencyUtils.getSupportedCurrencies())
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (v) =>
                            setLocal(() => currency = v ?? currency),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text('${context.tr('scDueDay')}: '),
                      DropdownButton<int>(
                        value: dueDay,
                        items: [
                          for (var d = 1; d <= 28; d++)
                            DropdownMenuItem(value: d, child: Text('$d')),
                        ],
                        onChanged: (v) => setLocal(() => dueDay = v ?? dueDay),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(
                      '${context.tr('scFirstMonth')}: ${DateFormat('MMMM y').format(start)}',
                    ),
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: start,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (d != null) setLocal(() => start = d);
                    },
                  ),
                  if (problem != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        problem!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(context.tr('cancel')),
              ),
              ElevatedButton(
                onPressed: () {
                  final v = double.tryParse(amount.text.trim());
                  if (title.text.trim().isEmpty) {
                    setLocal(() => problem = context.tr('scErrTitle'));
                  } else if (v == null || v <= 0) {
                    setLocal(() => problem = context.tr('clErrAmount'));
                  } else {
                    Navigator.pop(dialog, true);
                  }
                },
                child: Text(context.tr('save')),
              ),
            ],
          );
        },
      ),
    );
    final name = title.text.trim();
    final value = double.tryParse(amount.text.trim());
    title.dispose();
    amount.dispose();
    if (ok != true || value == null || !mounted) return;
    final error = await _service.saveSchedule(
      choirId: widget.choir.id,
      title: name,
      amount: value,
      currency: currency,
      dueDay: dueDay,
      start: start,
    );
    if (!mounted) return;
    if (error == null) await _service.runSchedules(widget.choir.id);
    if (!mounted) return;
    _say(error, 'scSaved');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('scTitleScreen')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        onPressed: _new,
        icon: const Icon(Icons.add),
        label: Text(context.tr('scNew')),
      ),
      body: PageColumn(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  children: [
                    if (_schedules.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(
                          child: Text(
                            context.tr('scNone'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    for (final s in _schedules)
                      SkyCard(
                        accent: s.active ? AppColors.success : Sky.mute,
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Sky.ink,
                                    ),
                                  ),
                                  Text(
                                    '${formatMoney(s.amount, s.currency)} · ${context.tr('scDueDay')} ${s.dueDay}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Sky.mute,
                                    ),
                                  ),
                                  Text(
                                    s.lastPeriod == null
                                        ? '${context.tr('scStarts')} ${DateFormat('MMMM y').format(s.startMonth)}'
                                        : '${context.tr('scLast')}: ${DateFormat('MMMM y').format(s.lastPeriod!)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Sky.mute,
                                    ),
                                  ),
                                  if (s.active)
                                    Text(
                                      periodsDue(
                                            start: s.startMonth,
                                            lastPeriod: s.lastPeriod,
                                            today: now,
                                          ).isEmpty
                                          ? context.tr('scUpToDate')
                                          : context.tr('scWillCreate'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Sky.deep,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Switch(
                              value: s.active,
                              onChanged: (v) => _toggle(s, v),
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
}
