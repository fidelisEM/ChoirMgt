import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../services/my_records_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/absence_reason.dart';
import '../../utils/app_translations.dart';
import '../../utils/member_summaries.dart';
import '../../widgets/page_column.dart';
import '../../controllers/choir_controller.dart';
import '../../models/models.dart';
import '../../widgets/request_dialog.dart';
import '../../widgets/ui_kit.dart';

/// A member's own attendance: the totals and every event recorded for them.
class MyAttendanceScreen extends StatefulWidget {
  const MyAttendanceScreen({super.key});

  @override
  State<MyAttendanceScreen> createState() => _MyAttendanceScreenState();
}

class _MyAttendanceScreenState extends State<MyAttendanceScreen> {
  late Future<List<Map<String, dynamic>>> _rows;

  @override
  void initState() {
    super.initState();
    _rows = _load();
  }

  Future<List<Map<String, dynamic>>> _load() {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    return MyRecordsService().attendance(userId);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _rows = next);
    await next;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('portalMyAttendance'))),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _rows,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snapshot.data ?? const [];
              final summary = AttendanceSummary.fromRows(rows);
              // selectedChoir is only set by leader-only screens; fall back
              // to the member's own choir so a reported-attendance request
              // isn't saved with no choir and left unanswerable.
              final choirs = context.read<ChoirController>();
              final choirId =
                  choirs.selectedChoir?.id ??
                  (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    AttendanceStats(summary: summary),
                    const SizedBox(height: 20),
                    Text(
                      context.tr('portalAttendanceHistory'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.gray800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (rows.isEmpty)
                      EmptyState(
                        icon: Icons.fact_check_outlined,
                        text: context.tr('portalAttendanceNone'),
                      ),
                    for (final row in rows)
                      _AttendanceTile(
                        row: row,
                        onReport: () => showRequestDialog(
                          context,
                          title: context.tr('reqReportAttendance'),
                          hint: context.tr('reqReportAttendanceHint'),
                          type: MemberRequestType.attendanceCorrection,
                          choirId: choirId,
                          refId: row['id'] as String?,
                          subject:
                              ((row['attendance_sessions'] as Map?)?['title'] ??
                                      '')
                                  as String,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Rate, present, late and absent counts for one member.
class AttendanceStats extends StatelessWidget {
  const AttendanceStats({super.key, required this.summary});

  final AttendanceSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                '${summary.rate.round()}%',
                style: const TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.tr('portalAttendanceRate'),
                  style: const TextStyle(color: AppColors.gray500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: summary.rate / 100,
              minHeight: 8,
              backgroundColor: AppColors.gray400.withValues(alpha: 0.2),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Count(
                label: context.tr('portalPresent'),
                value: summary.present,
                color: AppColors.success,
              ),
              _Count(
                label: context.tr('portalLate'),
                value: summary.late,
                color: AppColors.warning,
              ),
              _Count(
                label: context.tr('portalAbsent'),
                value: summary.absent,
                color: AppColors.error,
              ),
              _Count(
                label: context.tr('attExcused'),
                value: summary.excused,
                color: AppColors.info,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: AppColors.gray500, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _AttendanceTile extends StatelessWidget {
  const _AttendanceTile({required this.row, required this.onReport});

  final Map<String, dynamic> row;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final session = row['attendance_sessions'] as Map<String, dynamic>?;
    final date = DateTime.tryParse((session?['date'] ?? '') as String);
    final title = (session?['title'] ?? '') as String;
    final status = (row['status'] ?? 'absent') as String;
    final (label, color) = switch (status) {
      'present' => (context.tr('portalPresent'), AppColors.success),
      'late' => (context.tr('portalLate'), AppColors.warning),
      'excused' => (context.tr('attExcused'), AppColors.info),
      _ => (context.tr('portalAbsent'), AppColors.error),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? context.tr('portalEvent') : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray800,
                  ),
                ),
                if (row['absence_reason'] != null)
                  Text(
                    absenceReasonLabel(
                      row['absence_reason'] as String,
                      context.tr,
                    ),
                    style: const TextStyle(color: AppColors.info, fontSize: 13),
                  ),
                if (date != null)
                  Text(
                    DateFormat.yMMMEd().format(date),
                    style: const TextStyle(
                      color: AppColors.gray500,
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr('reqReportProblem'),
            icon: const Icon(Icons.flag_outlined, size: 20),
            color: AppColors.gray400,
            onPressed: onReport,
          ),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(16),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ],
);
