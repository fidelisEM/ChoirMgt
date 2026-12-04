import '../utils/report_dates.dart';
import '../utils/attendance_figures.dart';
import '../utils/report_money.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/financial_report_calc.dart';
import '../utils/logger.dart';
import '../utils/paged_query.dart';
import 'contribution_service.dart';

class ReportService {
  factory ReportService() => _instance;
  ReportService._internal();
  static final ReportService _instance = ReportService._internal();

  final SupabaseClient _supabase = Supabase.instance.client;

  // Generate membership report
  Future<Map<String, dynamic>> generateMembershipReport({
    required String choirId,
    DateTime? fromDate,
    DateTime? toDate,
    String? membershipFilter,
  }) async {
    try {
      // Get members data with optional status filter
      var membersQuery = _supabase
          .from('choir_members')
          .select('''
            *,
            users!choir_members_user_id_fkey (
              id,
              full_name,
              email,
              phone_number
            )
          ''')
          .eq('choir_id', choirId);

      // Apply membership filter if specified
      if (membershipFilter != null && membershipFilter != 'all') {
        membersQuery = membersQuery.eq('status', membershipFilter);
      }
      // Deliberately NOT filtered by fromDate/toDate: this is the choir's
      // current roster, not a log of events in a period. A member who
      // joined before the chosen period (or whose join date was never
      // recorded) is still a member today and must still be counted —
      // filtering this by join_date once made a choir with 4 members show
      // only the 2 who happened to join within "this year".

      // Read in pages so a long-running choir is not cut at the server's
      // row limit.
      final members = await fetchAllRows(
        (from, to) => membersQuery.order('id').range(from, to),
      );

      // Calculate statistics
      final totalMembers = members.length;
      final activeMembers = members
          .where((m) => m['status'] == 'active')
          .length;
      final inactiveMembers = members
          .where((m) => m['status'] == 'inactive')
          .length;
      final suspendedMembers = members
          .where((m) => m['status'] == 'suspended')
          .length;

      final totalFees = members.fold<double>(
        0,
        (sum, m) => sum + (m['outstanding_fees'] ?? 0.0),
      );
      final totalPaid = members.fold<double>(
        0,
        (sum, m) => sum + (m['total_paid'] ?? 0.0),
      );

      // What members actually owe, worked out per currency from their
      // contributions (the same figures the Treasurer Report uses), never
      // the stored `outstanding_fees`/`total_paid` columns above: those have
      // no currency of their own and go stale the moment a payment is
      // reversed, corrected or reallocated. Kept separate from 'summary'
      // (which existing exports still read) so nothing else changes.
      final balances = await ContributionService().balanceTotalsByCurrency(
        choirId,
      );
      final byCurrency = {
        for (final entry in balances.entries)
          entry.key: {
            'due': entry.value.due,
            'paid': entry.value.paid,
            'outstanding': entry.value.outstanding,
            'collection_rate': entry.value.due > 0
                ? (entry.value.paid / entry.value.due) * 100
                : 0.0,
          },
      };

      // Group by join date (monthly)
      final membersByMonth = <String, int>{};
      for (final member in members) {
        final joinDate = DateTime.parse(member['join_date']);
        final monthKey =
            '${joinDate.year}-${joinDate.month.toString().padLeft(2, '0')}';
        membersByMonth[monthKey] = (membersByMonth[monthKey] ?? 0) + 1;
      }

      return {
        'report_type': 'membership',
        'choir_id': choirId,
        'generated_at': DateTime.now().toIso8601String(),
        'period_from': fromDate?.toIso8601String(),
        'period_to': toDate?.toIso8601String(),
        'summary': {
          'total_members': totalMembers,
          'active_members': activeMembers,
          'inactive_members': inactiveMembers,
          'suspended_members': suspendedMembers,
          'total_outstanding': totalFees,
          'total_paid': totalPaid,
          'collection_rate': totalFees > 0
              ? (totalPaid / (totalPaid + totalFees)) * 100
              : 0,
        },
        'growth_data': membersByMonth,
        'members': members,
        'currencies': byCurrency.keys.toList()..sort(),
        'by_currency': byCurrency,
      };
    } catch (e) {
      Logger.error('Error generating membership report', e);
      return {};
    }
  }

  // Generate attendance report
  Future<Map<String, dynamic>> generateAttendanceReport({
    required String choirId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      // Get attendance sessions
      Logger.debug('About to query attendance_sessions for choir_id: $choirId');

      var sessionsQuery = _supabase
          .from('attendance_sessions')
          .select()
          .eq('choir_id', choirId);

      // Without this the date pickers on the Reports screen had no effect
      // on the attendance report at all: every session ever recorded was
      // always included regardless of the range picked.
      if (fromDate != null) {
        sessionsQuery = sessionsQuery.gte('date', dateOnly(fromDate));
      }
      if (toDate != null) {
        sessionsQuery = sessionsQuery.lte('date', dateOnly(toDate));
      }

      // Read in pages so a long-running choir is not cut at the server's
      // row limit.
      final sessions = await fetchAllRows(
        (from, to) => sessionsQuery
            .order('date', ascending: false)
            .order('id')
            .range(from, to),
      );

      // Debug: log what we're finding
      Logger.debug('Choir ID: $choirId');
      Logger.debug('Found ${sessions.length} sessions');
      if (sessions.isNotEmpty) {
        Logger.debug('First session: ${sessions[0]}');
      }

      // Get attendance records for these sessions

      final Map<String, List<Map<String, dynamic>>> recordsBySession = {
        for (final session in sessions)
          '${session['id']}': <Map<String, dynamic>>[],
      };
      final int totalSessions = sessions.length;

      // Every session's records in a few requests, not one request each: with
      // many sessions that was a long wait. The ids go in groups so the
      // address stays short, and the groups are read together.
      const idsPerRequest = 100;
      final ids = recordsBySession.keys.toList();
      final fetched = await Future.wait([
        for (var i = 0; i < ids.length; i += idsPerRequest)
          fetchAllRows(
            (from, to) => _supabase
                .from('attendance_records')
                .select('''
                  *,
                  choir_members!attendance_records_member_id_fkey (
                    registration_number,
                    users!choir_members_user_id_fkey (
                      id,
                      full_name
                    )
                  )
                ''')
                .inFilter(
                  'session_id',
                  ids.skip(i).take(idsPerRequest).toList(),
                )
                .order('id')
                .range(from, to),
          ),
      ]);
      for (final record in fetched.expand((rows) => rows)) {
        recordsBySession['${record['session_id']}']?.add(record);
      }

      // One rate for the whole period, from every mark together, the same
      // way the Attendance screen and the dashboard work it out. A session
      // with nothing recorded has no marks, so it is neither for nor against.
      var pooled = const AttendanceCounts();
      for (final records in recordsBySession.values) {
        for (final r in records) {
          final s = r['status'];
          pooled =
              pooled +
              AttendanceCounts(
                present: s == 'present' ? 1 : 0,
                late: s == 'late' ? 1 : 0,
                absent: s == 'absent' ? 1 : 0,
                excused: s == 'excused' ? 1 : 0,
              );
        }
      }
      final avgAttendanceRate = pooled.rate ?? 0.0;

      // Member attendance summary
      final memberAttendance = <String, Map<String, dynamic>>{};

      for (final session in sessions) {
        final records = recordsBySession[session['id']] ?? [];
        for (final record in records) {
          final memberId = record['member_id'];
          final memberData = record['choir_members'];

          if (memberAttendance.containsKey(memberId)) {
            memberAttendance[memberId]!['total_sessions'] += 1;
            if (record['status'] == 'present') {
              memberAttendance[memberId]!['present'] += 1;
            } else if (record['status'] == 'late') {
              memberAttendance[memberId]!['late'] += 1;
            } else if (record['status'] == 'excused') {
              memberAttendance[memberId]!['excused'] += 1;
            } else {
              memberAttendance[memberId]!['absent'] += 1;
            }
          } else {
            memberAttendance[memberId] = {
              'member_data': memberData,
              'total_sessions': 1,
              'present': record['status'] == 'present' ? 1 : 0,
              'late': record['status'] == 'late' ? 1 : 0,
              'absent': record['status'] == 'absent' ? 1 : 0,
              'excused': record['status'] == 'excused' ? 1 : 0,
            };
          }
        }
      }

      // Calculate individual attendance rates
      memberAttendance.forEach((memberId, data) {
        final attendanceCount = data['present'] + data['late'];
        data['attendance_rate'] =
            (attendanceCount / data['total_sessions']) * 100;
      });

      // Event type breakdown
      final eventTypeBreakdown = <String, int>{};
      for (final session in sessions) {
        final eventType = session['event_type'] ?? 'other';
        eventTypeBreakdown[eventType] =
            (eventTypeBreakdown[eventType] ?? 0) + 1;
      }

      return {
        'report_type': 'attendance',
        'choir_id': choirId,
        'generated_at': DateTime.now().toIso8601String(),
        'period_from': fromDate?.toIso8601String(),
        'period_to': toDate?.toIso8601String(),
        'summary': {
          'total_sessions': totalSessions,
          'avg_attendance_rate': avgAttendanceRate,
          'event_type_breakdown': eventTypeBreakdown,
        },
        'sessions': sessions,
        'member_attendance': memberAttendance,
        'records_by_session': recordsBySession,
      };
    } catch (e) {
      Logger.error('Error generating attendance report', e);
      return {};
    }
  }

  // Generate financial report
  Future<Map<String, dynamic>> generateFinancialReport({
    required String choirId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      // Get payments data
      var paymentsQuery = _supabase
          .from('payments')
          .select('''
            *,
            choir_members!payments_member_id_fkey (
              registration_number,
              users!choir_members_user_id_fkey (
                id,
                full_name
              )
            )
          ''')
          .eq('choir_id', choirId);

      if (fromDate != null) {
        paymentsQuery = paymentsQuery.gte(
          'payment_date',
          periodStart(fromDate),
        );
      }
      if (toDate != null) {
        paymentsQuery = paymentsQuery.lt(
          'payment_date',
          periodEndExclusive(toDate),
        );
      }

      // Read in pages so a long period is not cut at the server's row limit.
      final payments = await fetchAllRows(
        (from, to) => paymentsQuery
            .order('payment_date', ascending: false)
            .order('id')
            .range(from, to),
      );

      // Calculate totals
      double totalAmount = 0.0;
      double completedAmount = 0.0;
      double pendingAmount = 0.0;
      double refundedAmount = 0.0;

      final typeBreakdown = <String, double>{};
      final methodBreakdown = <String, double>{};
      final monthlyBreakdown = <String, double>{};

      for (final payment in payments) {
        final amount = payment['amount'].toDouble();
        final status = payment['status'] as String;
        final type = payment['type'] as String;
        final method = payment['method'] as String;

        totalAmount += amount;

        switch (status) {
          case 'completed':
            completedAmount += amount;
            break;
          case 'pending':
            pendingAmount += amount;
            break;
          case 'refunded':
            refundedAmount += amount;
            break;
        }

        // Type breakdown
        typeBreakdown[type] = (typeBreakdown[type] ?? 0.0) + amount;

        // Method breakdown
        methodBreakdown[method] = (methodBreakdown[method] ?? 0.0) + amount;

        // Monthly breakdown
        final paymentDate = DateTime.parse(payment['payment_date']);
        final monthKey =
            '${paymentDate.year}-${paymentDate.month.toString().padLeft(2, '0')}';
        monthlyBreakdown[monthKey] =
            (monthlyBreakdown[monthKey] ?? 0.0) + amount;
      }

      // Get outstanding fees, read in pages for the same reason as above.
      final outstandingResponse = await fetchAllRows(
        (from, to) => _supabase
            .from('choir_members')
            .select('id, outstanding_fees')
            .eq('choir_id', choirId)
            .gt('outstanding_fees', 0)
            .order('id')
            .range(from, to),
      );

      final totalOutstanding = outstandingResponse.fold<double>(
        0,
        (sum, member) => sum + (member['outstanding_fees'] ?? 0.0),
      );

      // Top paying members
      final memberPayments = <String, double>{};
      for (final payment in payments) {
        final memberId = payment['member_id'];
        if (payment['status'] == 'completed') {
          memberPayments[memberId] =
              (memberPayments[memberId] ?? 0.0) + payment['amount'];
        }
      }

      final topPayers = memberPayments.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      // The figures above add every payment together regardless of its
      // currency, which is only correct for a choir that has only ever used
      // one. Group the same payments by currency as well, so a choir that
      // has taken more than one is never shown a single mixed total. Kept
      // apart from 'summary'/'breakdowns'/'top_payers' above (which existing
      // exports still read) so nothing else changes; the Reports screens
      // read this instead.
      final balances = await ContributionService().balanceTotalsByCurrency(
        choirId,
      );
      final byCurrency = financialsByCurrency(payments, balances);

      return {
        'report_type': 'financial',
        'choir_id': choirId,
        'generated_at': DateTime.now().toIso8601String(),
        'period_from': fromDate?.toIso8601String(),
        'period_to': toDate?.toIso8601String(),
        'summary': {
          'total_amount': totalAmount,
          'completed_amount': completedAmount,
          'pending_amount': pendingAmount,
          'refunded_amount': refundedAmount,
          'total_outstanding': totalOutstanding,
          'collection_rate': (totalAmount > 0)
              ? (completedAmount / totalAmount) * 100
              : 0,
        },
        'breakdowns': {
          'by_type': typeBreakdown,
          'by_method': methodBreakdown,
          'by_month': monthlyBreakdown,
        },
        'top_payers': topPayers.take(10).toList(),
        'payments': payments,
        'currencies': byCurrency.keys.toList()..sort(),
        'by_currency': byCurrency,
      };
    } catch (e) {
      Logger.error('Error generating financial report', e);
      return {};
    }
  }

  // Generate comprehensive choir report
  Future<Map<String, dynamic>> generateChoirOverviewReport({
    required String choirId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      // The three reports do not depend on each other, so they load together.
      final parts = await Future.wait<Object?>([
        generateMembershipReport(
          choirId: choirId,
          fromDate: fromDate,
          toDate: toDate,
        ),
        generateAttendanceReport(
          choirId: choirId,
          fromDate: fromDate,
          toDate: toDate,
        ),
        generateFinancialReport(
          choirId: choirId,
          fromDate: fromDate,
          toDate: toDate,
        ),
        // The choir's own details.
        _supabase.from('choirs').select().eq('id', choirId),
      ]);
      final membershipData = parts[0] as Map<String, dynamic>;
      final attendanceData = parts[1] as Map<String, dynamic>;
      final financialData = parts[2] as Map<String, dynamic>;
      final choirQuery = parts[3] as List;

      if (choirQuery.isEmpty) {
        throw Exception('Choir not found with ID: $choirId');
      }

      final choirResponse = choirQuery.first;

      return {
        'report_type': 'choir_overview',
        'choir_id': choirId,
        'choir_info': choirResponse,
        'generated_at': DateTime.now().toIso8601String(),
        'period_from': fromDate?.toIso8601String(),
        'period_to': toDate?.toIso8601String(),
        'membership': membershipData['summary'],
        'attendance': attendanceData['summary'],
        'financial': financialData['summary'],
        'currencies': {
          ...(membershipData['currencies'] as List? ?? const []),
          ...(financialData['currencies'] as List? ?? const []),
        }.toList()..sort(),
        'detailed_data': {
          'membership': membershipData,
          'attendance': attendanceData,
          'financial': financialData,
        },
      };
    } catch (e) {
      Logger.error('Error generating choir overview report', e);
      return {};
    }
  }

  // Export report data to CSV format
  String exportToCSV(Map<String, dynamic> reportData, String reportType) {
    try {
      switch (reportType) {
        case 'membership':
          return _exportMembershipToCSV(reportData);
        case 'attendance':
          return _exportAttendanceToCSV(reportData);
        case 'financial':
          return _exportFinancialToCSV(reportData);
        default:
          return '';
      }
    } catch (e) {
      Logger.error('Error exporting to CSV', e);
      return '';
    }
  }

  String _exportMembershipToCSV(Map<String, dynamic> data) {
    final members = data['members'] as List<Map<String, dynamic>>? ?? [];
    final csv = StringBuffer();

    // Header
    csv.writeln('Registration Number,Full Name,Email,Phone,Status,Join Date');

    // Data rows
    for (final member in members) {
      final userData = member['users'] ?? {};
      csv.writeln(
        [
          member['registration_number'] ?? '',
          userData['full_name'] ?? '',
          userData['email'] ?? '',
          userData['phone_number'] ?? '',
          member['status'] ?? '',
          member['join_date'] ?? '',
        ].join(','),
      );
    }

    final money = membershipMoney(data);
    if (money.isNotEmpty) {
      csv.writeln('');
      csv.writeln('Currency,Figure,Value');
      for (final b in money) {
        for (final r in b.rows) {
          csv.writeln('${b.currency},${r.label},${b.text(r)}');
        }
      }
    }

    return csv.toString();
  }

  String _exportAttendanceToCSV(Map<String, dynamic> data) {
    final memberAttendance =
        data['member_attendance'] as Map<String, dynamic>? ?? {};
    final csv = StringBuffer();

    // Header
    csv.writeln(
      'Member Name,Registration Number,Total Sessions,Present,Late,Absent,Excused,Attendance Rate',
    );

    // Data rows
    memberAttendance.forEach((memberId, attendance) {
      final memberData = attendance['member_data'] ?? {};
      final userData = memberData['users'] ?? {};

      csv.writeln(
        [
          userData['full_name'] ?? '',
          memberData['registration_number'] ?? '',
          attendance['total_sessions'] ?? 0,
          attendance['present'] ?? 0,
          attendance['late'] ?? 0,
          attendance['absent'] ?? 0,
          attendance['excused'] ?? 0,
          '${(attendance['attendance_rate'] ?? 0).toStringAsFixed(1)}%',
        ].join(','),
      );
    });

    return csv.toString();
  }

  String _exportFinancialToCSV(Map<String, dynamic> data) {
    final payments = data['payments'] as List<Map<String, dynamic>>? ?? [];
    final csv = StringBuffer();

    // Header
    csv.writeln(
      'Payment Date,Member Name,Registration Number,Amount,Currency,Type,Method,Status,Reference',
    );

    // Data rows
    for (final payment in payments) {
      final memberData = payment['choir_members'] ?? {};
      final userData = memberData['users'] ?? {};

      csv.writeln(
        [
          payment['payment_date'] ?? '',
          userData['full_name'] ?? '',
          memberData['registration_number'] ?? '',
          payment['amount'] ?? 0,
          paymentCurrency(payment),
          payment['type'] ?? '',
          payment['method'] ?? '',
          payment['status'] ?? '',
          payment['reference'] ?? '',
        ].join(','),
      );
    }

    final money = financialMoney(data);
    if (money.isNotEmpty) {
      csv.writeln('');
      csv.writeln('Currency,Figure,Value');
      for (final b in money) {
        for (final r in b.rows) {
          csv.writeln('${b.currency},${r.label},${b.text(r)}');
        }
      }
    }

    return csv.toString();
  }

  // Get dashboard statistics
  Future<Map<String, dynamic>> getDashboardStats(String choirId) async {
    try {
      // Get recent stats (last 30 days)
      final thirtyDaysAgo = DateTime.now().subtract(const Duration(days: 30));

      // Get trends
      final sixtyDaysAgo = DateTime.now().subtract(const Duration(days: 60));

      // The two periods do not depend on each other.
      final periods = await Future.wait([
        generateChoirOverviewReport(choirId: choirId, fromDate: thirtyDaysAgo),
        generateChoirOverviewReport(
          choirId: choirId,
          fromDate: sixtyDaysAgo,
          toDate: thirtyDaysAgo,
        ),
      ]);
      final overview = periods[0];
      final previousPeriod = periods[1];

      return {
        'current_period': overview,
        'previous_period': previousPeriod,
        'generated_at': DateTime.now().toIso8601String(),
      };
    } catch (e) {
      Logger.error('Error getting dashboard stats', e);
      return {};
    }
  }
}
