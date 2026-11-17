import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../services/sample_data_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../widgets/page_column.dart';

class SampleDataScreen extends StatefulWidget {
  const SampleDataScreen({super.key});

  @override
  State<SampleDataScreen> createState() => _SampleDataScreenState();
}

class _SampleDataScreenState extends State<SampleDataScreen> {
  final SampleDataService _sampleDataService = SampleDataService();
  bool _isLoading = false;
  String _status = '';
  bool _statusIsError = false;
  final List<String> _logs = [];

  Future<void> _generateSampleData() async {
    setState(() {
      _isLoading = true;
      _status = context.tr('sampleGeneratingSampleData');
      _statusIsError = false;
      _logs.clear();
    });

    try {
      _addLog('🚀 ${context.tr('sampleStartingGeneration')}');

      await _sampleDataService.generateAllSampleData();

      _addLog('✅ ${context.tr('sampleGenerationCompleted')}');
      _addLog('📊 ${context.tr('sampleGeneratedDataIncludes')}');
      _addLog('   • ${context.tr('sampleLogUsers')}');
      _addLog('   • ${context.tr('sampleLogChoirs')}');
      _addLog('   • ${context.tr('sampleLogMemberships')}');
      _addLog('   • ${context.tr('sampleLogActivityFeed')}');
      _addLog('   • ${context.tr('sampleLogAttendancePayments')}');

      setState(() {
        _status = context.tr('sampleDataGeneratedSuccess');
        _statusIsError = false;
        _isLoading = false;
      });

      Get.snackbar(
        context.tr('sampleSuccessTitle'),
        context.tr('sampleDataGeneratedSuccessMessage'),
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.success,
        colorText: Colors.white,
        duration: const Duration(seconds: 4),
      );
    } catch (e) {
      _addLog('❌ ${context.tr('sampleErrorGenerating')}: $e');
      setState(() {
        _status = context.tr('sampleErrorGeneratingStatus');
        _statusIsError = true;
        _isLoading = false;
      });

      Get.snackbar(
        context.tr('error'),
        '${context.tr('sampleFailedToGenerate')}: $e',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.error,
        colorText: Colors.white,
        duration: const Duration(seconds: 4),
      );
    }
  }

  Future<void> _generateQuickData() async {
    setState(() {
      _isLoading = true;
      _status = context.tr('sampleGeneratingQuickData');
      _statusIsError = false;
      _logs.clear();
    });

    try {
      _addLog('🚀 ${context.tr('sampleGeneratingQuickData')}');

      await _sampleDataService.generateQuickTestData();

      _addLog('✅ ${context.tr('sampleQuickDataGenerated')}');

      setState(() {
        _status = context.tr('sampleQuickDataGeneratedStatus');
        _statusIsError = false;
        _isLoading = false;
      });

      Get.snackbar(
        context.tr('sampleSuccessTitle'),
        context.tr('sampleQuickDataGeneratedMessage'),
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.success,
        colorText: Colors.white,
      );
    } catch (e) {
      _addLog('❌ ${context.tr('sampleErrorGeneratingQuick')}: $e');
      setState(() {
        _status = context.tr('sampleErrorGeneratingQuickStatus');
        _statusIsError = true;
        _isLoading = false;
      });
    }
  }

  void _addLog(String message) {
    setState(() {
      _logs.add(
        '${DateTime.now().toLocal().toString().substring(11, 19)} - $message',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('sampleDataGeneratorTitle')),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.backgroundGradient),
        child: PageColumn(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('sampleGenerateSampleData'),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            context.tr('sampleGenerateSampleDataDesc'),
                            style: const TextStyle(fontSize: 16),
                          ),
                          const SizedBox(height: 24),

                          // Full Sample Data Button
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _isLoading
                                  ? null
                                  : _generateSampleData,
                              icon: _isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.data_usage),
                              label: Text(
                                context.tr('sampleGenerateCompleteSampleData'),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.all(16),
                                textStyle: const TextStyle(fontSize: 16),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Quick Test Data Button
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _isLoading ? null : _generateQuickData,
                              icon: const Icon(Icons.flash_on),
                              label: Text(
                                context.tr('sampleGenerateQuickTestData'),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.all(16),
                                textStyle: const TextStyle(fontSize: 16),
                              ),
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Status
                          if (_status.isNotEmpty)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: _statusIsError
                                    ? AppColors.error.withValues(alpha: 0.1)
                                    : AppColors.success.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _statusIsError
                                      ? AppColors.error
                                      : AppColors.success,
                                ),
                              ),
                              child: Text(
                                _status,
                                style: TextStyle(
                                  color: _statusIsError
                                      ? AppColors.error
                                      : AppColors.success,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Sample Data Information
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('sampleWhatWillBeGenerated'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildFeatureItem(
                            '👥 ${context.tr('sampleFeatureUsersTitle')}',
                            context.tr('sampleFeatureUsersDesc'),
                          ),
                          _buildFeatureItem(
                            '🎵 ${context.tr('sampleFeatureChoirsTitle')}',
                            context.tr('sampleFeatureChoirsDesc'),
                          ),
                          _buildFeatureItem(
                            '👤 ${context.tr('sampleFeatureMembershipsTitle')}',
                            context.tr('sampleFeatureMembershipsDesc'),
                          ),
                          _buildFeatureItem(
                            '📊 ${context.tr('sampleFeatureStatisticsTitle')}',
                            context.tr('sampleFeatureStatisticsDesc'),
                          ),
                          _buildFeatureItem(
                            '🎯 ${context.tr('sampleFeatureFeaturesTitle')}',
                            context.tr('sampleFeatureFeaturesDesc'),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Logs Section
                  if (_logs.isNotEmpty)
                    Expanded(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr('sampleGenerationLog'),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Expanded(
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[100],
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Colors.grey[300]!,
                                    ),
                                  ),
                                  child: SingleChildScrollView(
                                    child: Text(
                                      _logs.join('\n'),
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureItem(String title, String description) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(description, style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }
}
