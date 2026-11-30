import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../models/finance_model.dart';
import '../../models/models.dart';
import '../../services/finance_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/currency_utils.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// Records money the choir spent: what for, to whom, how much and how it was
/// paid, with a photo or PDF of the receipt if there is one. Returns true when
/// an expense was saved. The same form cannot record it twice, and a day that
/// has been closed cannot be added to.
class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({
    super.key,
    required this.choir,
    required this.currency,
    this.level = 'choir',
  });

  final ChoirModel choir;
  final String currency;

  /// 'choir' for the choir's own book, or the wider unit whose book it is.
  final String level;

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _service = FinanceService();
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _payee = TextEditingController();
  final _description = TextEditingController();
  final _reference = TextEditingController();

  /// One id per form, so a second tap or a retry cannot record it twice.
  final String _requestId = const Uuid().v4();

  late String _currency = widget.currency;
  String _category = 'supplies';
  String _method = 'cash';
  DateTime _date = DateTime.now();
  PlatformFile? _file;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _payee.dispose();
    _description.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 3)),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
      withData: true,
    );
    final f = picked?.files.firstOrNull;
    if (f != null && f.bytes != null) setState(() => _file = f);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final amount = double.parse(_amount.text.trim());

    String? path;
    var attachmentFailed = false;
    final f = _file;
    if (f != null && f.bytes != null) {
      path = await _service.uploadAttachment(
        choirId: widget.choir.id,
        requestId: _requestId,
        bytes: f.bytes!,
        extension: (f.extension ?? 'jpg').toLowerCase(),
      );
      attachmentFailed = path == null;
    }

    final error = await _service.recordExpense(
      choirId: widget.choir.id,
      date: _date,
      amount: amount,
      currency: _currency,
      category: _category,
      payee: _payee.text.trim(),
      description: _description.text.trim(),
      method: _method,
      reference: _reference.text.trim().isEmpty ? null : _reference.text.trim(),
      attachmentPath: path,
      requestId: _requestId,
      level: widget.level,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    Get.back(result: true);
    Get.snackbar(
      context.tr('choirSuccessTitle'),
      attachmentFailed ? context.tr('exSavedNoFile') : context.tr('exSaved'),
      backgroundColor: attachmentFailed ? AppColors.warning : AppColors.success,
      colorText: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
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
      data: Theme.of(context).copyWith(inputDecorationTheme: field),
      child: Scaffold(
        backgroundColor: Sky.bg,
        appBar: AppBar(
          title: Text(context.tr('exNew')),
          backgroundColor: Sky.strong,
          foregroundColor: Colors.white,
        ),
        body: PageColumn(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SkySection(
                  number: 1,
                  title: context.tr('exWhat'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in expenseCategories)
                            SkyChip(
                              label: context.tr('exCat_$c'),
                              selected: _category == c,
                              onTap: () => setState(() => _category = c),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _payee,
                        decoration: InputDecoration(
                          labelText: context.tr('exPayee'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _description,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: context.tr('description'),
                        ),
                        validator: (v) =>
                            (v ?? '').trim().isEmpty &&
                                _payee.text.trim().isEmpty
                            ? context.tr('exNeedsPayeeOrDescription')
                            : null,
                      ),
                    ],
                  ),
                ),
                SkySection(
                  number: 2,
                  title: context.tr('exHowMuch'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _amount,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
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
                              ),
                              validator: (v) {
                                final n = double.tryParse((v ?? '').trim());
                                return n == null || n <= 0
                                    ? context.tr('payErrAmountInvalid')
                                    : null;
                              },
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
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final m in [
                            'cash',
                            'bankTransfer',
                            'mobilePayment',
                            'other',
                          ])
                            SkyChip(
                              label: context.tr('ctMethod_$m'),
                              selected: _method == m,
                              onTap: () => setState(() => _method = m),
                            ),
                          SkyChip(
                            label: DateFormat('d MMM y').format(_date),
                            icon: Icons.event,
                            selected: false,
                            onTap: _pickDate,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SkySection(
                  number: 3,
                  title: context.tr('exProof'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: _reference,
                        decoration: InputDecoration(
                          labelText: context.tr('ctReference'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _pickFile,
                        icon: const Icon(Icons.attach_file),
                        label: Text(
                          _file == null ? context.tr('exAttach') : _file!.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_file != null)
                        TextButton(
                          onPressed: () => setState(() => _file = null),
                          child: Text(context.tr('exRemoveFile')),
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
                  icon: Icons.check_circle_outline,
                  label: _saving
                      ? context.tr('exSaving')
                      : context.tr('exSave'),
                  onPressed: _saving ? null : _save,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
