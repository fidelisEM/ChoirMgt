import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/arrears_model.dart';
import '../../models/models.dart';
import '../../services/arrears_service.dart';
import '../../services/sheet_export.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/arrears_sheet.dart';
import '../../utils/currency_utils.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import 'create_contribution_screen.dart' show scopeLevelLabel;

/// Who still owes, grouped by how late they are, for a choir or a wider unit.
/// A treasurer can tell everyone in a late group, in the app, how much they
/// owe. Someone told in the last 7 days is skipped, and people without an
/// account are counted rather than guessed at.
class ArrearsScreen extends StatefulWidget {
  const ArrearsScreen({
    super.key,
    required this.choir,
    required this.levels,
    this.initialLevel,
  });

  final ChoirModel choir;
  final List<String> levels;
  final String? initialLevel;

  @override
  State<ArrearsScreen> createState() => _ArrearsScreenState();
}

class _ArrearsScreenState extends State<ArrearsScreen> {
  final _service = ArrearsService();
  late String _level =
      widget.initialLevel != null && widget.levels.contains(widget.initialLevel)
      ? widget.initialLevel!
      : widget.levels.first;
  String _currency = CurrencyUtils.getDefaultCurrency();
  ArrearsReport? _report;
  ArrearsBucket _bucket = ArrearsBucket.d1to30;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _service.load(
      anchorChoir: widget.choir.id,
      level: _level,
      currency: _currency,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _report = result.report;
      _error = result.error;
    });
  }

  Future<void> _remind(ArrearsReport r) async {
    final group = r.totalFor(_bucket);
    final lines = r.inBucket(_bucket);
    final unreachable = lines.where((l) => !l.isChoir && !l.reachable).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.tr('arRemindTitle')),
        content: Text(
          '${context.tr('arBucket_${_bucket.code}')}: ${group.people} · ${formatMoney(group.amount, r.currency)}\n\n'
          '${context.tr('arRemindBody')}'
          '${unreachable > 0 ? '\n\n$unreachable ${context.tr('arNoAccount')}' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.tr('arSend')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _sending = true);
    final result = await _service.remind(
      anchorChoir: widget.choir.id,
      level: _level,
      currency: _currency,
      bucket: _bucket,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    final o = result.outcome;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: o == null ? AppColors.error : AppColors.success,
        content: Text(
          o == null
              ? (result.error ?? context.tr('rcFailed'))
              : '${context.tr('arSent')}: ${o.sent}'
                    '${o.skipped > 0 ? ' · ${context.tr('arSkipped')}: ${o.skipped}' : ''}'
                    '${o.unreachable > 0 ? ' · ${context.tr('arUnreachable')}: ${o.unreachable}' : ''}',
        ),
      ),
    );
  }

  Future<void> _export(ArrearsReport r, String kind) async {
    final title =
        '${context.tr('arrTitle')}: ${scopeLevelLabel(context, _level)}';
    final period = DateFormat('d MMM y').format(r.asOf);
    final saved = await saveSections(
      kind: kind,
      fileName:
          'arrears_${_level}_${DateFormat('yyyyMMdd').format(r.asOf)}_$_currency',
      title: title,
      subtitle: '${widget.choir.name} · $period · $_currency',
      period: period,
      currency: _currency,
      sections: arrearsSections(r, context.tr),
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

  Color _color(ArrearsBucket b) => switch (b) {
    ArrearsBucket.current => AppColors.success,
    ArrearsBucket.d1to30 => AppColors.warning,
    ArrearsBucket.d31to90 => const Color(0xFFEA580C),
    ArrearsBucket.d91plus => AppColors.error,
  };

  @override
  Widget build(BuildContext context) {
    final r = _report;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('arrTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        actions: [
          if (r != null)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              onSelected: (v) => _export(r, v),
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
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.levels.length > 1) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final l in widget.levels)
                      SkyChip(
                        label: scopeLevelLabel(context, l),
                        icon: Icons.account_tree_outlined,
                        selected: _level == l,
                        onTap: () {
                          setState(() => _level = l);
                          _load();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Text(
                    '${context.tr('payCurrencyLabel')}: ',
                    style: const TextStyle(color: Sky.mute),
                  ),
                  DropdownButton<String>(
                    value: _currency,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final c in CurrencyUtils.getSupportedCurrencies())
                        DropdownMenuItem(value: c, child: Text(c)),
                    ],
                    onChanged: (v) {
                      setState(() => _currency = v ?? _currency);
                      _load();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: CircularProgressIndicator(color: Sky.strong),
                  ),
                )
              else if (_error != null)
                SkyCard(accent: AppColors.error, child: Text(_error!))
              else if (r != null)
                ..._content(r),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _content(ArrearsReport r) {
    final lines = r.inBucket(_bucket);
    final group = r.totalFor(_bucket);
    return [
      SkyCard(
        gradient: Sky.hero,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkyStat(
              label: context.tr('arTotalOwed'),
              value: formatMoney(r.totalOwed, r.currency),
              color: r.totalOwed > 0 ? AppColors.error : AppColors.success,
              big: true,
            ),
            const SizedBox(height: 4),
            Text(
              '${r.totalPeople} ${context.tr('arPeople')}',
              style: const TextStyle(fontSize: 12, color: Sky.mute),
            ),
          ],
        ),
      ),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final b in ArrearsBucket.values)
            SizedBox(
              width: 150,
              child: SkyCard(
                margin: EdgeInsets.zero,
                accent: _color(b),
                onTap: () => setState(() => _bucket = b),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('arBucket_${b.code}'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _bucket == b
                            ? FontWeight.w900
                            : FontWeight.w600,
                        color: Sky.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${r.totalFor(b).people}',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: _color(b),
                      ),
                    ),
                    Text(
                      formatMoney(r.totalFor(b).amount, r.currency),
                      style: const TextStyle(fontSize: 11, color: Sky.mute),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: Text(
              '${context.tr('arBucket_${_bucket.code}')} · ${group.people}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Sky.ink,
              ),
            ),
          ),
          if (_bucket.isLate && group.people > 0)
            SkyButton(
              icon: Icons.notifications_active_outlined,
              label: context.tr('arRemind'),
              onPressed: _sending ? null : () => _remind(r),
            ),
        ],
      ),
      const SizedBox(height: 8),
      if (lines.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text(context.tr('arNobody'))),
        ),
      for (final l in lines)
        SkyCard(
          accent: _color(l.bucket),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(
                l.isChoir ? Icons.groups_2_outlined : Icons.person_outline,
                color: Sky.deep,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Sky.ink,
                      ),
                    ),
                    Text(
                      [
                        if (l.choir.isNotEmpty) l.choir,
                        if (l.daysLate > 0)
                          '${l.daysLate} ${context.tr('arDaysLate')}',
                        if (!l.isChoir && !l.reachable)
                          context.tr('arNoAccountShort'),
                      ].join(' · '),
                      style: const TextStyle(fontSize: 12, color: Sky.mute),
                    ),
                  ],
                ),
              ),
              Text(
                formatMoney(l.owed, r.currency),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: _color(l.bucket),
                ),
              ),
            ],
          ),
        ),
    ];
  }
}
