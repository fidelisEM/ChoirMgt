/// Whether the daily payment reminders really go out (migration 062).
enum ReminderState {
  /// Scheduled: sent every morning by the database.
  on,

  /// The scheduler is available but the job is not on.
  off,

  /// The project has no scheduler (pg_cron); reminders go only with the
  /// Send reminders button.
  unavailable,
}

class ReminderStatus {
  const ReminderStatus({
    required this.cronInstalled,
    required this.scheduled,
    required this.lastRun,
    required this.lastStatus,
    required this.dueNow,
    required this.remindedThisWeek,
  });

  factory ReminderStatus.fromJson(Map<String, dynamic> j) => ReminderStatus(
    cronInstalled: j['cron_installed'] == true,
    scheduled: j['scheduled'] == true,
    lastRun: DateTime.tryParse('${j['last_run'] ?? ''}')?.toLocal(),
    lastStatus: '${j['last_status'] ?? ''}',
    dueNow: ((j['due_now'] ?? 0) as num).toInt(),
    remindedThisWeek: ((j['reminded_this_week'] ?? 0) as num).toInt(),
  );

  final bool cronInstalled;
  final bool scheduled;
  final DateTime? lastRun;
  final String lastStatus;

  /// Contributions of the person's that are due for a reminder right now.
  final int dueNow;
  final int remindedThisWeek;

  ReminderState get state => !cronInstalled
      ? ReminderState.unavailable
      : (scheduled ? ReminderState.on : ReminderState.off);

  /// The job ran but did not succeed.
  bool get lastRunFailed => lastStatus.isNotEmpty && lastStatus != 'succeeded';
}
