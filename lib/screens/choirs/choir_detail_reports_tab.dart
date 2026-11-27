// ignore_for_file: invalid_use_of_protected_member
part of 'choir_detail_screen.dart';

/// The reports tab: the reports and exporting them.
extension _ChoirDetailReports on _ChoirDetailScreenState {
  Widget _buildReportsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildRangePicker(),
          const SizedBox(height: 16),
          _buildQuickReportsSection(),
          const SizedBox(height: 16),
          _buildDetailedReportsSection(),
        ],
      ),
    );
  }

  Widget _buildRangePicker() {
    const choices = [30, 90, 180, 365];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          context.tr('choirReportPeriodLabel'),
          style: mlText(size: 13, color: MusicLibraryColors.textSecondary),
        ),
        for (final days in choices)
          ChoiceChip(
            label: Text(
              context.tr('choirReportDays').replaceAll('{n}', '$days'),
            ),
            selected: _reportDays == days,
            onSelected: (_) => setState(() => _reportDays = days),
          ),
      ],
    );
  }

  Widget _buildQuickReportsSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('choirQuickReportsLabel'),
            style: mlText(size: 15, weight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            // A fixed height, not an aspect ratio: with a ratio the tile
            // shrinks with the screen width while its text does not.
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: ResponsiveUtils.isMobile(context) ? 2 : 4,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 124,
            ),
            children: [
              _buildReportCard(
                title: context.tr('choirMembershipLabel'),
                subtitle: context.tr('choirMemberAnalyticsLabel'),
                icon: Icons.people,
                color: MusicLibraryColors.primary,
                onTap: () => _navigateToReport('membership'),
              ),
              _buildReportCard(
                title: context.tr('attendance'),
                subtitle: context.tr('choirAttendanceReportsLabel'),
                icon: Icons.fact_check,
                color: MusicLibraryColors.success,
                onTap: () => _navigateToReport('attendance'),
              ),
              _buildReportCard(
                title: context.tr('payments'),
                subtitle: context.tr('choirFinancialReportsLabel'),
                icon: Icons.payment,
                color: MusicLibraryColors.midiAccent,
                onTap: () => _navigateToReport('payments'),
              ),
              _buildReportCard(
                title: context.tr('choirActivitiesLabel'),
                subtitle: context.tr('choirActivitySummaryLabel'),
                icon: Icons.event,
                color: MusicLibraryColors.warning,
                onTap: () => _navigateToReport('activities'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedReportsSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: MusicLibraryColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MusicLibraryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('choirDetailedReportsLabel'),
            style: mlText(size: 15, weight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          _buildDetailedReportTile(
            icon: Icons.analytics,
            title: context.tr('choirComprehensiveAnalyticsLabel'),
            subtitle: context.tr('choirFullPerformanceReportLabel'),
            onTap: () => _navigateToReport('comprehensive'),
          ),
          const Divider(color: MusicLibraryColors.border),
          _buildDetailedReportTile(
            icon: Icons.trending_up,
            title: context.tr('choirGrowthTrendsLabel'),
            subtitle: context.tr('choirMemberActivityGrowthLabel'),
            onTap: () => _navigateToReport('trends'),
          ),
          const Divider(color: MusicLibraryColors.border),
          _buildDetailedReportTile(
            icon: Icons.download,
            title: context.tr('choirExportDataLabel'),
            subtitle: context.tr('choirExportDataSubtitle'),
            onTap: () => _showDirectExportOptions(),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedReportTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: MusicLibraryColors.primary),
        title: Text(title, style: mlText(size: 14, weight: FontWeight.w600)),
        subtitle: Text(
          subtitle,
          style: mlText(size: 12, color: MusicLibraryColors.textSecondary),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 14,
          color: MusicLibraryColors.textSecondary,
        ),
        onTap: onTap,
      ),
    );
  }

  Widget _buildReportCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(color: color.withValues(alpha: 0.2)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 6),
              Text(
                title,
                style: mlText(size: 13, weight: FontWeight.w700),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                subtitle,
                style: mlText(
                  size: 11,
                  color: MusicLibraryColors.textSecondary,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToReport(String reportType) async {
    final reportController = Provider.of<ReportController>(
      context,
      listen: false,
    );

    // Show loading dialog
    Get.dialog(
      const Center(child: CircularProgressIndicator()),
      barrierDismissible: false,
    );

    try {
      // Map report types to the correct service methods
      final String actualReportType = _mapReportType(reportType);

      switch (actualReportType) {
        case 'membership':
          await reportController.generateMembershipReport(
            choirId: widget.choir.id,
            fromDate: DateTime.now().subtract(Duration(days: _reportDays)),
            toDate: DateTime.now(),
            membershipFilter: 'all',
          );
          break;
        case 'attendance':
          await reportController.generateAttendanceReport(
            choirId: widget.choir.id,
            fromDate: DateTime.now().subtract(Duration(days: _reportDays)),
            toDate: DateTime.now(),
          );
          break;
        case 'financial':
          await reportController.generateFinancialReport(
            choirId: widget.choir.id,
            fromDate: DateTime.now().subtract(Duration(days: _reportDays)),
            toDate: DateTime.now(),
          );
          break;
        case 'overview':
        case 'comprehensive':
          await reportController.generateChoirOverviewReport(
            choirId: widget.choir.id,
            fromDate: DateTime.now().subtract(Duration(days: _reportDays)),
            toDate: DateTime.now(),
          );
          break;
        case 'trends':
          await reportController.generateMembershipReport(
            choirId: widget.choir.id,
            fromDate: DateTime.now().subtract(const Duration(days: 365)),
            toDate: DateTime.now(),
            membershipFilter: 'all',
          );
          break;
        default:
          throw Exception('Unknown report type: $reportType');
      }

      // Hide loading
      Get.back();

      if (reportController.hasReportData) {
        // Each report screen fetches and formats its own figures (and keeps
        // them currency-correct); it does not need the data this method
        // just generated only to show it.
        switch (actualReportType) {
          case 'membership':
          case 'trends':
            Get.to(() => MembershipReportScreen(choir: widget.choir));
          case 'attendance':
            Get.to(() => AttendanceReportScreen(choir: widget.choir));
          case 'financial':
            Get.to(() => FinancialReportScreen(choir: widget.choir));
          default:
            Get.to(() => OverviewReportScreen(choir: widget.choir));
        }
      } else {
        Get.snackbar(
          context.tr('choirNoDataTitle'),
          context.tr('choirNoDataForReportMessage'),
          backgroundColor: AppColors.warning,
          colorText: Colors.white,
        );
      }
    } catch (e) {
      if (Get.isDialogOpen ?? false) {
        Get.back();
      }
      Get.snackbar(
        context.tr('error'),
        context.tr('choirReportFailedMessage'),
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
    }
  }

  void _showDirectExportOptions() {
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
              '${context.tr('choirExportPrefix')} ${widget.choir.name} ${context.tr('choirExportDataSuffix')}',
              style: mlText(size: 17, weight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            _buildExportTile(
              icon: Icons.picture_as_pdf,
              color: MusicLibraryColors.danger,
              title: context.tr('choirExportAsPdfLabel'),
              subtitle: context.tr('choirComprehensiveOverviewLabel'),
              onTap: () {
                Navigator.pop(context);
                _directExport('pdf');
              },
            ),
            _buildExportTile(
              icon: Icons.table_chart,
              color: MusicLibraryColors.success,
              title: context.tr('choirExportAsExcelLabel'),
              subtitle: context.tr('choirDetailedSpreadsheetLabel'),
              onTap: () {
                Navigator.pop(context);
                _directExport('excel');
              },
            ),
            _buildExportTile(
              icon: Icons.text_snippet,
              color: MusicLibraryColors.primary,
              title: context.tr('choirExportAsCsvLabel'),
              subtitle: context.tr('choirCommaSeparatedValuesLabel'),
              onTap: () {
                Navigator.pop(context);
                _directExport('csv');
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

  void _directExport(String format) async {
    final reportController = Provider.of<ReportController>(
      context,
      listen: false,
    );

    // Show loading dialog
    Get.dialog(
      const Center(child: CircularProgressIndicator()),
      barrierDismissible: false,
    );

    try {
      // Generate overview report for export
      await reportController.generateChoirOverviewReport(
        choirId: widget.choir.id,
        fromDate: DateTime.now().subtract(Duration(days: _reportDays)),
        toDate: DateTime.now(),
      );

      // Hide loading
      Get.back();

      if (reportController.hasReportData) {
        // Export directly without showing report screen
        _exportReport(format, reportController);
      } else {
        Get.snackbar(
          context.tr('choirNoDataTitle'),
          context.tr('choirNoDataForExportMessage'),
          backgroundColor: AppColors.warning,
          colorText: Colors.white,
        );
      }
    } catch (e) {
      if (Get.isDialogOpen ?? false) {
        Get.back();
      }
      Get.snackbar(
        context.tr('choirExportErrorTitle'),
        context.tr('choirReportFailedMessage'),
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
    }
  }

  void _exportReport(String format, ReportController reportController) async {
    try {
      final exportService = ExportService();
      String? filePath;

      switch (format) {
        case 'csv':
          final reportData = reportController.currentReport;
          final reportType = reportData['report_type'] ?? 'overview';
          filePath = await exportService.exportReportToCSV(
            reportData,
            reportType,
          );

          if (filePath != null) {
            Get.snackbar(
              context.tr('choirExportSuccessTitle'),
              '${context.tr('choirCsvSavedToPrefix')} $filePath',
              backgroundColor: AppColors.success,
              colorText: Colors.white,
              duration: const Duration(seconds: 5),
            );
          } else {
            Get.snackbar(
              context.tr('choirExportFailedTitle'),
              context.tr('choirFailedToSaveCsvMessage'),
              backgroundColor: AppColors.error,
              colorText: Colors.white,
            );
          }
          break;

        case 'pdf':
          final reportData = reportController.currentReport;
          final reportType = reportData['report_type'] ?? 'overview';

          switch (reportType) {
            case 'membership':
              filePath = await exportService.exportMembershipToPDF(reportData);
              break;
            case 'attendance':
              filePath = await exportService.exportAttendanceToPDF(reportData);
              break;
            case 'financial':
              filePath = await exportService.exportFinancialToPDF(reportData);
              break;
            case 'overview':
            case 'comprehensive':
            case 'choir_overview':
              // For overview reports, export as membership report with full data
              filePath = await exportService.exportMembershipToPDF(reportData);
              break;
            default:
              Get.snackbar(
                context.tr('choirComingSoonTitle'),
                'PDF ${context.tr('choirExportForReportTypePrefix')} $reportType ${context.tr('choirFutureUpdateSuffix')}',
                backgroundColor: AppColors.info,
                colorText: Colors.white,
              );
              return;
          }

          if (filePath != null) {
            Get.snackbar(
              context.tr('choirExportSuccessTitle'),
              '${context.tr('choirPdfSavedToPrefix')} $filePath',
              backgroundColor: AppColors.success,
              colorText: Colors.white,
              duration: const Duration(seconds: 5),
            );
          } else {
            Get.snackbar(
              context.tr('choirExportFailedTitle'),
              context.tr('choirFailedToSavePdfMessage'),
              backgroundColor: AppColors.error,
              colorText: Colors.white,
            );
          }
          break;

        case 'excel':
          final reportData = reportController.currentReport;
          final reportType = reportData['report_type'] ?? 'overview';

          switch (reportType) {
            case 'membership':
              filePath = await exportService.exportMembershipToExcel(
                reportData,
              );
              break;
            case 'attendance':
              filePath = await exportService.exportAttendanceToExcel(
                reportData,
              );
              break;
            case 'financial':
              filePath = await exportService.exportFinancialToExcel(reportData);
              break;
            case 'overview':
            case 'comprehensive':
            case 'choir_overview':
              // For overview reports, export as membership report with full data
              filePath = await exportService.exportMembershipToExcel(
                reportData,
              );
              break;
            default:
              Get.snackbar(
                context.tr('choirComingSoonTitle'),
                'Excel ${context.tr('choirExportForReportTypePrefix')} $reportType ${context.tr('choirFutureUpdateSuffix')}',
                backgroundColor: AppColors.info,
                colorText: Colors.white,
              );
              return;
          }

          if (filePath != null) {
            Get.snackbar(
              context.tr('choirExportSuccessTitle'),
              '${context.tr('choirExcelSavedToPrefix')} $filePath',
              backgroundColor: AppColors.success,
              colorText: Colors.white,
              duration: const Duration(seconds: 5),
            );
          } else {
            Get.snackbar(
              context.tr('choirExportFailedTitle'),
              context.tr('choirFailedToSaveExcelMessage'),
              backgroundColor: AppColors.error,
              colorText: Colors.white,
            );
          }
          break;
      }
    } catch (e) {
      Get.snackbar(
        context.tr('choirExportErrorTitle'),
        '${context.tr('choirExportFailedPrefix')} $e',
        backgroundColor: AppColors.error,
        colorText: Colors.white,
      );
    }
  }

  String _mapReportType(String reportType) {
    switch (reportType) {
      case 'payments':
        return 'financial';
      case 'activities':
        return 'overview';
      default:
        return reportType; // membership, attendance, comprehensive, trends remain the same
    }
  }

  void _viewReports() {
    // Navigate to reports screen
    Get.to(() => const ReportsScreen());
  }

  void _messageAllMembers() {
    Get.to(() => MessageScreen(choir: widget.choir));
  }
}
