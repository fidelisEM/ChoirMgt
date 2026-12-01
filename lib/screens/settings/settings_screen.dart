import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/app_config.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/language_controller.dart';
import '../../theme/app_colors.dart';
import '../../utils/account_roles.dart';
import '../../utils/app_translations.dart';
import '../../utils/certificate_verify.dart';
import '../../utils/helpers.dart';
import '../../utils/logger.dart';
import '../../widgets/change_password_dialog.dart';
import '../../widgets/settings_ui.dart';
import 'edit_profile_screen.dart';
import '../../widgets/page_column.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;
  bool _emailNotifications = true;
  bool _smsNotifications = false;
  bool _attendanceReminders = true;
  bool _paymentReminders = true;
  final bool _practiceReminders = true;
  final bool _generalNotifications = true;

  @override
  Widget build(BuildContext context) {
    // The title must change with the language too.
    context.watch<LanguageController>();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('settings')),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: Consumer2<AuthController, LanguageController>(
            builder: (context, authController, languageController, child) {
              final user = authController.currentUser;

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  SettingsProfileCard(
                    name:
                        user?.fullName ?? context.tr('settingsDefaultUserName'),
                    email: user?.email ?? context.tr('settingsNoEmail'),
                    role: user == null
                        ? null
                        : context.tr(accountRoleLabelKey(user.role)),
                    imageUrl: user?.profileImageUrl,
                    onTap: () => _editProfile(user),
                  ),
                  SettingsSection(
                    title: context.tr('settingsAppPreferences'),
                    children: [
                      LanguageSwitch(
                        title: context.tr('language'),
                        current: languageController.currentLanguageCode,
                        onChanged: (code) {
                          languageController.changeLanguage(code);
                          Helpers.showSuccessSnackbar(
                            context.tr('languageChanged'),
                          );
                        },
                      ),
                      SettingsTile(
                        icon: Icons.palette_outlined,
                        color: AppColors.secondary,
                        title: context.tr('settingsTheme'),
                        subtitle: context.tr('settingsChooseTheme'),
                        onTap: _showThemeSelection,
                      ),
                    ],
                  ),
                  SettingsSection(
                    title: context.tr('settingsNotifications'),
                    children: _notificationSwitches(),
                  ),
                  SettingsSection(
                    title: context.tr('settingsAccountSecurity'),
                    children: [
                      SettingsTile(
                        icon: Icons.lock_outline,
                        color: AppColors.primary,
                        title: context.tr('settingsChangePassword'),
                        subtitle: context.tr('settingsUpdatePasswordDesc'),
                        onTap: _changePassword,
                      ),
                    ],
                  ),
                  SettingsSection(
                    title: context.tr('settingsSupportAbout'),
                    children: [
                      SettingsTile(
                        icon: Icons.help_outline,
                        color: AppColors.success,
                        title: context.tr('settingsHelpSupport'),
                        subtitle: context.tr('settingsHelpSupportDesc'),
                        onTap: _showHelp,
                      ),
                      SettingsTile(
                        icon: Icons.privacy_tip_outlined,
                        color: AppColors.info,
                        title: context.tr('settingsPrivacyPolicy'),
                        subtitle: context.tr('settingsPrivacyPolicyDesc'),
                        onTap: _showPrivacyPolicy,
                      ),
                      SettingsTile(
                        icon: Icons.info_outline,
                        color: AppColors.gray600,
                        title: context.tr('settingsAbout'),
                        subtitle: '${context.tr('settingsVersionLabel')} 1.0.0',
                        onTap: _showAbout,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: () => _logout(authController),
                    icon: const Icon(Icons.logout),
                    label: Text(context.tr('logout')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error),
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _notificationSwitches() => [
    SwitchListTile(
      secondary: const SettingsIcon(
        Icons.notifications_active_outlined,
        AppColors.warning,
      ),
      title: Text(
        context.tr('settingsPushNotifications'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(context.tr('settingsReceivePushNotifications')),
      value: _notificationsEnabled,
      onChanged: (value) {
        setState(() => _notificationsEnabled = value);
        _updateNotificationSettings();
      },
    ),
    SwitchListTile(
      secondary: const SettingsIcon(Icons.email_outlined, AppColors.warning),
      title: Text(
        context.tr('settingsEmailNotifications'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(context.tr('settingsReceiveEmailNotifications')),
      value: _emailNotifications,
      onChanged: _notificationsEnabled
          ? (value) {
              setState(() => _emailNotifications = value);
              _updateNotificationSettings();
            }
          : null,
    ),
    SwitchListTile(
      secondary: const SettingsIcon(Icons.sms_outlined, AppColors.warning),
      title: Text(
        context.tr('settingsSmsNotifications'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(context.tr('settingsReceiveSmsNotifications')),
      value: _smsNotifications,
      onChanged: _notificationsEnabled
          ? (value) {
              setState(() => _smsNotifications = value);
              _updateNotificationSettings();
            }
          : null,
    ),
    SwitchListTile(
      secondary: const SettingsIcon(
        Icons.event_available_outlined,
        AppColors.warning,
      ),
      title: Text(
        context.tr('settingsAttendanceReminders'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(context.tr('settingsAttendanceRemindersDesc')),
      value: _attendanceReminders,
      onChanged: _notificationsEnabled
          ? (value) {
              setState(() => _attendanceReminders = value);
              _updateNotificationSettings();
            }
          : null,
    ),
    SwitchListTile(
      secondary: const SettingsIcon(Icons.payments_outlined, AppColors.warning),
      title: Text(
        context.tr('settingsPaymentReminders'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(context.tr('settingsPaymentRemindersDesc')),
      value: _paymentReminders,
      onChanged: _notificationsEnabled
          ? (value) {
              setState(() => _paymentReminders = value);
              _updateNotificationSettings();
            }
          : null,
    ),
  ];

  void _editProfile(dynamic user) {
    Get.to(() => EditProfileScreen(user: user));
  }

  void _updateNotificationSettings() {
    // Save notification preferences to local storage
    _saveNotificationPreferences();
    Helpers.showSuccessSnackbar(context.tr('settingsNotificationsUpdated'));
  }

  Future<void> _saveNotificationPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('practice_reminders', _practiceReminders);
      await prefs.setBool('payment_reminders', _paymentReminders);
      await prefs.setBool('general_notifications', _generalNotifications);
    } catch (e) {
      Logger.error('Failed to save notification preferences', e);
    }
  }

  void _showThemeSelection() {
    Get.dialog(
      AlertDialog(
        title: Text(context.tr('settingsSelectTheme')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<ThemeMode>(
              title: Row(
                children: [
                  const Icon(Icons.brightness_auto),
                  const SizedBox(width: 12),
                  Text(context.tr('settingsThemeSystem')),
                ],
              ),
              subtitle: Text(context.tr('settingsThemeSystemDesc')),
              value: ThemeMode.system,
              groupValue: ThemeMode
                  .system, // This will be updated with proper implementation
              onChanged: (value) {
                if (value != null) {
                  // Update theme here
                  Get.back();
                  Helpers.showSuccessSnackbar(
                    context.tr('settingsThemeUpdated'),
                  );
                }
              },
            ),
            RadioListTile<ThemeMode>(
              title: Row(
                children: [
                  const Icon(Icons.brightness_high),
                  const SizedBox(width: 12),
                  Text(context.tr('settingsThemeLight')),
                ],
              ),
              subtitle: Text(context.tr('settingsThemeLightDesc')),
              value: ThemeMode.light,
              groupValue: ThemeMode
                  .system, // This will be updated with proper implementation
              onChanged: (value) {
                if (value != null) {
                  // Update theme here
                  Get.back();
                  Helpers.showSuccessSnackbar(
                    context.tr('settingsThemeUpdated'),
                  );
                }
              },
            ),
            RadioListTile<ThemeMode>(
              title: Row(
                children: [
                  const Icon(Icons.brightness_low),
                  const SizedBox(width: 12),
                  Text(context.tr('settingsThemeDark')),
                ],
              ),
              subtitle: Text(context.tr('settingsThemeDarkDesc')),
              value: ThemeMode.dark,
              groupValue: ThemeMode
                  .system, // This will be updated with proper implementation
              onChanged: (value) {
                if (value != null) {
                  // Update theme here
                  Get.back();
                  Helpers.showSuccessSnackbar(
                    context.tr('settingsThemeUpdated'),
                  );
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text(context.tr('cancel')),
          ),
        ],
      ),
    );
  }

  void _changePassword() {
    final auth = context.read<AuthController>();
    Get.dialog(ChangePasswordDialog(change: auth.changePassword));
  }

  void _showHelp() {
    Get.dialog(
      AlertDialog(
        title: Text(context.tr('settingsHelpSupport')),
        content: Text(
          '${context.tr('settingsHelpContactUs')}\n\n'
          '${AppConfig.supportEmail}\n\n'
          '${context.tr('settingsHelpFaqNote')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text(context.tr('close')),
          ),
          ElevatedButton(
            onPressed: () {
              Get.back();
              _emailSupport();
            },
            child: Text(context.tr('settingsContactSupport')),
          ),
        ],
      ),
    );
  }

  Future<void> _emailSupport() async {
    final failed = context.tr('settingsSupportEmailFailed');
    final opened = await launchUrl(
      Uri(scheme: 'mailto', path: AppConfig.supportEmail),
    );
    if (!opened) {
      Helpers.showErrorSnackbar('$failed ${AppConfig.supportEmail}');
    }
  }

  Future<void> _showPrivacyPolicy() async {
    final failed = context.tr('settingsPrivacyPolicyFailed');
    final base = certificatePublicBaseUrl();
    final url = base.isEmpty
        ? AppConfig.privacyPolicyUrl
        : '$base/privacy.html';
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) Helpers.showErrorSnackbar('$failed $url');
  }

  void _showAbout() {
    Get.dialog(
      AlertDialog(
        title: Text('${context.tr('settingsAbout')} ${context.tr('appName')}'),
        content: Text(
          '${context.tr('appName')} v1.0.0\n\n'
          '${context.tr('settingsAboutDescription')}\n\n'
          '${context.tr('settingsAboutBuiltWith')}\n\n'
          '${context.tr('settingsAboutCopyright')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text(context.tr('close')),
          ),
        ],
      ),
    );
  }

  void _logout(AuthController authController) {
    Get.dialog(
      AlertDialog(
        title: Text(context.tr('logout')),
        content: Text(context.tr('settingsLogoutConfirm')),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              Get.back();
              try {
                await authController.signOut();
                Get.offAllNamed('/login');
                Helpers.showSuccessSnackbar(
                  context.tr('settingsLoggedOutSuccess'),
                );
              } catch (e) {
                Helpers.showErrorSnackbar(
                  '${context.tr('settingsLogoutFailed')}: $e',
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(context.tr('logout')),
          ),
        ],
      ),
    );
  }
}
