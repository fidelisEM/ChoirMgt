import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../models/models.dart';
import '../../services/choir_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/location_clusters.dart';
import '../../widgets/contribution_ui.dart';
import '../../widgets/page_column.dart';
import 'edit_choir_screen.dart';

/// For admins: which choirs are missing parts of their place, and which place
/// names are spelled in several ways. Treasurers can only gather a parish,
/// decania, jimbo or taifa from choirs whose place names agree.
class ChoirLocationsScreen extends StatefulWidget {
  const ChoirLocationsScreen({super.key});

  @override
  State<ChoirLocationsScreen> createState() => _ChoirLocationsScreenState();
}

class _ChoirLocationsScreenState extends State<ChoirLocationsScreen> {
  final _service = ChoirService();
  List<ChoirModel> _choirs = [];
  bool _loading = true;

  /// The spelling chosen in each group, keyed by field and the group's first
  /// spelling.
  final Map<String, String> _picked = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final all = await _service.getAllChoirs();
    all.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (!mounted) return;
    setState(() {
      _choirs = all;
      _loading = false;
    });
  }

  bool _blank(String? v) => (v ?? '').trim().isEmpty;

  List<String> _missing(ChoirModel c) => [
    if (_blank(c.country)) 'country',
    if (_blank(c.diocese)) 'diocese',
    if (_blank(c.parish)) 'parish',
  ];

  String? _valueOf(ChoirModel c, String field) => switch (field) {
    'country' => c.country,
    'diocese' => c.diocese,
    'decania' => c.decania,
    _ => c.parish,
  };

  Future<void> _unify(String field, LocationCluster cluster, String to) async {
    final changed = await _service.setLocationValue(
      field: field,
      from: cluster.variants.where((v) => v != to).toList(),
      to: to,
    );
    if (!mounted) return;
    Get.snackbar(
      context.tr(changed == null ? 'error' : 'choirSuccessTitle'),
      changed == null
          ? context.tr('clUnifyFailed')
          : '$changed ${context.tr('clUnified')}',
      backgroundColor: changed == null ? AppColors.error : AppColors.success,
      colorText: Colors.white,
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final incomplete = _choirs.where((c) => _missing(c).isNotEmpty).toList();
    final fields = const ['country', 'diocese', 'parish', 'decania'];

    return Scaffold(
      backgroundColor: Sky.bg,
      appBar: AppBar(
        title: Text(context.tr('clTitle')),
        backgroundColor: Sky.strong,
        foregroundColor: Colors.white,
      ),
      body: PageColumn(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Sky.strong))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    SkyCard(
                      gradient: Sky.hero,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('clIntro'),
                            style: const TextStyle(color: Sky.ink),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: SkyStat(
                                  label: context.tr('clChoirs'),
                                  value: '${_choirs.length}',
                                  big: true,
                                ),
                              ),
                              Expanded(
                                child: SkyStat(
                                  label: context.tr('clComplete'),
                                  value:
                                      '${_choirs.length - incomplete.length}',
                                  color: AppColors.success,
                                  big: true,
                                ),
                              ),
                              Expanded(
                                child: SkyStat(
                                  label: context.tr('clNeedWork'),
                                  value: '${incomplete.length}',
                                  color: incomplete.isEmpty
                                      ? AppColors.success
                                      : AppColors.error,
                                  big: true,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.tr('clMissingTitle'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: Sky.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (incomplete.isEmpty)
                      SkyCard(
                        accent: AppColors.success,
                        child: Text(context.tr('clNothingMissing')),
                      )
                    else
                      for (final c in incomplete)
                        SkyCard(
                          accent: AppColors.warning,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: Sky.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        for (final m in _missing(c))
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.error.withValues(
                                                alpha: 0.1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '${context.tr('clNo')} ${context.tr('cl_$m')}',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.error,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () async {
                                  await Get.to(() => EditChoirScreen(choir: c));
                                  await _load();
                                },
                                icon: const Icon(Icons.edit, size: 16),
                                label: Text(context.tr('edit')),
                              ),
                            ],
                          ),
                        ),
                    const SizedBox(height: 16),
                    Text(
                      context.tr('clSpellingTitle'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: Sky.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.tr('clSpellingHelp'),
                      style: const TextStyle(fontSize: 12, color: Sky.mute),
                    ),
                    const SizedBox(height: 8),
                    ..._spellingSections(fields),
                  ],
                ),
              ),
      ),
    );
  }

  List<Widget> _spellingSections(List<String> fields) {
    final out = <Widget>[];
    for (final field in fields) {
      final clusters = clusterLocations([
        for (final c in _choirs) _valueOf(c, field) ?? '',
      ], allowContainment: field == 'country' || field == 'diocese');
      for (final cluster in clusters) {
        final key = '$field|${cluster.variants.first}';
        final picked = _picked[key] ?? cluster.suggested;
        out.add(
          SkyCard(
            accent: Sky.main,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('cl_$field').toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Sky.deep,
                  ),
                ),
                for (final v in cluster.variants)
                  RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeColor: Sky.strong,
                    value: v,
                    groupValue: picked,
                    onChanged: (x) => setState(() => _picked[key] = x ?? v),
                    title: Text(v),
                    subtitle: Text(
                      '${cluster.counts[v]} ${context.tr('clChoirsUse')}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                const SizedBox(height: 4),
                SkyButton(
                  label: context.tr('clUseThis'),
                  icon: Icons.merge_type,
                  onPressed: () => _unify(field, cluster, picked),
                ),
              ],
            ),
          ),
        );
      }
    }
    if (out.isEmpty) {
      out.add(
        SkyCard(
          accent: AppColors.success,
          child: Text(context.tr('clNothingToUnify')),
        ),
      );
    }
    return out;
  }
}
