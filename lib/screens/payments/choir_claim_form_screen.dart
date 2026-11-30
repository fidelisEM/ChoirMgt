import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../models/contribution_model.dart';
import '../../services/claim_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/claim_rules.dart';
import '../../utils/currency_utils.dart';
import '../../utils/member_summaries.dart';
import '../../utils/receipt_image.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// A choir's payments manager tells the unit that asked for a contribution
/// that the choir paid it. Nothing is counted until the unit's treasurer
/// checks and confirms. Returns true when a report was sent.
class ChoirClaimFormScreen extends StatefulWidget {
  const ChoirClaimFormScreen({super.key, required this.balance});

  final ChoirContributionBalance balance;

  @override
  State<ChoirClaimFormScreen> createState() => _ChoirClaimFormScreenState();
}

class _ChoirClaimFormScreenState extends State<ChoirClaimFormScreen> {
  final _service = ClaimService();
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();
  final String _requestId = const Uuid().v4();

  late String _currency = widget.balance.currency;
  String _method = 'bankTransfer';
  DateTime _paidOn = DateTime.now();
  Uint8List? _proof;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount.text = widget.balance.outstanding.round().toString();
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickProof() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
      withData: true,
    );
    final bytes = picked?.files.firstOrNull?.bytes;
    if (bytes == null) return;
    final small = await shrinkToPng(bytes, maxSide: 1200);
    if (!mounted) return;
    setState(() {
      _proof = small;
      _error = small == null ? context.tr('rsBadPicture') : null;
    });
  }

  Future<void> _send() async {
    final amount = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    final problem = claimProblem(
      amount: amount,
      paidOn: _paidOn,
      method: _method,
      now: DateTime.now(),
    );
    if (problem != null) {
      setState(() => _error = context.tr(problem));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    String? path;
    var proofFailed = false;
    if (_proof != null) {
      path = await _service.uploadProof(
        choirId: widget.balance.choirId,
        requestId: _requestId,
        bytes: _proof!,
      );
      proofFailed = path == null;
    }
    final error = await _service.submitChoir(
      assignmentId: widget.balance.assignmentId,
      amount: amount!,
      currency: _currency,
      method: _method,
      reference: _reference.text.trim(),
      paidOn: _paidOn,
      note: _note.text.trim(),
      proofPath: path,
      requestId: _requestId,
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
        backgroundColor: proofFailed ? AppColors.warning : AppColors.success,
        content: Text(
          proofFailed ? context.tr('clSentNoPicture') : context.tr('ccSent'),
        ),
      ),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.balance;
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('ccReport')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SkyCard(
              gradient: Sky.hero,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    b.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Sky.ink,
                    ),
                  ),
                  Text(
                    '${b.choirName} · ${context.tr('ctOutstanding')}: ${formatMoney(b.outstanding, b.currency)}',
                    style: const TextStyle(color: Sky.mute, fontSize: 12),
                  ),
                ],
              ),
            ),
            Text(
              context.tr('ccHelp'),
              style: const TextStyle(color: Sky.mute, fontSize: 12),
            ),
            const SizedBox(height: 12),
            SkySection(
              number: 1,
              title: context.tr('clWhatPaid'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _amount,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d*$'),
                            ),
                          ],
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            labelText: context.tr('amount'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 110,
                        child: DropdownButtonFormField<String>(
                          initialValue: _currency,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: context.tr('payCurrencyLabel'),
                            border: const OutlineInputBorder(),
                          ),
                          items: [
                            for (final c
                                in CurrencyUtils.getSupportedCurrencies())
                              DropdownMenuItem(value: c, child: Text(c)),
                          ],
                          onChanged: (v) =>
                              setState(() => _currency = v ?? _currency),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in [
                        'bankTransfer',
                        'mobilePayment',
                        'cash',
                        'other',
                      ])
                        SkyChip(
                          label: context.tr('ctMethod_$m'),
                          selected: _method == m,
                          onTap: () => setState(() => _method = m),
                        ),
                      SkyChip(
                        label: DateFormat('d MMM y').format(_paidOn),
                        icon: Icons.event,
                        selected: false,
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _paidOn,
                            firstDate: DateTime.now().subtract(
                              const Duration(days: 365),
                            ),
                            lastDate: DateTime.now(),
                          );
                          if (d != null) setState(() => _paidOn = d);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SkySection(
              number: 2,
              title: context.tr('clProof'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _reference,
                    decoration: InputDecoration(
                      labelText: context.tr('clReference'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _note,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: context.tr('clNote'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_proof != null)
                    Container(
                      height: 120,
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Sky.line),
                      ),
                      child: Image.memory(_proof!, fit: BoxFit.contain),
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickProof,
                        icon: const Icon(Icons.image_outlined, size: 18),
                        label: Text(context.tr('clAttach')),
                      ),
                      if (_proof != null)
                        TextButton(
                          onPressed: () => setState(() => _proof = null),
                          child: Text(context.tr('exRemoveFile')),
                        ),
                    ],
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
            SkyButton(
              expand: true,
              icon: Icons.send_outlined,
              label: _saving ? context.tr('exSaving') : context.tr('clSend'),
              onPressed: _saving ? null : _send,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
