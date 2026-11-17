import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../controllers/report_controller.dart';
import '../../theme/music_library_theme.dart';
import '../../utils/app_translations.dart';
import '../../utils/helpers.dart';
import '../../utils/responsive_utils.dart';
import 'report_detail_screen.dart';
import '../../widgets/page_column.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime? _fromDate;
  DateTime? _toDate;
  bool _isLoadingChoirs = false;
  String _membershipFilter = 'all'; // all, active, inactive, suspended

  List<Map<String, dynamic>> _reportTypes(BuildContext context) => [
    {
      'type': 'membership',
      'title': context.tr('reportMembershipReportTitle'),
      'description': context.tr('reportMembershipReportDescription'),
      'icon': Icons.people,
      'color': MusicLibraryColors.primary,
    },
    {
      'type': 'attendance',
      'title': context.tr('reportAttendanceReportTitle'),
      'description': context.tr('reportAttendanceReportDescription'),
      'icon': Icons.check_circle,
      'color': MusicLibraryColors.success,
    },
    {
      'type': 'financial',
      'title': context.tr('reportFinancialReportTitle'),
      'description': context.tr('reportFinancialReportDescription'),
      'icon': Icons.attach_money,
      'color': MusicLibraryColors.warning,
    },
    {
      'type': 'overview',
      'title': context.tr('reportChoirOverviewTitle'),
      'description': context.tr('reportChoirOverviewDescription'),
      'icon': Icons.analytics,
      'color': MusicLibraryColors.midiAccent,
    },
  ];

  @override
  void initState() {
    super.initState();

    // Set default date range (last 6 months to capture test data)
    _toDate = DateTime.now();
    _fromDate = _toDate!.subtract(const Duration(days: 180));

    // Load choirs on init
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadChoirs();
    });
  }

  Future<void> _loadChoirs() async {
    setState(() => _isLoadingChoirs = true);
    try {
      final choirController = Provider.of<ChoirController>(
        context,
        listen: false,
      );
      final authController = Provider.of<AuthController>(
        context,
        listen: false,
      );

      if (authController.currentUser != null) {
        if (authController.currentUser!.isAdmin) {
          await choirController.loadChoirs(adminView: true);
        } else {
          await choirController.loadChoirs(
            userId: authController.currentUser!.id,
            adminView: false,
          );
        }
      }
    } catch (e) {
      Helpers.showErrorSnackbar('Failed to load choirs: $e');
    } finally {
      setState(() => _isLoadingChoirs = false);
    }
  }

  // Flutter's built-in range calendar is hard to theme cleanly and looks
  // cramped once constrained to a compact size. Two separate single-date
  // pickers are simpler, size themselves sensibly, and are easy to theme
  // to match the rest of the app.
  ThemeData _datePickerTheme(BuildContext context) {
    return Theme.of(context).copyWith(
      colorScheme: Theme.of(context).colorScheme.copyWith(
        primary: MusicLibraryColors.primary,
        onPrimary: Colors.white,
        surface: MusicLibraryColors.card,
        onSurface: MusicLibraryColors.textPrimary,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Future<void> _selectFromDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 2)),
      lastDate: _toDate ?? DateTime.now(),
      initialDate:
          _fromDate ?? DateTime.now().subtract(const Duration(days: 30)),
      builder: (context, child) =>
          Theme(data: _datePickerTheme(context), child: child!),
    );
    if (picked != null) {
      setState(() => _fromDate = picked);
    }
  }

  Future<void> _selectToDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate:
          _fromDate ?? DateTime.now().subtract(const Duration(days: 365 * 2)),
      lastDate: DateTime.now(),
      initialDate: _toDate ?? DateTime.now(),
      builder: (context, child) =>
          Theme(data: _datePickerTheme(context), child: child!),
    );
    if (picked != null) {
      setState(() => _toDate = picked);
    }
  }

  void _generateReport(String reportType) async {
    final choirController = Provider.of<ChoirController>(
      context,
      listen: false,
    );

    if (choirController.selectedChoir == null) {
      Helpers.showErrorSnackbar(context.tr('reportPleaseSelectChoirFirst'));
      return;
    }

    final choirId = choirController.selectedChoir!.id;
    final reportController = Provider.of<ReportController>(
      context,
      listen: false,
    );

    // Resolve translated strings before any async gap so we don't touch
    // BuildContext after an await.
    final noDataMessage = context.tr('reportNoDataAvailable');
    final failedGeneratePrefix = context.tr('reportFailedGenerate');

    // Show loading dialog
    Get.dialog(
      const Center(child: CircularProgressIndicator()),
      barrierDismissible: false,
    );

    try {
      switch (reportType) {
        case 'membership':
          await reportController.generateMembershipReport(
            choirId: choirId,
            fromDate: _fromDate,
            toDate: _toDate,
            membershipFilter: _membershipFilter,
          );
          break;
        case 'attendance':
          await reportController.generateAttendanceReport(
            choirId: choirId,
            fromDate: _fromDate,
            toDate: _toDate,
          );
          break;
        case 'financial':
          await reportController.generateFinancialReport(
            choirId: choirId,
            fromDate: _fromDate,
            toDate: _toDate,
          );
          break;
        case 'overview':
          await reportController.generateChoirOverviewReport(
            choirId: choirId,
            fromDate: _fromDate,
            toDate: _toDate,
          );
          break;
        case 'comprehensive':
          await reportController.generateChoirOverviewReport(
            choirId: choirId,
            fromDate: _fromDate,
            toDate: _toDate,
          );
          break;
        case 'trends':
          // For trends, we'll generate a membership report with historical data
          await reportController.generateMembershipReport(
            choirId: choirId,
            fromDate:
                _fromDate ?? DateTime.now().subtract(const Duration(days: 365)),
            toDate: _toDate,
            membershipFilter: _membershipFilter,
          );
          break;
        case 'export':
          // For export, generate overview report and then show export options
          await reportController.generateChoirOverviewReport(
            choirId: choirId,
            fromDate: _fromDate,
            toDate: _toDate,
          );
          break;
        default:
          throw Exception('Unknown report type: $reportType');
      }

      // Hide loading
      Get.back();

      if (reportController.hasReportData) {
        if (reportType == 'export') {
          // For export, show export options instead of navigating to detail screen
          _showExportOptions(reportController);
        } else {
          // Navigate to report details screen
          Get.to(
            () => ReportDetailScreen(
              reportType: reportType,
              reportData: reportController.currentReport,
            ),
          );
        }
      } else {
        Helpers.showErrorSnackbar(noDataMessage);
      }
    } catch (e) {
      // Hide loading
      if (Get.isDialogOpen ?? false) {
        Get.back();
      }
      Helpers.showErrorSnackbar('$failedGeneratePrefix: $e');
    }
  }

  Widget _buildChoirSelection(ChoirController choirController) {
    if (_isLoadingChoirs) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: MusicLibraryColors.background,
          border: Border.all(color: MusicLibraryColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: MusicLibraryColors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              context.tr('reportLoadingChoirs'),
              style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
            ),
          ],
        ),
      );
    }

    if (choirController.choirs.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: MusicLibraryColors.background,
          border: Border.all(color: MusicLibraryColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: MusicLibraryColors.warning),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.tr('reportNoChoirsAvailable'),
                style: mlText(size: 13),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: MusicLibraryColors.primary,
              ),
              onPressed: _loadChoirs,
              child: Text(context.tr('retry')),
            ),
          ],
        ),
      );
    }

    return DropdownButtonFormField<String>(
      initialValue: choirController.selectedChoir?.id,
      style: mlText(size: 14),
      decoration: InputDecoration(
        labelText: context.tr('reportSelectChoirLabel'),
        labelStyle: mlText(size: 13, color: MusicLibraryColors.textSecondary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        prefixIcon: const Icon(
          Icons.music_note,
          color: MusicLibraryColors.textSecondary,
        ),
        filled: true,
        fillColor: MusicLibraryColors.background,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        isDense: true,
      ),
      isExpanded: true,
      items: choirController.choirs.map((choir) {
        return DropdownMenuItem<String>(
          value: choir.id,
          child: Text(choir.name),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) {
          final selectedChoir = choirController.choirs.firstWhere(
            (c) => c.id == value,
          );
          choirController.selectChoir(selectedChoir);
        }
      },
      validator: (value) =>
          value == null ? context.tr('reportPleaseSelectChoir') : null,
    );
  }

  Widget _buildDateRangeField() {
    return Row(
      children: [
        Expanded(
          child: _buildDateField(
            label: context.tr('reportFromLabel'),
            date: _fromDate,
            onTap: _selectFromDate,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildDateField(
            label: context.tr('reportToLabel'),
            date: _toDate,
            onTap: _selectToDate,
          ),
        ),
      ],
    );
  }

  Widget _buildDateField({
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: MusicLibraryColors.background,
          border: Border.all(color: MusicLibraryColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today,
              size: 15,
              color: MusicLibraryColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: mlText(
                      size: 9,
                      color: MusicLibraryColors.textSecondary,
                    ),
                  ),
                  Text(
                    date != null
                        ? DateFormat('MMM dd, yyyy').format(date)
                        : context.tr('select'),
                    style: mlText(size: 12, weight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMembershipFilter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('reportMembershipFilterLabel'),
          style: mlText(size: 13, weight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            _buildFilterChip(context.tr('reportAllMembersFilter'), 'all'),
            _buildFilterChip(context.tr('active'), 'active'),
            _buildFilterChip(context.tr('inactive'), 'inactive'),
            _buildFilterChip(context.tr('reportSuspendedFilter'), 'suspended'),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _membershipFilter == value;
    return FilterChip(
      selected: isSelected,
      label: Text(
        label,
        style: mlText(
          size: 12,
          weight: FontWeight.w600,
          color: isSelected
              ? MusicLibraryColors.primary
              : MusicLibraryColors.textSecondary,
        ),
      ),
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _membershipFilter = value;
          });
        }
      },
      backgroundColor: MusicLibraryColors.card,
      selectedColor: MusicLibraryColors.primary.withValues(alpha: 0.08),
      checkmarkColor: MusicLibraryColors.primary,
      side: BorderSide(
        color: isSelected
            ? MusicLibraryColors.primary
            : MusicLibraryColors.border,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MusicLibraryColors.background,
      appBar: AppBar(
        title: Text(
          context.tr('reportScreenTitle'),
          style: mlText(size: 17, weight: FontWeight.w700),
        ),
        backgroundColor: MusicLibraryColors.card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: MusicLibraryColors.textPrimary,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: MusicLibraryColors.backgroundGradient,
        ),
        child: PageColumn(
          child: Consumer3<ReportController, ChoirController, AuthController>(
            builder:
                (
                  context,
                  reportController,
                  choirController,
                  authController,
                  child,
                ) {
                  return Column(
                    children: [
                      // Controls
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: ResponsiveUtils.isMobile(context)
                              ? 16
                              : 160,
                          vertical: 24,
                        ),
                        decoration: const BoxDecoration(
                          color: MusicLibraryColors.card,
                          border: Border(
                            bottom: BorderSide(
                              color: MusicLibraryColors.border,
                            ),
                          ),
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (ResponsiveUtils.isMobile(context)) ...[
                                _buildChoirSelection(choirController),
                                const SizedBox(height: 16),
                                _buildDateRangeField(),
                              ] else
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: _buildChoirSelection(
                                        choirController,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(child: _buildDateRangeField()),
                                  ],
                                ),

                              // Membership filter (only show if choir is selected)
                              if (choirController.selectedChoir != null) ...[
                                const SizedBox(height: 16),
                                _buildMembershipFilter(),
                              ],
                            ],
                          ),
                        ),
                      ),

                      // Report types grid
                      Expanded(
                        child: choirController.selectedChoir == null
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.analytics_outlined,
                                      size: 56,
                                      color: MusicLibraryColors.textSecondary,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      context.tr('reportSelectChoirPrompt'),
                                      style: mlText(
                                        size: 16,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      context.tr('reportChooseChoirHint'),
                                      style: mlText(
                                        size: 13,
                                        color: MusicLibraryColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: ResponsiveUtils.isMobile(context)
                                      ? 16
                                      : 160,
                                  vertical: 24,
                                ),
                                child: GridView.builder(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount:
                                            ResponsiveUtils.isMobile(context)
                                            ? 2
                                            : 4,
                                        childAspectRatio:
                                            ResponsiveUtils.isMobile(context)
                                            ? 1.2
                                            : 1.1,
                                        crossAxisSpacing: 16,
                                        mainAxisSpacing: 16,
                                      ),
                                  itemCount: _reportTypes(context).length,
                                  itemBuilder: (context, index) {
                                    final reportType = _reportTypes(
                                      context,
                                    )[index];
                                    final Color color =
                                        reportType['color'] as Color;
                                    return Material(
                                      color: color.withValues(alpha: 0.05),
                                      borderRadius: BorderRadius.circular(12),
                                      child: InkWell(
                                        onTap: () =>
                                            _generateReport(reportType['type']),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                          padding: const EdgeInsets.all(16),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: color.withValues(
                                                alpha: 0.2,
                                              ),
                                            ),
                                          ),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                reportType['icon'],
                                                size: 32,
                                                color: color,
                                              ),
                                              const SizedBox(height: 10),
                                              Text(
                                                reportType['title'],
                                                style: mlText(
                                                  size: 14,
                                                  weight: FontWeight.w700,
                                                ),
                                                textAlign: TextAlign.center,
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                reportType['description'],
                                                style: mlText(
                                                  size: 11,
                                                  color: MusicLibraryColors
                                                      .textSecondary,
                                                ),
                                                textAlign: TextAlign.center,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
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

  void _showExportOptions(ReportController reportController) {
    showModalBottomSheet(
      context: context,
      backgroundColor: MusicLibraryColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr('reportExportOptionsTitle'),
              style: mlText(size: 17, weight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            _buildExportTile(
              icon: Icons.picture_as_pdf,
              color: MusicLibraryColors.danger,
              title: context.tr('reportExportAsPdf'),
              subtitle: context.tr('reportGeneratePdfSubtitle'),
              onTap: () {
                Navigator.pop(context);
                _exportReport('pdf', reportController);
              },
            ),
            _buildExportTile(
              icon: Icons.table_chart,
              color: MusicLibraryColors.success,
              title: context.tr('reportExportAsExcel'),
              subtitle: context.tr('reportGenerateExcelSubtitle'),
              onTap: () {
                Navigator.pop(context);
                _exportReport('excel', reportController);
              },
            ),
            _buildExportTile(
              icon: Icons.text_snippet,
              color: MusicLibraryColors.primary,
              title: context.tr('reportExportAsCsv'),
              subtitle: context.tr('reportGenerateCsvSubtitle'),
              onTap: () {
                Navigator.pop(context);
                _exportReport('csv', reportController);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExportTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(title, style: mlText(size: 14, weight: FontWeight.w600)),
        subtitle: Text(
          subtitle,
          style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
        ),
        onTap: onTap,
      ),
    );
  }

  Future<void> _exportReport(
    String format,
    ReportController reportController,
  ) async {
    try {
      // Navigate to the detail screen with export actions
      final reportData = reportController.currentReport;
      if (reportData.isEmpty) {
        Helpers.showErrorSnackbar(context.tr('reportNoReportDataAvailable'));
        return;
      }

      Get.to(
        () =>
            ReportDetailScreen(reportType: 'overview', reportData: reportData),
      );
    } catch (e) {
      Helpers.showErrorSnackbar('${context.tr('reportExportFailed')}: $e');
    }
  }
}
