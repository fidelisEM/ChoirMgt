import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../models/receipt_assets.dart';
import '../../services/receipt_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/receipt_image.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';

/// Sets the signature, the stamp and the name and title of the person who
/// signs, for the official receipts of one choir. Receipts issued afterwards
/// carry them; receipts already issued are never changed.
class ReceiptSetupScreen extends StatefulWidget {
  const ReceiptSetupScreen({super.key, required this.choir});

  final ChoirModel choir;

  @override
  State<ReceiptSetupScreen> createState() => _ReceiptSetupScreenState();
}

class _ReceiptSetupScreenState extends State<ReceiptSetupScreen> {
  final _service = ReceiptService();
  final _name = TextEditingController();
  final _title = TextEditingController();

  Uint8List? _signature;
  Uint8List? _stamp;
  String _language = '';
  bool _signatureChanged = false;
  bool _stampChanged = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ReceiptAssets? current = await _service.currentAssets(
      widget.choir.id,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _signature = current?.signature;
      _stamp = current?.stamp;
      _name.text = current?.signerName ?? '';
      _title.text = current?.signerTitle ?? '';
      _language = current?.language ?? '';
    });
  }

  Future<void> _pick({required bool signature}) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
      withData: true,
    );
    final bytes = picked?.files.firstOrNull?.bytes;
    if (bytes == null) return;
    final small = await shrinkToPng(bytes);
    if (!mounted) return;
    if (small == null || base64Encode(small).length > maxReceiptImageChars) {
      setState(() => _error = context.tr('rsBadPicture'));
      return;
    }
    setState(() {
      _error = null;
      if (signature) {
        _signature = small;
        _signatureChanged = true;
      } else {
        _stamp = small;
        _stampChanged = true;
      }
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await _service.saveAssets(
      choirId: widget.choir.id,
      signature: _signatureChanged ? _signature : null,
      stamp: _stampChanged ? _stamp : null,
      removeSignature: _signatureChanged && _signature == null,
      removeStamp: _stampChanged && _stamp == null,
      name: _name.text,
      title: _title.text,
      language: _language,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.success,
        content: Text(context.tr('rsSaved')),
      ),
    );
    Navigator.of(context).pop(true);
  }

  Widget _picture({
    required String label,
    required Uint8List? bytes,
    required bool signature,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 90,
          width: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Sky.line),
          ),
          child: bytes == null
              ? Text(label, style: const TextStyle(color: Sky.mute))
              : Image.memory(bytes, fit: BoxFit.contain),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _pick(signature: signature),
              icon: const Icon(Icons.upload_file, size: 18),
              label: Text(context.tr('rsChoose')),
            ),
            if (bytes != null)
              TextButton(
                onPressed: () => setState(() {
                  if (signature) {
                    _signature = null;
                    _signatureChanged = true;
                  } else {
                    _stamp = null;
                    _stampChanged = true;
                  }
                }),
                child: Text(context.tr('exRemoveFile')),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('rsTitle')),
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
                    context.tr('rsHelp'),
                    style: const TextStyle(color: Sky.mute, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  SkySection(
                    number: 1,
                    title: context.tr('rsSigner'),
                    child: Column(
                      children: [
                        TextField(
                          controller: _name,
                          decoration: InputDecoration(
                            labelText: context.tr('rsSignerName'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _title,
                          decoration: InputDecoration(
                            labelText: context.tr('rsSignerTitle'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SkySection(
                    number: 2,
                    title: context.tr('rsLanguage'),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SkyChip(
                          label: context.tr('rsLanguageApp'),
                          selected: _language.isEmpty,
                          onTap: () => setState(() => _language = ''),
                        ),
                        SkyChip(
                          label: 'English',
                          selected: _language == 'en',
                          onTap: () => setState(() => _language = 'en'),
                        ),
                        SkyChip(
                          label: 'Kiswahili',
                          selected: _language == 'sw',
                          onTap: () => setState(() => _language = 'sw'),
                        ),
                      ],
                    ),
                  ),
                  SkySection(
                    number: 3,
                    title: context.tr('rsSignature'),
                    child: _picture(
                      label: context.tr('rsNoSignature'),
                      bytes: _signature,
                      signature: true,
                    ),
                  ),
                  SkySection(
                    number: 4,
                    title: context.tr('rsStamp'),
                    child: _picture(
                      label: context.tr('rsNoStamp'),
                      bytes: _stamp,
                      signature: false,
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
                        : context.tr('save'),
                    onPressed: _saving ? null : _save,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
      ),
    );
  }
}
