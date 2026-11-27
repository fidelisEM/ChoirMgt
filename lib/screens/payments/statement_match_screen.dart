import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/payment_claim_model.dart';
import '../../services/claim_service.dart';
import '../../services/contribution_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../utils/repertoire_tables.dart';
import '../../utils/spreadsheet_io.dart';
import '../../utils/statement_match.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// Checks the payment reports waiting for the treasurer against a mobile money
/// or bank statement. A report whose reference, amount, currency and date all
/// agree with a money-in line can be confirmed in one tap; anything that does
/// not agree is shown for the treasurer to look at, and is never confirmed by
/// this screen. Lines in the statement that nobody reported are listed too.
class StatementMatchScreen extends StatefulWidget {
  const StatementMatchScreen({super.key});

  @override
  State<StatementMatchScreen> createState() => _StatementMatchScreenState();
}

class _StatementMatchScreenState extends State<StatementMatchScreen> {
  final _service = ClaimService();
  List<PaymentClaim> _claims = [];
  Map<String, String> _names = {};
  StatementParse? _statement;
  MatchResult? _result;
  final Set<String> _selected = {};
  String _fileName = '';
  bool _loading = true;
  bool _working = false;
  String? _error;
  String? _outcome;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final claims = await _service.waiting();
    final names = await ContributionService().userNames([
      for (final c in claims) c.userId,
    ]);
    if (!mounted) return;
    setState(() {
      _claims = claims;
      _names = names;
      _loading = false;
    });
    _rematch();
  }

  ClaimRef _ref(PaymentClaim c) => ClaimRef(
    id: c.id,
    name: _names[c.userId]?.isNotEmpty == true ? _names[c.userId]! : '',
    reference: c.reference,
    amount: c.amount,
    currency: c.currency,
    paidOn: c.paidOn,
  );

  void _rematch() {
    final s = _statement;
    if (s == null || !s.readable) {
      setState(() => _result = null);
      return;
    }
    final r = matchStatement(s.lines, [for (final c in _claims) _ref(c)]);
    setState(() {
      _result = r;
      _selected
        ..clear()
        ..addAll(r.safeMatches.map((m) => m.claim.id));
    });
  }

  Future<void> _pick() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'xlsx'],
      withData: true,
    );
    final file = picked?.files.firstOrNull;
    final bytes = file?.bytes;
    if (file == null || bytes == null) return;
    try {
      final rows = file.name.toLowerCase().endsWith('.xlsx')
          ? decodeXlsx(bytes)
          : parseCsv(utf8.decode(bytes, allowMalformed: true));
      setState(() {
        _statement = parseStatement(rows);
        _fileName = file.name;
        _error = null;
        _outcome = null;
      });
      _rematch();
    } catch (_) {
      if (mounted) setState(() => _error = context.tr('olImportUnreadable'));
    }
  }

  Future<void> _confirmSelected() async {
    final r = _result;
    if (r == null || _selected.isEmpty) return;
    final todo = [
      for (final m in r.safeMatches)
        if (_selected.contains(m.claim.id)) m,
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.tr('smConfirmTitle')),
        content: Text('${todo.length} ${context.tr('smConfirmBody')}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.tr('clConfirm')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() {
      _working = true;
      _error = null;
    });
    var done = 0;
    final failed = <String>[];
    for (final m in todo) {
      final error = await _service.decide(
        claimId: m.claim.id,
        confirm: true,
        amount: m.claim.amount,
        note:
            '${context.tr('smNote')} ${m.line.reference.isEmpty ? m.claim.reference : m.line.reference}',
      );
      if (error == null) {
        done++;
      } else {
        failed.add(
          '${m.claim.name.isEmpty ? m.claim.reference : m.claim.name}: $error',
        );
      }
    }
    if (!mounted) return;
    setState(() {
      _working = false;
      _outcome =
          '${context.tr('smDone')}: $done'
          '${failed.isEmpty ? '' : '\n${failed.join('\n')}'}';
    });
    await _load();
  }

  String _why(StatementMatch m) => switch (m.quality) {
    MatchQuality.amountDiffers =>
      '${context.tr('smAmountDiffers')}: ${formatMoney(m.line.amount, m.claim.currency)} / ${formatMoney(m.claim.amount, m.claim.currency)}',
    MatchQuality.currencyDiffers => context.tr('smCurrencyDiffers'),
    MatchQuality.dateFar => context.tr('smDateFar'),
    MatchQuality.agrees => '',
  };

  String _date(DateTime? d) => d == null ? '' : DateFormat('d MMM y').format(d);

  Widget _heading(String text, {Color? color}) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      text,
      style: TextStyle(fontWeight: FontWeight.w800, color: color ?? Sky.ink),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final s = _statement;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('smTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    context.tr('smHelp'),
                    style: const TextStyle(color: Sky.mute, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${_claims.length} ${context.tr('smWaiting')}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  SkyButton(
                    icon: Icons.upload_file,
                    label: _fileName.isEmpty
                        ? context.tr('smChoose')
                        : _fileName,
                    onPressed: _working ? null : _pick,
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  if (_outcome != null)
                    SkyCard(
                      accent: AppColors.success,
                      margin: const EdgeInsets.only(top: 10),
                      child: Text(_outcome!),
                    ),
                  if (s != null && !s.readable)
                    SkyCard(
                      accent: AppColors.warning,
                      margin: const EdgeInsets.only(top: 10),
                      child: Text(context.tr('smUnreadable')),
                    ),
                  if (s != null && s.readable && r != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        '${s.lines.length} ${context.tr('smLinesRead')} · ${s.skipped} ${context.tr('smSkipped')}',
                        style: const TextStyle(fontSize: 12, color: Sky.mute),
                      ),
                    ),
                    _heading(
                      '${context.tr('smReady')} (${r.safeMatches.length})',
                      color: AppColors.success,
                    ),
                    if (r.safeMatches.isEmpty)
                      Text(
                        context.tr('smNoneReady'),
                        style: const TextStyle(color: Sky.mute),
                      ),
                    for (final m in r.safeMatches)
                      SkyCard(
                        accent: AppColors.success,
                        padding: const EdgeInsets.all(10),
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: _selected.contains(m.claim.id),
                          onChanged: _working
                              ? null
                              : (v) => setState(() {
                                  if (v == true) {
                                    _selected.add(m.claim.id);
                                  } else {
                                    _selected.remove(m.claim.id);
                                  }
                                }),
                          title: Text(
                            '${m.claim.name.isEmpty ? m.claim.reference : m.claim.name} · ${formatMoney(m.claim.amount, m.claim.currency)}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${m.line.reference} · ${_date(m.line.date)} · ${m.line.details}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    if (r.safeMatches.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SkyButton(
                          expand: true,
                          icon: Icons.done_all,
                          label: _working
                              ? context.tr('exSaving')
                              : '${context.tr('smConfirmSelected')} (${_selected.length})',
                          onPressed: _working || _selected.isEmpty
                              ? null
                              : _confirmSelected,
                        ),
                      ),
                    if (r.matches.any((m) => !m.safe)) ...[
                      _heading(
                        context.tr('smCheck'),
                        color: const Color(0xFFB45309),
                      ),
                      for (final m in r.matches.where((m) => !m.safe))
                        SkyCard(
                          accent: AppColors.warning,
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${m.claim.name.isEmpty ? m.claim.reference : m.claim.name} · ${formatMoney(m.claim.amount, m.claim.currency)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                _why(m),
                                style: const TextStyle(
                                  color: Color(0xFFB45309),
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                '${m.line.reference} · ${_date(m.line.date)} · ${m.line.details}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Sky.mute,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    if (r.ambiguous.isNotEmpty) ...[
                      _heading(context.tr('smAmbiguous')),
                      for (final c in r.ambiguous)
                        SkyCard(
                          accent: AppColors.warning,
                          padding: const EdgeInsets.all(10),
                          child: Text(
                            '${c.name.isEmpty ? c.reference : c.name} · ${c.reference} · ${formatMoney(c.amount, c.currency)}',
                          ),
                        ),
                    ],
                    if (r.claimsWithoutLine.isNotEmpty) ...[
                      _heading(context.tr('smNotFound')),
                      for (final c in r.claimsWithoutLine)
                        SkyCard(
                          padding: const EdgeInsets.all(10),
                          child: Text(
                            '${c.name.isEmpty ? '' : '${c.name} · '}${c.reference.isEmpty ? context.tr('smNoReference') : c.reference} · ${formatMoney(c.amount, c.currency)}',
                          ),
                        ),
                    ],
                    if (r.linesWithoutClaim.isNotEmpty) ...[
                      _heading(context.tr('smUnreported')),
                      Text(
                        context.tr('smUnreportedHelp'),
                        style: const TextStyle(fontSize: 12, color: Sky.mute),
                      ),
                      const SizedBox(height: 6),
                      for (final l in r.linesWithoutClaim)
                        SkyCard(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${l.reference} · ${_date(l.date)}\n${l.details}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              Text(
                                l.amount.toStringAsFixed(
                                  l.amount == l.amount.roundToDouble() ? 0 : 2,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                  const SizedBox(height: 24),
                ],
              ),
      ),
    );
  }
}
