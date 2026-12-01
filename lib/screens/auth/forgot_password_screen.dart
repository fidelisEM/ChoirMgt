import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/password_rules.dart';
import '../../utils/password_reset.dart';
import '../../utils/validators.dart';
import '../../widgets/custom_widgets.dart';
import '../../widgets/password_checklist.dart';

/// Resets a forgotten password in two steps: ask for a code by email, then
/// enter the code with a new password.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  /// How long before another code can be asked for.
  static const _resendWait = 60;

  final _emailFormKey = GlobalKey<FormState>();
  final _codeFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  late final AuthController _auth = context.read<AuthController>();
  late final PasswordReset _reset = _auth.newPasswordReset();
  Timer? _timer;
  int _wait = 0;
  String _email = '';
  bool _codeSent = false;
  bool _sending = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _reset; // Created now: dispose must not look anything up.
  }

  @override
  void dispose() {
    _timer?.cancel();
    // After this frame: signing out rebuilds widgets, which dispose must not.
    Future.microtask(_reset.abandon);
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _startWait() {
    _timer?.cancel();
    _wait = _resendWait;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _wait--);
      if (_wait <= 0) timer.cancel();
    });
  }

  void _showError(String title, String message) => Get.snackbar(
    title,
    message,
    snackPosition: SnackPosition.TOP,
    backgroundColor: AppColors.error,
    colorText: Colors.white,
    icon: const Icon(Icons.error_outline, color: Colors.white),
  );

  /// Emails a code to [email] and moves on to the second step.
  Future<void> _send(String email) async {
    final errorTitle = context.tr('error');
    final failed = context.tr('forgotPwdFailedToSend');
    setState(() => _sending = true);
    final success = await _auth.resetPassword(email);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (success) {
        _email = email;
        _codeSent = true;
        _startWait();
      }
    });
    if (!success) _showError(errorTitle, _auth.errorMessage ?? failed);
  }

  void _submitEmail() {
    if (_sending || !(_emailFormKey.currentState?.validate() ?? false)) return;
    _send(_emailController.text.trim());
  }

  Future<void> _resend() async {
    await _reset.abandon();
    _codeController.clear();
    await _send(_email);
  }

  Future<void> _changeEmail() async {
    await _reset.abandon();
    _codeController.clear();
    if (!mounted) return;
    _timer?.cancel();
    setState(() {
      _wait = 0;
      _codeSent = false;
    });
  }

  Future<void> _changePassword() async {
    if (_saving || !(_codeFormKey.currentState?.validate() ?? false)) return;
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
      Get.snackbar(
        done,
        '',
        snackPosition: SnackPosition.TOP,
        backgroundColor: AppColors.success,
        colorText: Colors.white,
        icon: const Icon(Icons.check_circle_outline, color: Colors.white),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showError(failed, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        // The same wash of colour as the sign-in screen.
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.primary.withValues(alpha: 0.1),
              AppColors.secondary.withValues(alpha: 0.05),
              AppColors.backgroundGradient.colors[1],
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: BackButton(
                  color: AppColors.gray700,
                  onPressed: Get.back,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        children: [
                          _buildIcon(),
                          const SizedBox(height: 24),
                          _buildHeading(),
                          const SizedBox(height: 24),
                          _buildSteps(),
                          const SizedBox(height: 20),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 350),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0.12, 0),
                                      end: Offset.zero,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                            child: _codeSent
                                ? _buildCodeStep()
                                : _buildEmailStep(),
                          ),
                          const SizedBox(height: 16),
                          TextButton.icon(
                            onPressed: Get.back,
                            icon: const Icon(Icons.arrow_back, size: 18),
                            label: Text(context.tr('forgotPwdBackToLogin')),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIcon() {
    return TweenAnimationBuilder<double>(
      // A new key replays the pop when the step changes.
      key: ValueKey(_codeSent),
      tween: Tween(begin: 0.4, end: 1),
      duration: const Duration(milliseconds: 800),
      curve: Curves.elasticOut,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Icon(
          _codeSent ? Icons.mark_email_read_rounded : Icons.lock_reset_rounded,
          size: 46,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildHeading() {
    return Column(
      children: [
        Text(
          context.tr(
            _codeSent ? 'forgotPwdEmailSentTitle' : 'forgotPwdHeading',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: AppColors.gray800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          context.tr(
            _codeSent ? 'forgotPwdEmailSentMessage' : 'forgotPwdInstructions',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.gray500, height: 1.4),
        ),
      ],
    );
  }

  Widget _buildSteps() {
    Widget step(int number, String label, {required bool active}) {
      final done = number == 1 && _codeSent;
      final lit = active || done;
      return Expanded(
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              height: 6,
              decoration: BoxDecoration(
                gradient: lit ? AppColors.primaryGradient : null,
                color: lit ? null : AppColors.gray300,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (done) ...[
                  const Icon(
                    Icons.check_circle,
                    size: 14,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    '$number. $label',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      color: active ? AppColors.gray800 : AppColors.gray500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        step(1, context.tr('forgotPwdStepEmail'), active: !_codeSent),
        const SizedBox(width: 12),
        step(2, context.tr('forgotPwdNewPassword'), active: _codeSent),
      ],
    );
  }

  Widget _buildEmailStep() {
    return GlassCard(
      key: const ValueKey('email'),
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _emailFormKey,
        child: Column(
          children: [
            CustomTextField(
              controller: _emailController,
              label: context.tr('emailAddress'),
              hint: context.tr('enterEmail'),
              keyboardType: TextInputType.emailAddress,
              prefixIcon: const Icon(
                Icons.email_rounded,
                color: AppColors.gray500,
              ),
              validator: Validators.email,
              enabled: !_sending,
              onSubmitted: (_) => _submitEmail(),
            ),
            const SizedBox(height: 24),
            GradientButton(
              text: context.tr('forgotPwdSendButton'),
              onPressed: _sending ? null : _submitEmail,
              isLoading: _sending,
              width: double.infinity,
              height: 56,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCodeStep() {
    const gap = SizedBox(height: 16);
    return GlassCard(
      key: const ValueKey('code'),
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _codeFormKey,
        child: Column(
          children: [
            // Where the code went, with a way to correct a typing mistake.
            Container(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.alternate_email,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _email,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('forgotPwdChangeEmail'),
                    onPressed: _saving || _sending ? null : _changeEmail,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                ],
              ),
            ),
            gap,
            CustomTextField(
              controller: _codeController,
              label: context.tr('forgotPwdCode'),
              // The code is used up once accepted.
              enabled: !_reset.codeAccepted,
              keyboardType: TextInputType.number,
              prefixIcon: const Icon(
                Icons.pin_rounded,
                color: AppColors.gray500,
              ),
              validator: (value) =>
                  RegExp(r'^\d{6,10}$').hasMatch(value?.trim() ?? '')
                  ? null
                  : context.tr('forgotPwdCodeInvalid'),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _wait > 0 || _sending || _saving ? null : _resend,
                child: Text(
                  _wait > 0
                      ? '${context.tr('forgotPwdSendAgain')} (${_wait}s)'
                      : context.tr('forgotPwdSendAgain'),
                ),
              ),
            ),
            CustomTextField(
              controller: _passwordController,
              label: context.tr('forgotPwdNewPassword'),
              obscureText: true,
              prefixIcon: const Icon(
                Icons.lock_rounded,
                color: AppColors.gray500,
              ),
              validator: Validators.password,
            ),
            gap,
            CustomTextField(
              controller: _confirmController,
              label: context.tr('forgotPwdConfirmPassword'),
              obscureText: true,
              prefixIcon: const Icon(
                Icons.lock_outline_rounded,
                color: AppColors.gray500,
              ),
              validator: (value) =>
                  Validators.confirmPassword(value, _passwordController.text),
              onSubmitted: (_) => _changePassword(),
            ),
            gap,
            ListenableBuilder(
              listenable: Listenable.merge([
                _passwordController,
                _confirmController,
              ]),
              builder: (context, _) => PasswordChecklist(
                checks: passwordChecks(
                  _passwordController.text,
                  _confirmController.text,
                ),
              ),
            ),
            const SizedBox(height: 24),
            GradientButton(
              text: context.tr('forgotPwdChangeButton'),
              onPressed: _saving ? null : _changePassword,
              isLoading: _saving,
              width: double.infinity,
              height: 56,
            ),
          ],
        ),
      ),
    );
  }
}
