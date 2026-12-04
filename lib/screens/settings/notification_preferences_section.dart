import 'package:flutter/material.dart';

import '../../services/notification_preferences_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/notification_preferences.dart';
import '../../widgets/settings_ui.dart';

/// One switch for each kind of notification that can be turned off, kept on
/// the server so it follows the person to every device.
class NotificationPreferencesSection extends StatefulWidget {
  const NotificationPreferencesSection({super.key, this.service});

  final NotificationPreferencesService? service;

  @override
  State<NotificationPreferencesSection> createState() =>
      _NotificationPreferencesSectionState();
}

class _NotificationPreferencesSectionState
    extends State<NotificationPreferencesSection> {
  late final NotificationPreferencesService _service =
      widget.service ?? NotificationPreferencesService();
  Map<String, bool>? _values;
  bool _failed = false;
  final _saving = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await _service.load();
    if (!mounted) return;
    setState(() {
      _values = loaded;
      _failed = loaded == null;
    });
  }

  Future<void> _change(String category, bool value) async {
    final before = _values![category] ?? true;
    setState(() {
      _values = {..._values!, category: value};
      _saving.add(category);
    });
    final ok = await _service.set(category, value);
    if (!mounted) return;
    setState(() {
      _saving.remove(category);
      // Never leave a switch showing what was not saved.
      if (!ok) _values = {..._values!, category: before};
    });
    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('evSaveFailed'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return ListTile(
        leading: const Icon(Icons.error_outline, color: AppColors.error),
        title: Text(context.tr('npLoadFailed')),
        trailing: TextButton(
          onPressed: _load,
          child: Text(context.tr('retry')),
        ),
      );
    }
    final values = _values;
    if (values == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      children: [
        for (final c in notificationCategories)
          SwitchListTile(
            secondary: SettingsIcon(
              notificationCategoryIcon(c),
              AppColors.warning,
            ),
            title: Text(
              context.tr('np_$c'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(context.tr('np_${c}_desc')),
            value: values[c] ?? true,
            onChanged: _saving.contains(c) ? null : (v) => _change(c, v),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Text(
            context.tr('npEssential'),
            style: const TextStyle(fontSize: 12, color: AppColors.gray500),
          ),
        ),
      ],
    );
  }
}
