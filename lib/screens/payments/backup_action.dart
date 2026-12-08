import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/models.dart';
import '../../services/export_service.dart';
import '../../services/finance_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/backup_archive.dart';

/// Asks first, then saves a ZIP of every money record of [choir]: payments,
/// what they counted towards, contributions, expenses, cash book, receipts and
/// the audit trail. Making the copy changes nothing; it is written to the
/// audit trail.
Future<void> runChoirBackup(BuildContext context, ChoirModel choir) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(context.tr('bkTitle')),
      content: Text('${choir.name}\n\n${context.tr('bkBody')}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(context.tr('cancel')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(context.tr('bkDownload')),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final working = context.tr('bkWorking');
  final failed = context.tr('ctExportFailed');
  final done = context.tr('ctExported');
  messenger.showSnackBar(
    SnackBar(content: Text(working), duration: const Duration(seconds: 30)),
  );

  final result = await FinanceService().choirBackup(choir.id);
  String? saved;
  if (result.backup != null) {
    final safe = choir.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    saved = await ExportService().saveBytes(
      buildBackupArchive(result.backup!),
      'records_${safe}_${DateFormat('yyyyMMdd').format(DateTime.now())}.zip',
    );
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: saved == null ? AppColors.error : AppColors.success,
        content: Text(saved == null ? (result.error ?? failed) : done),
      ),
    );
}
