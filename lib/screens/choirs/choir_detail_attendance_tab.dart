// ignore_for_file: invalid_use_of_protected_member
part of 'choir_detail_screen.dart';

/// The attendance tab: sessions, their details and taking attendance.
extension _ChoirDetailAttendance on _ChoirDetailScreenState {
  Widget _buildAttendanceTab() {
    return Consumer<AttendanceController>(
      builder: (context, attendanceController, child) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Quick Stats with overflow protection
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: MusicLibraryColors.success.withValues(
                          alpha: 0.06,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: MusicLibraryColors.success.withValues(
                            alpha: 0.2,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.trending_up,
                            color: MusicLibraryColors.success,
                            size: 22,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _attendanceRate < 0
                                ? context.tr('choirNoDataLabel')
                                : '${_attendanceRate.round()}%',
                            style: mlText(
                              size: 18,
                              weight: FontWeight.w700,
                              color: MusicLibraryColors.success,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            context.tr('attendance'),
                            style: mlText(
                              size: 10,
                              color: MusicLibraryColors.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: MusicLibraryColors.primary.withValues(
                          alpha: 0.06,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: MusicLibraryColors.primary.withValues(
                            alpha: 0.2,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.event,
                            color: MusicLibraryColors.primary,
                            size: 22,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${attendanceController.sessions.length}',
                            style: mlText(
                              size: 18,
                              weight: FontWeight.w700,
                              color: MusicLibraryColors.primary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            context.tr('choirSessionsLabel'),
                            style: mlText(
                              size: 10,
                              color: MusicLibraryColors.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Action Buttons with overflow protection
              Column(
                children: [
                  Row(
                    children: [
                      if (_allowed(ChoirPermission.takeAttendance)) ...[
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _takeAttendance(),
                            icon: const Icon(
                              Icons.check_circle,
                              color: Colors.white,
                              size: 16,
                            ),
                            label: Text(
                              context.tr('takeAttendance'),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: const TextStyle(fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: MusicLibraryColors.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 8,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _viewAttendanceHistory(),
                          icon: const Icon(Icons.history, size: 16),
                          label: Text(
                            context.tr('choirViewHistoryAction'),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: MusicLibraryColors.textPrimary,
                            side: const BorderSide(
                              color: MusicLibraryColors.border,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 8,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (_allowed(ChoirPermission.sendMessages)) ...[
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _messageAllMembers(),
                            icon: const Icon(
                              Icons.message,
                              color: Colors.white,
                              size: 16,
                            ),
                            label: Text(
                              context.tr('choirMessageAllAction'),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: const TextStyle(fontSize: 12),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: MusicLibraryColors.midiAccent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 8,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (_canSeeReports)
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _viewReports(),
                            icon: const Icon(Icons.analytics, size: 16),
                            label: Text(
                              context.tr('viewReports'),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: const TextStyle(fontSize: 12),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: MusicLibraryColors.textPrimary,
                              side: const BorderSide(
                                color: MusicLibraryColors.border,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 8,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Recent Sessions Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.tr('choirRecentSessionsLabel'),
                    style: mlText(size: 16, weight: FontWeight.w700),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: MusicLibraryColors.primary,
                    ),
                    onPressed: () => _viewAttendanceHistory(),
                    child: Text(
                      context.tr('choirViewAllAction'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // Sessions List
              Expanded(
                child: attendanceController.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : attendanceController.sessions.isEmpty
                    ? _buildEmptySessionsView()
                    : ListView.builder(
                        itemCount: attendanceController.sessions.length.clamp(
                          0,
                          5,
                        ),
                        itemBuilder: (context, index) {
                          final session = attendanceController.sessions[index];
                          return _buildSessionCard(session);
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _getPercentageColor(int percentage) {
    if (percentage >= 80) return MusicLibraryColors.success;
    if (percentage >= 60) return MusicLibraryColors.warning;
    return MusicLibraryColors.danger;
  }

  Widget _buildEmptySessionsView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.event_busy,
            size: 48,
            color: MusicLibraryColors.textSecondary,
          ),
          const SizedBox(height: 16),
          Text(
            context.tr('choirNoSessionsYet'),
            style: mlText(size: 15, weight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr('choirTakeAttendancePrompt'),
            style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _getSessionAttendanceDataSync(String sessionId) {
    final attendanceController = Provider.of<AttendanceController>(
      context,
      listen: false,
    );

    // Use already loaded data only - don't trigger async operations during build
    final sessionRecords = attendanceController.attendanceRecords
        .where((r) => r.sessionId == sessionId)
        .toList();

    final presentCount = sessionRecords
        .where((r) => r.status == AttendanceStatus.present)
        .length;
    final lateCount = sessionRecords
        .where((r) => r.status == AttendanceStatus.late)
        .length;
    final excusedCount = sessionRecords
        .where((r) => r.status == AttendanceStatus.excused)
        .length;
    final totalCount = sessionRecords.length;

    final attendanceRate = totalCount > 0
        ? ((presentCount + lateCount) / totalCount * 100).round()
        : 0;

    return {
      'rate': attendanceRate,
      'present': presentCount,
      'late': lateCount,
      'excused': excusedCount,
      'total': totalCount,
    };
  }

  Widget _buildSessionCard(AttendanceSessionModel session) {
    final attendanceData = _getSessionAttendanceDataSync(session.id);
    final attendanceRate = attendanceData['rate'] as int;
    final presentCount = attendanceData['present'] as int;
    final lateCount = attendanceData['late'] as int;
    final totalCount = attendanceData['total'] as int;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          // The subtitle has two lines when there are records; a two-line
          // tile is a hair too short for that.
          isThreeLine: totalCount > 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _getPercentageColor(attendanceRate).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _getEventTypeIcon(session.eventType),
              color: _getPercentageColor(attendanceRate),
              size: 18,
            ),
          ),
          title: Text(
            session.title,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: mlText(size: 14, weight: FontWeight.w600),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${session.date.day}/${session.date.month}/${session.date.year}',
                style: mlText(
                  size: 12,
                  color: MusicLibraryColors.textSecondary,
                ),
              ),
              if (totalCount > 0)
                Text(
                  '$presentCount ${context.tr('choirPresentLabel').toLowerCase()}, $lateCount ${context.tr('choirLateLabel').toLowerCase()} ${context.tr('choirOfLabel')} $totalCount',
                  style: mlText(
                    size: 10,
                    color: MusicLibraryColors.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
            ],
          ),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            constraints: const BoxConstraints(minWidth: 40),
            decoration: BoxDecoration(
              color: _getPercentageColor(attendanceRate).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$attendanceRate%',
              style: mlText(
                size: 11,
                weight: FontWeight.bold,
                color: _getPercentageColor(attendanceRate),
              ),
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          onTap: () => _viewSessionDetails(session),
        ),
      ),
    );
  }

  IconData _getEventTypeIcon(EventType eventType) {
    switch (eventType) {
      case EventType.service:
        return Icons.church;
      case EventType.rehearsal:
        return Icons.music_note;
      case EventType.meeting:
        return Icons.meeting_room;
      case EventType.other:
        return Icons.event;
    }
  }

  void _viewSessionDetails(AttendanceSessionModel session) {
    final attendanceController = Provider.of<AttendanceController>(
      context,
      listen: false,
    );
    // Get attendance data for this session
    final attendanceData = _getSessionAttendanceDataSync(session.id);
    final attendanceRecords = attendanceController.attendanceRecords
        .where((record) => record.sessionId == session.id)
        .toList();

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: MusicLibraryColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Container(
          padding: const EdgeInsets.all(20),
          constraints: const BoxConstraints(maxWidth: 500, maxHeight: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _getEventTypeIcon(session.eventType),
                    size: 22,
                    color: MusicLibraryColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      session.title,
                      style: mlText(size: 17, weight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close,
                      color: MusicLibraryColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${context.tr('choirDateLabelPrefix')} ${session.date.day}/${session.date.month}/${session.date.year}',
                style: mlText(
                  size: 13,
                  color: MusicLibraryColors.textSecondary,
                ),
              ),
              if (session.description?.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(
                  '${context.tr('choirDescriptionLabelPrefix')} ${session.description}',
                  style: mlText(
                    size: 13,
                    color: MusicLibraryColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MusicLibraryColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: MusicLibraryColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildSessionStat(
                      '${attendanceData['present']}',
                      context.tr('choirPresentLabel'),
                      MusicLibraryColors.success,
                    ),
                    _buildSessionStat(
                      '${attendanceData['late']}',
                      context.tr('choirLateLabel'),
                      MusicLibraryColors.warning,
                    ),
                    _buildSessionStat(
                      '${attendanceData['total'] - attendanceData['present'] - attendanceData['late'] - attendanceData['excused']}',
                      context.tr('choirAbsentLabel'),
                      MusicLibraryColors.textSecondary,
                    ),
                    _buildSessionStat(
                      '${attendanceData['excused']}',
                      context.tr('attExcused'),
                      Colors.blue,
                    ),
                    _buildSessionStat(
                      '${attendanceData['rate']}%',
                      context.tr('choirRateLabel'),
                      _getPercentageColor(attendanceData['rate']),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('choirAttendanceRecordsLabel'),
                style: mlText(size: 14, weight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: attendanceRecords.isEmpty
                    ? Center(
                        child: Text(
                          context.tr('choirNoAttendanceRecordsFound'),
                          style: mlText(
                            size: 13,
                            color: MusicLibraryColors.textSecondary,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: attendanceRecords.length,
                        itemBuilder: (context, index) {
                          final record = attendanceRecords[index];
                          final memberInfo = _getMemberDisplayInfo(record);
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            decoration: BoxDecoration(
                              color: MusicLibraryColors.card,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: MusicLibraryColors.border,
                              ),
                            ),
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              leading: CircleAvatar(
                                backgroundColor: _getAttendanceColor(
                                  record.status,
                                ),
                                radius: 16,
                                child: Text(
                                  _getStatusText(record.status)[0],
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              title: Text(
                                memberInfo['name'] ??
                                    context.tr('choirUnknownMember'),
                                style: mlText(
                                  size: 14,
                                  weight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${context.tr('choirIdLabelPrefix')} ${memberInfo['registrationId']}',
                                    style: mlText(
                                      size: 12,
                                      weight: FontWeight.w500,
                                      color: MusicLibraryColors.textSecondary,
                                    ),
                                  ),
                                  if (record.notes?.isNotEmpty == true)
                                    Text(
                                      record.notes!,
                                      style: mlText(
                                        size: 12,
                                        color: MusicLibraryColors.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _getAttendanceColor(record.status),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _getStatusText(record.status),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (_allowed(ChoirPermission.takeAttendance)) ...[
                    IconButton(
                      tooltip: context.tr('delete'),
                      onPressed: () {
                        Navigator.pop(context);
                        _confirmDeleteSession(session);
                      },
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _takeAttendance(session);
                      },
                      icon: const Icon(Icons.edit, size: 16),
                      label: Text(context.tr('edit')),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: MusicLibraryColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.tr('close')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSessionStat(String value, String label, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: mlText(size: 20, weight: FontWeight.w700, color: color),
        ),
        Text(
          label,
          style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
        ),
      ],
    );
  }

  /// Opens the same screen as everywhere else; the choir is the one that is
  /// currently selected. Afterwards the sessions and figures are refreshed.
  Future<void> _takeAttendance([AttendanceSessionModel? existing]) async {
    await Get.to(() => TakeAttendanceScreen(existingSession: existing));
    if (!mounted) return;
    final attendance = context.read<AttendanceController>();
    await attendance.loadChoirAttendance(widget.choir.id);
    await attendance.loadAttendanceSessions(choirId: widget.choir.id);
    await _loadStatistics();
  }

  Future<void> _confirmDeleteSession(AttendanceSessionModel session) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('attDeleteSessionTitle')),
        content: Text(
          '${context.tr('attDeleteSessionConfirmPrefix')} ${session.title}?\n\n'
          '${context.tr('attDeleteSessionWarning')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text(
              context.tr('delete'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final deleted = await context
        .read<AttendanceController>()
        .deleteAttendanceSession(session.id, widget.choir.id);
    if (!mounted) return;
    if (deleted) await _loadStatistics();
    Get.snackbar(
      context.tr(deleted ? 'attSessionDeletedTitle' : 'error'),
      deleted
          ? context.tr('attSessionDeletedMsg')
          : context.tr('attDeleteSessionTitle'),
      backgroundColor: deleted ? MusicLibraryColors.success : Colors.red,
      colorText: Colors.white,
    );
  }

  void _viewAttendanceHistory() {
    // Navigate to a comprehensive attendance history screen
    _showAttendanceHistory();
  }

  void _showAttendanceHistory() {
    final attendanceController = Provider.of<AttendanceController>(
      context,
      listen: false,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) => Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${widget.choir.name} · ${context.tr('choirViewHistoryAction')}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: attendanceController.sessions.length,
                  itemBuilder: (context, index) {
                    final session = attendanceController.sessions[index];
                    return _buildSessionCard(session);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Helper methods for attendance status
  Color _getAttendanceColor(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return Colors.green;
      case AttendanceStatus.late:
        return Colors.orange;
      case AttendanceStatus.absent:
        return Colors.grey;
      case AttendanceStatus.excused:
        return Colors.blue;
    }
  }

  String _getStatusText(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return context.tr('choirPresentLabel');
      case AttendanceStatus.late:
        return context.tr('choirLateLabel');
      case AttendanceStatus.absent:
        return context.tr('choirAbsentLabel');
      case AttendanceStatus.excused:
        return context.tr('attExcused');
    }
  }
}
