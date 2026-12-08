import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../utils/app_translations.dart';
import '../utils/helpers.dart';
import '../utils/validators.dart';
import 'custom_widgets.dart';

/// Changes the signed-in person's password. It stays open, with the reason
/// shown, until [change] succeeds or the person cancels.
class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key, required this.change});

  /// Returns null on success, otherwise why the password was not changed.
  final Future<String?> Function(String current, String next) change;

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final done = context.tr('settingsPasswordChanged');
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.change(_current.text, _next.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      Helpers.showSuccessSnackbar(done);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('settingsChangePassword')),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomTextField(
                label: context.tr('settingsCurrentPassword'),
                controller: _current,
                obscureText: true,
                validator: (value) => (value ?? '').isEmpty
                    ? context.tr('settingsEnterCurrentPassword')
                    : null,
              ),
              const SizedBox(height: 16),
              CustomTextField(
                label: context.tr('settingsNewPassword'),
                controller: _next,
                obscureText: true,
                validator: Validators.password,
              ),
              const SizedBox(height: 16),
              CustomTextField(
                label: context.tr('settingsConfirmNewPassword'),
                controller: _confirm,
                obscureText: true,
                validator: (value) =>
                    Validators.confirmPassword(value, _next.text),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Get.back(),
          child: Text(context.tr('cancel')),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(context.tr('settingsChangePassword')),
        ),
      ],
    );
  }
}
