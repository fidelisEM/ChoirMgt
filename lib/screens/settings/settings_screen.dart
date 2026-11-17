import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/language_controller.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../utils/logger.dart';
import '../../widgets/custom_widgets.dart';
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
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('settings')),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: Consumer2<AuthController, LanguageController>(
          builder: (context, authController, languageController, child) {
            final user = authController.currentUser;

            return ListView(
              children: [
                // Profile Section
                _buildSectionHeader(context.tr('profile')),
                Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primary,
                          backgroundImage:
                              (user?.profileImageUrl != null &&
                                  user?.profileImageUrl?.isNotEmpty == true)
                              ? NetworkImage(user!.profileImageUrl!)
                              : null,
                          child:
                              (user?.profileImageUrl == null ||
                                  user?.profileImageUrl?.isEmpty != false)
                              ? Text(
                                  user?.fullName
                                          .substring(0, 1)
                                          .toUpperCase() ??
                                      'U',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              : null,
                        ),
                        title: Text(
                          user?.fullName ??
                              context.tr('settingsDefaultUserName'),
                        ),
                        subtitle: Text(
                          user?.email ?? context.tr('settingsNoEmail'),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _editProfile(user),
                      ),
                    ],
                  ),
                ),

                // App Preferences
                _buildSectionHeader(context.tr('settingsAppPreferences')),
                Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(context.tr('settingsTheme')),
                        subtitle: Text(context.tr('settingsChooseTheme')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showThemeSelection(),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        title: Text(context.tr('language')),
                        subtitle: Text(
                          _getLanguageName(
                            languageController.currentLanguageCode,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showLanguageSelection(languageController),
                      ),
                    ],
                  ),
                ),

                // Notifications
                _buildSectionHeader(context.tr('settingsNotifications')),
                Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: Text(context.tr('settingsPushNotifications')),
                        subtitle: Text(
                          context.tr('settingsReceivePushNotifications'),
                        ),
                        value: _notificationsEnabled,
                        onChanged: (value) {
                          setState(() => _notificationsEnabled = value);
                          _updateNotificationSettings();
                        },
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(context.tr('settingsEmailNotifications')),
                        subtitle: Text(
                          context.tr('settingsReceiveEmailNotifications'),
                        ),
                        value: _emailNotifications,
                        onChanged: _notificationsEnabled
                            ? (value) {
                                setState(() => _emailNotifications = value);
                                _updateNotificationSettings();
                              }
                            : null,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(context.tr('settingsSmsNotifications')),
                        subtitle: Text(
                          context.tr('settingsReceiveSmsNotifications'),
                        ),
                        value: _smsNotifications,
                        onChanged: _notificationsEnabled
                            ? (value) {
                                setState(() => _smsNotifications = value);
                                _updateNotificationSettings();
                              }
                            : null,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(context.tr('settingsAttendanceReminders')),
                        subtitle: Text(
                          context.tr('settingsAttendanceRemindersDesc'),
                        ),
                        value: _attendanceReminders,
                        onChanged: _notificationsEnabled
                            ? (value) {
                                setState(() => _attendanceReminders = value);
                                _updateNotificationSettings();
                              }
                            : null,
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: Text(context.tr('settingsPaymentReminders')),
                        subtitle: Text(
                          context.tr('settingsPaymentRemindersDesc'),
                        ),
                        value: _paymentReminders,
                        onChanged: _notificationsEnabled
                            ? (value) {
                                setState(() => _paymentReminders = value);
                                _updateNotificationSettings();
                              }
                            : null,
                      ),
                    ],
                  ),
                ),

                // Account & Security
                _buildSectionHeader(context.tr('settingsAccountSecurity')),
                Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: Text(context.tr('settingsChangePassword')),
                        subtitle: Text(
                          context.tr('settingsUpdatePasswordDesc'),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _changePassword(),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.security),
                        title: Text(context.tr('settingsTwoFactorAuth')),
                        subtitle: Text(context.tr('settingsTwoFactorAuthDesc')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _setup2FA(),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.download),
                        title: Text(context.tr('settingsExportData')),
                        subtitle: Text(context.tr('settingsExportDataDesc')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _exportData(),
                      ),
                    ],
                  ),
                ),

                // Support & About
                _buildSectionHeader(context.tr('settingsSupportAbout')),
                Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.help_outline),
                        title: Text(context.tr('settingsHelpSupport')),
                        subtitle: Text(context.tr('settingsHelpSupportDesc')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showHelp(),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: Text(context.tr('settingsPrivacyPolicy')),
                        subtitle: Text(context.tr('settingsPrivacyPolicyDesc')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showPrivacyPolicy(),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(context.tr('settingsTermsOfService')),
                        subtitle: Text(
                          context.tr('settingsTermsOfServiceDesc'),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showTermsOfService(),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text(context.tr('settingsAbout')),
                        subtitle: Text(
                          '${context.tr('settingsVersionLabel')} 1.0.0',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showAbout(),
                      ),
                    ],
                  ),
                ),

                // Logout
                Card(
                  margin: const EdgeInsets.all(16),
                  child: ListTile(
                    leading: const Icon(Icons.logout, color: Colors.red),
                    title: Text(
                      context.tr('logout'),
                      style: const TextStyle(color: Colors.red),
                    ),
                    onTap: () => _logout(authController),
                  ),
                ),

                const SizedBox(height: 32),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.gray600,
        ),
      ),
    );
  }

  String _getLanguageName(String locale) {
    switch (locale) {
      case 'en':
        return context.tr('english');
      case 'sw':
        return context.tr('swahili');
      default:
        return context.tr('english');
    }
  }

  void _editProfile(dynamic user) {
    Get.to(() => EditProfileScreen(user: user));
  }

  void _showLanguageSelection(LanguageController languageController) {
    Get.dialog(
      AlertDialog(
        title: Text(context.tr('selectLanguage')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(context.tr('english')),
              leading: Radio<String>(
                value: 'en',
                groupValue: languageController.currentLanguageCode,
                onChanged: (value) {
                  if (value != null) {
                    languageController.changeLanguage(value);
                    Get.back();
                    Helpers.showSuccessSnackbar(context.tr('languageChanged'));
                  }
                },
              ),
            ),
            ListTile(
              title: Text(context.tr('swahili')),
              leading: Radio<String>(
                value: 'sw',
                groupValue: languageController.currentLanguageCode,
                onChanged: (value) {
                  if (value != null) {
                    languageController.changeLanguage(value);
                    Get.back();
                    Helpers.showSuccessSnackbar(context.tr('languageChanged'));
                  }
                },
              ),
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
    Get.dialog(
      AlertDialog(
        title: Text(context.tr('settingsChangePassword')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomTextField(
              label: context.tr('settingsCurrentPassword'),
              obscureText: true,
            ),
            const SizedBox(height: 16),
            CustomTextField(
              label: context.tr('settingsNewPassword'),
              obscureText: true,
            ),
            const SizedBox(height: 16),
            CustomTextField(
              label: context.tr('settingsConfirmNewPassword'),
              obscureText: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              Get.back();
              Helpers.showSuccessSnackbar(
                context.tr('settingsPasswordChanged'),
              );
            },
            child: Text(context.tr('settingsChangePassword')),
          ),
        ],
      ),
    );
  }

  void _setup2FA() {
    Helpers.showInfoSnackbar(context.tr('settingsTwoFactorComingSoon'));
  }

  void _exportData() {
    Helpers.showInfoSnackbar(context.tr('settingsExportDataComingSoon'));
  }

  void _showHelp() {
    Get.dialog(
      AlertDialog(
        title: Text(context.tr('settingsHelpSupport')),
        content: Text(
          '${context.tr('settingsHelpContactUs')}\n\n'
          'Email: support@choirmanagement.com\n'
          'Phone: +254 700 000 000\n\n'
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
              Helpers.showInfoSnackbar(
                context.tr('settingsOpeningSupportEmail'),
              );
            },
            child: Text(context.tr('settingsContactSupport')),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicy() {
    Helpers.showInfoSnackbar(context.tr('settingsPrivacyPolicyOpenBrowser'));
  }

  void _showTermsOfService() {
    Helpers.showInfoSnackbar(context.tr('settingsTermsOpenBrowser'));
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
