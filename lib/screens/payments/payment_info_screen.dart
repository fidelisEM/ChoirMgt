import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../models/payment_method_model.dart';
import '../../services/payment_info_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// Where a choir tells its members how to pay: a mobile money number and the
/// name it is registered in, a bank account, cash, anything else. Members see
/// it when they report a payment. An entry is switched off, not deleted.
class PaymentInfoScreen extends StatefulWidget {
  const PaymentInfoScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<PaymentInfoScreen> createState() => _PaymentInfoScreenState();
}

class _PaymentInfoScreenState extends State<PaymentInfoScreen> {
  final _service = PaymentInfoService();
  List<PaymentMethodInfo> _methods = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await _service.methods(widget.choir.id, activeOnly: false);
    if (!mounted) return;
    setState(() {
      _methods = m;
      _loading = false;
    });
  }

  Future<void> _edit([PaymentMethodInfo? existing]) async {
    var kind = existing?.kind ?? 'mobile';
    final provider = TextEditingController(text: existing?.provider ?? '');
    final number = TextEditingController(text: existing?.number ?? '');
    final name = TextEditingController(text: existing?.name ?? '');
    final note = TextEditingController(text: existing?.note ?? '');
    var active = existing?.active ?? true;
    String? problem;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setLocal) {
          final needsNumber = kind == 'mobile' || kind == 'bank';
          return AlertDialog(
            title: Text(context.tr(existing == null ? 'piAdd' : 'piEdit')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in ['mobile', 'bank', 'cash', 'other'])
                        SkyChip(
                          label: context.tr('piKind_$k'),
                          selected: kind == k,
                          onTap: () => setLocal(() => kind = k),
                        ),
                    ],
                  ),
                  if (needsNumber) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p
                            in paymentProviderSuggestions[kind] ??
                                const <String>[])
                          ActionChip(
                            label: Text(p),
                            onPressed: () => setLocal(() => provider.text = p),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: provider,
                      decoration: InputDecoration(
                        labelText: context.tr(
                          kind == 'bank' ? 'piBank' : 'piNetwork',
                        ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: number,
                      decoration: InputDecoration(
                        labelText: context.tr(
                          kind == 'bank' ? 'piAccountNumber' : 'piPhoneNumber',
                        ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: name,
                      decoration: InputDecoration(
                        labelText: context.tr('piRegisteredName'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: note,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: context.tr('piNote'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('piShow')),
                    value: active,
                    onChanged: (v) => setLocal(() => active = v),
                  ),
                  if (problem != null)
                    Text(
                      problem!,
                      style: const TextStyle(color: AppColors.error),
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
                  if (needsNumber &&
                      (provider.text.trim().isEmpty ||
                          number.text.trim().isEmpty)) {
                    setLocal(() => problem = context.tr('piErrNeeds'));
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
    final values = (
      provider.text.trim(),
      number.text.trim(),
      name.text.trim(),
      note.text.trim(),
    );
    provider.dispose();
    number.dispose();
    name.dispose();
    note.dispose();
    if (ok != true || !mounted) return;
    final error = await _service.save(
      choirId: widget.choir.id,
      id: existing?.id,
      kind: kind,
      provider: values.$1,
      number: values.$2,
      name: values.$3,
      note: values.$4,
      active: active,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error == null ? AppColors.success : AppColors.error,
        content: Text(error ?? context.tr('piSaved')),
      ),
    );
    if (error == null) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('piTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(context.tr('piAdd')),
      ),
      body: PageColumn(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                children: [
                  Text(
                    context.tr('piHelp'),
                    style: const TextStyle(color: Sky.mute, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  if (_methods.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(child: Text(context.tr('piNone'))),
                    ),
                  for (final m in _methods)
                    SkyCard(
                      accent: m.active ? AppColors.success : Sky.mute,
                      onTap: () => _edit(m),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.kind == 'cash' && m.provider.isEmpty
                                      ? context.tr('payCash')
                                      : m.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Sky.ink,
                                  ),
                                ),
                                if (m.hasNumber) Text(m.number),
                                if (m.name.isNotEmpty)
                                  Text(
                                    m.name,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Sky.mute,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            context.tr(m.active ? 'piShown' : 'piHidden'),
                            style: TextStyle(
                              fontSize: 12,
                              color: m.active ? AppColors.success : Sky.mute,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
