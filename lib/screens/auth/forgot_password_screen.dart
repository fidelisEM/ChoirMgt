import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../utils/app_translations.dart';
import '../../utils/password_reset.dart';
import '../../utils/validators.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormBuilderState>();
  final _codeFormKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  late final AuthController _auth = context.read<AuthController>();
  late final PasswordReset _reset = _auth.newPasswordReset();
  String _email = '';
  bool _emailSent = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _reset; // Created now: dispose must not look anything up.
  }

  @override
  void dispose() {
    // After this frame: signing out rebuilds widgets, which dispose must not.
    Future.microtask(_reset.abandon);
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (!(_codeFormKey.currentState?.validate() ?? false)) return;
    final done = context.tr('forgotPwdChanged');
    final failed = context.tr('forgotPwdChangeFailed');
    setState(() => _saving = true);
    try {
      await _reset.submit(
        email: _email,
        code: _codeController.text,
        password: _passwordController.text,
      );
      Get.offAllNamed('/login');
      Get.snackbar(done, '', snackPosition: SnackPosition.TOP);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      Get.snackbar(
        failed,
        e.toString(),
        snackPosition: SnackPosition.TOP,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    }
  }

  Widget _buildCodeForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _codeFormKey,
          child: Column(
            children: [
              TextFormField(
                controller: _codeController,
                // The code is used up once accepted.
                enabled: !_reset.codeAccepted,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: InputDecoration(
                  labelText: context.tr('forgotPwdCode'),
                  prefixIcon: const Icon(Icons.pin),
                ),
                validator: (value) =>
                    RegExp(r'^\d{6,10}$').hasMatch(value?.trim() ?? '')
                    ? null
                    : context.tr('forgotPwdCodeInvalid'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: context.tr('forgotPwdNewPassword'),
                  prefixIcon: const Icon(Icons.lock),
                ),
                validator: Validators.password,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirmController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: context.tr('forgotPwdConfirmPassword'),
                  prefixIcon: const Icon(Icons.lock_outline),
                ),
                validator: (value) =>
                    Validators.confirmPassword(value, _passwordController.text),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _changePassword,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(context.tr('forgotPwdChangeButton')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _resetPassword() async {
    if (_formKey.currentState?.saveAndValidate() ?? false) {
      final formData = _formKey.currentState!.value;
      final authController = Provider.of<AuthController>(
        context,
        listen: false,
      );

      final email = (formData['email'] as String).trim();
      final success = await authController.resetPassword(email);

      if (!mounted) return;

      if (success) {
        setState(() {
          _email = email;
          _emailSent = true;
        });
      } else {
        Get.snackbar(
          context.tr('error'),
          authController.errorMessage ?? context.tr('forgotPwdFailedToSend'),
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('forgotPwdAppBarTitle')),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white
              : Colors.black,
        ),
        foregroundColor: Theme.of(context).brightness == Brightness.dark
            ? Colors.white
            : Colors.black,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 40),

              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: _emailSent
                      ? Colors.green
                      : Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  _emailSent ? Icons.email_outlined : Icons.lock_reset,
                  size: 40,
                  color: Colors.white,
                ),
              ),

              const SizedBox(height: 32),

              Text(
                _emailSent
                    ? context.tr('forgotPwdEmailSentTitle')
                    : context.tr('forgotPwdHeading'),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 16),

              Text(
                _emailSent
                    ? context.tr('forgotPwdEmailSentMessage')
                    : context.tr('forgotPwdInstructions'),
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: Colors.grey[600]),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 40),

              if (!_emailSent) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: FormBuilder(
                      key: _formKey,
                      child: Column(
                        children: [
                          FormBuilderTextField(
                            name: 'email',
                            decoration: InputDecoration(
                              labelText: context.tr('emailAddress'),
                              prefixIcon: const Icon(Icons.email),
                            ),
                            validator: FormBuilderValidators.compose([
                              FormBuilderValidators.required(),
                              FormBuilderValidators.email(),
                            ]),
                          ),

                          const SizedBox(height: 24),

                          Consumer<AuthController>(
                            builder: (context, authController, child) {
                              return SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: authController.isLoading
                                      ? null
                                      : _resetPassword,
                                  child: authController.isLoading
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(context.tr('forgotPwdSendButton')),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],

              if (_emailSent) ...[
                const SizedBox(height: 32),
                _buildCodeForm(),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Get.back(),
                    child: Text(context.tr('forgotPwdBackToLogin')),
                  ),
                ),

                const SizedBox(height: 16),

                TextButton(
                  onPressed: () async {
                    await _reset.abandon();
                    _codeController.clear();
                    if (mounted) setState(() => _emailSent = false);
                  },
                  child: Text(context.tr('forgotPwdSendAgain')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
