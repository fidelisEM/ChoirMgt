import 'package:flutter/material.dart';

import '../models/choir_model.dart';
import '../screens/members/add_member_screen.dart';
import '../services/member_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import 'custom_widgets.dart';

/// Dashboard card for the admin or leader of a choir that has only one member
/// or none: what to do next to fill it. It goes away by itself once the choir
/// has more people.
class ChoirGetStartedCard extends StatefulWidget {
  const ChoirGetStartedCard({super.key, required this.choirs});

  /// The choirs this person runs.
  final List<ChoirModel> choirs;

  @override
  State<ChoirGetStartedCard> createState() => _ChoirGetStartedCardState();
}

class _ChoirGetStartedCardState extends State<ChoirGetStartedCard> {
  ChoirModel? _choir;
  int _members = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ChoirGetStartedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.choirs.map((c) => c.id).join(',');
    final now = widget.choirs.map((c) => c.id).join(',');
    if (before != now) _load();
  }

  Future<void> _load() async {
    final service = MemberService();
    for (final choir in widget.choirs) {
      final n = await service.memberCount(choir.id);
      if (n <= 1) {
        if (!mounted) return;
        setState(() {
          _choir = choir;
          _members = n;
        });
        return;
      }
    }
    if (!mounted) return;
    setState(() => _choir = null);
  }

  Future<void> _add(ChoirModel choir) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            AddMemberScreen(choirId: choir.id, choirName: choir.name),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final choir = _choir;
    if (choir == null) return const SizedBox.shrink();

    Widget step(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );

    return GlassCard(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.rocket_launch_outlined,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${choir.name} ${context.tr('gsReady')}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: AppColors.gray800,
                      ),
                    ),
                    Text(
                      [
                        if (choir.code != null) choir.code!,
                        '$_members ${context.tr('gsMembersSoFar')}',
                      ].join('  ·  '),
                      style: const TextStyle(
                        color: AppColors.gray600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          step(Icons.person_add_alt_1, context.tr('gsStep1')),
          step(Icons.search, context.tr('gsStep2')),
          step(Icons.badge_outlined, context.tr('gsStep3')),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _add(choir),
              icon: const Icon(Icons.person_add, size: 18),
              label: Text(context.tr('gsAddMembers')),
            ),
          ),
        ],
      ),
    );
  }
}
