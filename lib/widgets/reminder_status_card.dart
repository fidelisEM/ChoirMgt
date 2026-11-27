import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../models/reminder_status.dart';
import '../services/contribution_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import 'contribution_ui.dart';

/// Tells a treasurer whether payment reminders go out by themselves each
/// morning, when they last ran and how many contributions are due one now. A
/// global admin can switch the schedule on or off here.
class ReminderStatusCard extends StatefulWidget {
  const ReminderStatusCard({super.key});

  @override
  State<ReminderStatusCard> createState() => _ReminderStatusCardState();
}

class _ReminderStatusCardState extends State<ReminderStatusCard> {
  final _service = ContributionService();
  ReminderStatus? _status;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await _service.reminderStatus();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _toggle(bool on) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await _service.setReminderSchedule(on);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (s == null) return const SizedBox.shrink();
    final isAdmin =
        context.watch<AuthController>().currentUser?.isAdmin ?? false;
    final (color, icon, line) = switch (s.state) {
      ReminderState.on => (
        AppColors.success,
        Icons.notifications_active_outlined,
        context.tr('rmOn'),
      ),
      ReminderState.off => (
        AppColors.warning,
        Icons.notifications_off_outlined,
        context.tr('rmOff'),
      ),
      ReminderState.unavailable => (
        AppColors.warning,
        Icons.notifications_off_outlined,
        context.tr('rmUnavailable'),
      ),
    };
    final details = [
      if (s.lastRun != null)
        '${context.tr('rmLastRun')}: ${DateFormat('d MMM y HH:mm').format(s.lastRun!)}'
            '${s.lastRunFailed ? ' (${context.tr('rmFailed')})' : ''}',
      if (s.dueNow > 0) '${s.dueNow} ${context.tr('rmDueNow')}',
      if (s.remindedThisWeek > 0)
        '${s.remindedThisWeek} ${context.tr('rmRemindedWeek')}',
    ].join('  ·  ');

    return SkyCard(
      accent: color,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Sky.ink,
                  ),
                ),
                if (details.isNotEmpty)
                  Text(
                    details,
                    style: const TextStyle(fontSize: 12, color: Sky.mute),
                  ),
                if (s.state == ReminderState.unavailable)
                  Text(
                    context.tr('rmHowToEnable'),
                    style: const TextStyle(fontSize: 12, color: Sky.mute),
                  ),
                if (_error != null)
                  Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.error,
                    ),
                  ),
              ],
            ),
          ),
          if (isAdmin && s.state != ReminderState.unavailable)
            Switch(
              value: s.state == ReminderState.on,
              onChanged: _busy ? null : _toggle,
            ),
        ],
      ),
    );
  }
}
