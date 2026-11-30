import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/contribution_model.dart';
import '../../models/models.dart';
import '../../services/contribution_service.dart';
import '../../services/export_service.dart';
import '../../services/member_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/currency_utils.dart';
import '../../utils/member_summaries.dart';
import '../../utils/opening_balance_import.dart';
import '../../utils/repertoire_tables.dart';
import '../../utils/spreadsheet_io.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// Brings in what members already owed when the choir started using the app,
/// from a spreadsheet, so arrears are right from the first day. The sheet is
/// matched to the choir's members (by registration number, then by an
/// unambiguous name), shown for checking, and then saved as ONE contribution
/// with an obligation for each member who owes. Nothing is guessed: rows that
/// cannot be matched are listed and left out.
class OpeningBalanceScreen extends StatefulWidget {
  const OpeningBalanceScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<OpeningBalanceScreen> createState() => _OpeningBalanceScreenState();
}

class _OpeningBalanceScreenState extends State<OpeningBalanceScreen> {
  final _title = TextEditingController(text: 'Opening balance');
  List<OpeningMember> _members = [];
  List<List<String>>? _rows;
  OpeningImport? _result;
  String _currency = CurrencyUtils.getDefaultCurrency();
  DateTime _asOf = DateTime.now();
  String _fileName = '';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    final rows = await MemberService().getChoirMembersWithUserInfo(
      widget.choir.id,
    );
    if (!mounted) return;
    setState(() {
      _members = [
        for (final m in rows)
          OpeningMember(
            id: m['id'] as String,
            name: '${(m['users'] as Map?)?['full_name'] ?? ''}',
            registration: '${m['registration_number'] ?? ''}',
          ),
      ];
      _loading = false;
    });
  }

  void _rematch() {
    final rows = _rows;
    setState(() {
      _result = rows == null
          ? null
          : parseOpeningRows(rows, _members, currency: _currency);
    });
  }

  Future<void> _template() async {
    final csv = buildCsv(openingTemplateRows(_members));
    final saved = await ExportService().saveBytes(
      Uint8List.fromList(utf8.encode(csv)),
      'opening_balances_template.csv',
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
        _rows = rows;
        _fileName = file.name;
        _error = null;
      });
      _rematch();
    } catch (_) {
      if (mounted) setState(() => _error = context.tr('olImportUnreadable'));
    }
  }

  Future<void> _save() async {
    final r = _result;
    if (r == null || r.lines.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.tr('obConfirmTitle')),
        content: Text(
          '${r.lines.length} ${context.tr('arPeople')} · ${formatMoney(r.total, _currency)}\n\n'
          '${context.tr('obConfirmBody')}'
          '${r.problems.isEmpty ? '' : '\n\n${r.problems.length} ${context.tr('obLeftOut')}'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.tr('save')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await ContributionService().create(
      anchorChoir: widget.choir.id,
      scopeLevel: 'choir',
      target: ContributionTarget.members,
      kind: ContributionKind.special,
      title: _title.text.trim().isEmpty
          ? 'Opening balance'
          : _title.text.trim(),
      description:
          'Imported from $_fileName. What members owed before ${DateFormat('d MMM y').format(_asOf)}.',
      dueDate: DateTime(_asOf.year, _asOf.month, _asOf.day),
      currency: _currency,
      amountById: r.amountByMember,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.success,
        content: Text(context.tr('obDone')),
      ),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('obTitle')),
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
                    context.tr('obHelp'),
                    style: const TextStyle(color: Sky.mute, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  SkySection(
                    number: 1,
                    title: context.tr('obStep1'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _title,
                          decoration: InputDecoration(
                            labelText: context.tr('scTitle'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text('${context.tr('payCurrencyLabel')}: '),
                            DropdownButton<String>(
                              value: _currency,
                              items: [
                                for (final c
                                    in CurrencyUtils.getSupportedCurrencies())
                                  DropdownMenuItem(value: c, child: Text(c)),
                              ],
                              onChanged: (v) {
                                setState(() => _currency = v ?? _currency);
                                _rematch();
                              },
                            ),
                          ],
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.event, size: 18),
                          label: Text(
                            '${context.tr('obAsOf')}: ${DateFormat('d MMM y').format(_asOf)}',
                          ),
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: _asOf,
                              firstDate: DateTime(2015),
                              lastDate: DateTime.now(),
                            );
                            if (d != null) setState(() => _asOf = d);
                          },
                        ),
                      ],
                    ),
                  ),
                  SkySection(
                    number: 2,
                    title: context.tr('obStep2'),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _members.isEmpty ? null : _template,
                          icon: const Icon(Icons.download, size: 18),
                          label: Text(context.tr('obTemplate')),
                        ),
                        SkyButton(
                          icon: Icons.upload_file,
                          label: _fileName.isEmpty
                              ? context.tr('obChoose')
                              : _fileName,
                          onPressed: _pick,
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
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  if (r != null) ...[
                    SkyCard(
                      gradient: Sky.hero,
                      padding: const EdgeInsets.all(16),
                      child: SkyStatRow(
                        stats: [
                          SkyStat(
                            label: context.tr('obWillImport'),
                            value: '${r.lines.length}',
                            color: AppColors.success,
                            big: true,
                          ),
                          SkyStat(
                            label: context.tr('amount'),
                            value: formatMoney(r.total, _currency),
                            big: true,
                          ),
                          SkyStat(
                            label: context.tr('obLeftOutLabel'),
                            value: '${r.problems.length}',
                            color: r.problems.isEmpty
                                ? Sky.ink
                                : AppColors.warning,
                            big: true,
                          ),
                        ],
                      ),
                    ),
                    if (r.problems.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 8),
                        child: Text(
                          context.tr('obProblems'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Sky.ink,
                          ),
                        ),
                      ),
                      for (final p in r.problems)
                        SkyCard(
                          accent: AppColors.warning,
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              Text(
                                '${context.tr('obRow')} ${p.line}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${p.text}\n${context.tr(p.reason)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 8),
                      child: Text(
                        context.tr('obPreview'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Sky.ink,
                        ),
                      ),
                    ),
                    for (final l in r.lines)
                      SkyCard(
                        accent: AppColors.success,
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.member.name.isEmpty
                                    ? l.member.registration
                                    : l.member.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              formatMoney(l.amount, _currency),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    SkyButton(
                      expand: true,
                      icon: Icons.check_circle_outline,
                      label: _saving
                          ? context.tr('exSaving')
                          : context.tr('obCreate'),
                      onPressed: _saving || r.lines.isEmpty ? null : _save,
                    ),
                    const SizedBox(height: 24),
                  ],
                ],
              ),
      ),
    );
  }
}
