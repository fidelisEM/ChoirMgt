import '../../theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../utils/absence_reason.dart';
import '../../utils/app_translations.dart';
import '../../utils/qr_generator.dart';
import '../attendance/attendance_export_screen.dart';
import '../payments/add_payment_screen.dart';
import 'edit_member_screen.dart';
import '../../widgets/page_column.dart';
import '../../utils/member_role_labels.dart';
import '../../models/contribution_model.dart';
import '../../models/models.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../services/attendance_service.dart';
import '../../services/contribution_service.dart';
import '../../services/payment_service.dart';
import '../../utils/contribution_summary.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/member_summaries.dart';
import '../messaging/message_screen.dart';

class MemberDetailScreen extends StatefulWidget {
  const MemberDetailScreen({super.key, required this.member});
  final Map<String, dynamic> member;

  @override
  State<MemberDetailScreen> createState() => _MemberDetailScreenState();
}

class _MemberDetailScreenState extends State<MemberDetailScreen> {
  late Map<String, dynamic> member = Map.of(widget.member);

  /// This member's real records, loaded when the screen opens.
  List<AttendanceModel> _records = [];
  Map<String, String> _sessionTitles = {};
  List<Map<String, dynamic>> _payments = [];
  List<ContributionBalance>? _contributions;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final choirId = (member['choir_id'] ?? '') as String;
    final memberId = (member['id'] ?? '') as String;
    final all = await AttendanceService().getChoirAttendance(choirId);
    final sessions = await AttendanceService().getSessions(choirId);
    final payments = await PaymentService().getMemberPayments(
      memberId: memberId,
    );
    final contributions = await ContributionService().memberBalances(memberId);
    if (!mounted) return;
    setState(() {
      _records = all.where((r) => r.memberId == memberId).toList()
        ..sort((a, b) => b.eventDate.compareTo(a.eventDate));
      _sessionTitles = {for (final x in sessions) x.id: x.title};
      _payments = payments;
      _contributions = contributions;
      _loaded = true;
    });
  }

  String get _currency => _contributions == null || _contributions!.isEmpty
      ? 'TZS'
      : mainCurrency(_contributions!);

  /// Total due, total paid (allocated payments only) and outstanding, with the
  /// monthly and special contributions apart.
  List<Widget> _contributionRows(BuildContext context) {
    final list = _contributions;
    if (list == null) {
      return [
        _buildInfoRow(
          context.tr('ctMemberFigures'),
          context.tr('ctFiguresUnavailable'),
        ),
      ];
    }
    final f = summariseByMember(list, currency: _currency)[member['id']];
    if (f == null || !f.hasAny) {
      return [
        _buildInfoRow(
          context.tr('ctMemberFigures'),
          context.tr('ctNoContributionsForMember'),
        ),
      ];
    }
    String line(ContributionTotals t) =>
        '${formatMoney(t.due, _currency)} / ${formatMoney(t.paid, _currency)} / ${formatMoney(t.outstanding, _currency)}';
    return [
      _buildInfoRow(context.tr('ctTotalDue'), formatMoney(f.due, _currency)),
      _buildInfoRow(context.tr('ctTotalPaid'), formatMoney(f.paid, _currency)),
      _buildInfoRow(
        context.tr('ctOutstanding'),
        formatMoney(f.outstanding, _currency),
      ),
      if (f.monthly.due > 0)
        _buildInfoRow(context.tr('ctMonthly'), line(f.monthly)),
      if (f.special.due > 0)
        _buildInfoRow(context.tr('ctSpecial'), line(f.special)),
      _buildInfoRow('', context.tr('ctColumnsNote')),
    ];
  }

  /// Reads the member again after an edit, so the screen shows what was saved.
  Future<void> _reloadMember() async {
    try {
      final row = await Supabase.instance.client
          .from('choir_members')
          .select(
            '*, users!choir_members_user_id_fkey (id, email, full_name, phone_number)',
          )
          .eq('id', member['id'] as String)
          .single();
      if (mounted) setState(() => member = row);
    } catch (_) {}
    await _loadRecords();
  }

  /// The main role plus any extra ones, e.g. "Leader, Choir Admin".
  String rolesText(BuildContext context) {
    final main = MemberRole.values.firstWhere(
      (role) => role.name == member['role'],
      orElse: () => MemberRole.choir,
    );
    final all = [main, ...extraRolesFromMetadata(member['metadata'])];
    return all.map((role) => memberRoleLabel(context, role)).join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final userData = member['users'];
    final name = userData?['full_name'] ?? context.tr('memberUnknownUser');
    final email = userData?['email'] ?? '';
    final phone = userData?['phone_number'] ?? '';
    final regNumber = member['registration_number'] ?? '';
    final status = member['status'] ?? 'active';
    final joinDate =
        DateTime.tryParse(member['join_date'] ?? '') ?? DateTime.now();
    // Everything this member has paid, whatever it was for. Only what has been
    // allocated to a contribution counts against what they owe.
    final received = _payments
        .where((p) => p['status'] == 'completed')
        .fold<double>(0, (sum, p) => sum + ((p['amount'] ?? 0) as num));
    final totalLateArrivals = _records
        .where((r) => r.status == AttendanceStatus.late)
        .length;
    // Someone who arrived late was there, so they count as attending.
    final totalAttendances = _records.where((r) => r.status.attended).length;
    final totalAbsences = _records.length - totalAttendances;

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        iconTheme: IconThemeData(color: AppColors.gray900),
        foregroundColor: Colors.black,
        actions: [
          if (context.can(ChoirPermission.manageMembers))
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () async {
                final result = await Get.to(
                  () => EditMemberScreen(member: member),
                );
                if (result == true) {
                  await _reloadMember();
                  Get.snackbar(
                    context.tr('memberSuccessTitle'),
                    context.tr('memberProfileUpdateSuccess'),
                  );
                }
              },
            ),
        ],
      ),
      body: PageColumn(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 40,
                        backgroundColor: _getStatusColor(status).withAlpha(50),
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : 'U',
                          style: TextStyle(
                            color: _getStatusColor(status),
                            fontWeight: FontWeight.bold,
                            fontSize: 24,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${context.tr('memberIdLabel')}: $regNumber',
                              style: TextStyle(
                                color: AppColors.gray600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _getStatusColor(status).withAlpha(30),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _statusLabel(context, status),
                                style: TextStyle(
                                  color: _getStatusColor(status),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Contact Information
              _buildSectionCard(
                title: context.tr('memberContactInfoSection'),
                icon: Icons.contact_phone,
                children: [
                  _buildInfoRow(
                    context.tr('memberRolesLabel'),
                    rolesText(context),
                  ),
                  _buildInfoRow(context.tr('email'), email),
                  if (phone.isNotEmpty)
                    _buildInfoRow(context.tr('phone'), phone),
                  _buildInfoRow(
                    context.tr('memberJoinDateLabel'),
                    _formatDate(joinDate),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Financial Information
              _buildSectionCard(
                title: context.tr('memberFinancialInfoSection'),
                icon: Icons.payment,
                children: [
                  ..._contributionRows(context),
                  _buildInfoRow(
                    context.tr('ctReceivedAll'),
                    formatMoney(received, _currency),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Attendance Statistics
              _buildSectionCard(
                title: context.tr('memberAttendanceStatsSection'),
                icon: Icons.check_circle,
                children: [
                  _buildInfoRow(
                    context.tr('memberTotalAttendancesLabel'),
                    totalAttendances.toString(),
                  ),
                  _buildInfoRow(
                    context.tr('memberTotalAbsencesLabel'),
                    totalAbsences.toString(),
                  ),
                  _buildInfoRow(
                    context.tr('memberLateArrivalsLabel'),
                    totalLateArrivals.toString(),
                  ),
                  _buildInfoRow(
                    context.tr('memberAttendanceRateLabel'),
                    '${_calculateAttendanceRate(totalAttendances, totalAbsences).toStringAsFixed(1)}%',
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Quick Actions
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.settings, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            context.tr('quickActions'),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildActionButton(
                            label: context.tr('recordPayment'),
                            icon: Icons.payment,
                            color: Colors.green,
                            onTap: () => Get.to(
                              () => AddPaymentScreen(
                                choirId: member['choir_id'],
                                memberId: member['id'],
                              ),
                            ),
                          ),
                          _buildActionButton(
                            label: context.tr('memberExportAttendanceAction'),
                            icon: Icons.file_download,
                            color: Colors.blue,
                            onTap: () => Get.to(
                              () => AttendanceExportScreen(
                                memberId: member['id'] as String?,
                                memberName: '$name',
                                registrationNumber: '$regNumber',
                                choirId: member['choir_id'] as String?,
                              ),
                            ),
                          ),
                          _buildActionButton(
                            label: context.tr('memberSendMessageAction'),
                            icon: Icons.message,
                            color: Colors.purple,
                            onTap: () {
                              final choir = context
                                  .read<ChoirController>()
                                  .selectedChoir;
                              if (choir == null) return;
                              Get.to(
                                () => MessageScreen(
                                  member: ChoirMemberModel.fromJson(member),
                                  choir: choir,
                                ),
                              );
                            },
                          ),
                          _buildActionButton(
                            label: context.tr('memberViewHistoryAction'),
                            icon: Icons.history,
                            color: Colors.orange,
                            onTap: () => _showMemberHistory(context, member),
                          ),
                          _buildActionButton(
                            label: context.tr('memberShowQrCodeAction'),
                            icon: Icons.qr_code,
                            color: Colors.indigo,
                            onTap: () => _showQRCode(
                              context,
                              name,
                              regNumber,
                              member['choir_id'] ?? '',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // QR Code Section
              const SizedBox(height: 16),
              QRGenerator.buildMemberQRCard(
                fullName: name,
                registrationNumber: regNumber,
                choirId: member['choir_id'] ?? '',
                qrSize: 150,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: AppColors.gray600,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 12),
          // A long value (an email address, say) wraps instead of overflowing.
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: color.withAlpha(30),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  void _showQRCode(
    BuildContext context,
    String fullName,
    String regNumber,
    String choirId,
  ) {
    Get.dialog(
      AlertDialog(
        title: Text(context.tr('memberQrCodeTitle')),
        content: SizedBox(
          width: 250,
          child: QRGenerator.buildMemberQRCard(
            fullName: fullName,
            registrationNumber: regNumber,
            choirId: choirId,
            qrSize: 200,
          ),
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

  String _statusLabel(BuildContext context, String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return context.tr('active');
      case 'inactive':
        return context.tr('inactive');
      case 'suspended':
        return context.tr('choirSuspendedLabel');
      default:
        return status;
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return Colors.green;
      case 'inactive':
        return Colors.orange;
      case 'suspended':
        return Colors.red;
      default:
        return AppColors.gray500;
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  double _calculateAttendanceRate(int attendances, int absences) {
    final total = attendances + absences;
    return total > 0 ? (attendances / total) * 100 : 0.0;
  }

  void _showMemberHistory(BuildContext context, Map<String, dynamic> member) {
    final userData = member['users'];
    final name = userData?['full_name'] ?? context.tr('memberUnknownUser');

    Get.bottomSheet(
      Container(
        height: MediaQuery.of(context).size.height * 0.8,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.gray300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Icon(Icons.history, color: Color(0xFF6366F1)),
                  const SizedBox(width: 12),
                  Text(
                    '$name${context.tr('memberHistorySuffix')}',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.gray800,
                    ),
                  ),
                ],
              ),
            ),

            // History tabs
            Expanded(
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    TabBar(
                      labelColor: const Color(0xFF6366F1),
                      unselectedLabelColor: AppColors.gray500,
                      indicatorColor: const Color(0xFF6366F1),
                      tabs: [
                        Tab(text: context.tr('attendance')),
                        Tab(text: context.tr('payments')),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _buildAttendanceHistory(member),
                          _buildPaymentHistory(member),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
    );
  }

  Widget _empty(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, style: TextStyle(color: AppColors.gray600)),
    ),
  );

  Widget _buildAttendanceHistory(Map<String, dynamic> member) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    if (_records.isEmpty) return _empty(context.tr('memberNoAttendanceYet'));
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _records.length,
      itemBuilder: (context, index) {
        final r = _records[index];
        final status = r.status.name;
        final label = switch (r.status) {
          AttendanceStatus.present => context.tr('choirPresentLabel'),
          AttendanceStatus.late => context.tr('choirLateLabel'),
          AttendanceStatus.absent => context.tr('choirAbsentLabel'),
          AttendanceStatus.excused => [
            context.tr('attExcused'),
            if (r.absenceReason != null)
              absenceReasonLabel(r.absenceReason, context.tr),
          ].join(': '),
        };
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: _getAttendanceStatusColor(status),
              child: Icon(
                _getAttendanceStatusIcon(status),
                color: Colors.white,
                size: 20,
              ),
            ),
            title: Text(
              _sessionTitles[r.sessionId] ?? context.tr('attendance'),
            ),
            subtitle: Text(_formatDate(r.eventDate)),
            trailing: Text(
              label,
              style: TextStyle(
                color: _getAttendanceStatusColor(status),
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaymentHistory(Map<String, dynamic> member) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    if (_payments.isEmpty) return _empty(context.tr('memberNoPaymentsYet'));
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _payments.length,
      itemBuilder: (context, index) {
        final p = _payments[index];
        final date = DateTime.tryParse('${p['payment_date'] ?? ''}')?.toLocal();
        final currency = ((p['currency'] ?? '') as String).isEmpty
            ? 'TZS'
            : p['currency'] as String;
        final description = ((p['description'] ?? '') as String).trim();
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.green,
              child: Icon(Icons.payment, color: Colors.white, size: 20),
            ),
            title: Text(
              description.isEmpty ? '${p['type'] ?? ''}' : description,
            ),
            subtitle: Text(date == null ? '' : _formatDate(date)),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatMoney(((p['amount'] ?? 0) as num).toDouble(), currency),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.green,
                  ),
                ),
                Text(
                  '${p['status'] ?? ''}',
                  style: const TextStyle(fontSize: 12, color: Colors.green),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _getAttendanceStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'present':
        return Colors.green;
      case 'late':
        return Colors.orange;
      case 'absent':
        return Colors.red;
      case 'excused':
        return Colors.blue;
      default:
        return AppColors.gray500;
    }
  }

  IconData _getAttendanceStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'present':
        return Icons.check;
      case 'late':
        return Icons.schedule;
      case 'absent':
        return Icons.close;
      case 'excused':
        return Icons.event_busy;
      default:
        return Icons.help;
    }
  }
}
