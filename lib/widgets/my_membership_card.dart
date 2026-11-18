import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../controllers/choir_controller.dart';
import '../models/models.dart';
import '../services/member_request_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import '../utils/member_role_labels.dart';
import '../utils/voice_part.dart';
import 'custom_widgets.dart';
import 'request_dialog.dart';
import '../services/community_service.dart';

/// A member's own membership: registration number, voice part, status and
/// roles. Sensitive details change only through a request to the leaders.
class MyMembershipCard extends StatefulWidget {
  const MyMembershipCard({super.key});

  @override
  State<MyMembershipCard> createState() => _MyMembershipCardState();
}

class _MyMembershipCardState extends State<MyMembershipCard> {
  Map<String, dynamic>? _membership;
  bool _loaded = false;
  bool _inDirectory = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    final choirId = context.read<ChoirController>().selectedChoir?.id;
    final row = await MemberRequestService().myMembership(userId, choirId);
    if (!mounted) return;
    setState(() {
      _membership = row;
      _inDirectory = (row?['show_in_directory'] ?? true) as bool;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final row = _membership;
    if (_loaded && row == null) return const SizedBox.shrink();

    final choirName = ((row?['choirs'] as Map?)?['name'] ?? '') as String;
    final voice = voicePartFromMetadata(row?['metadata']);
    final joined = DateTime.tryParse((row?['join_date'] ?? '') as String);
    final main = MemberRole.values.firstWhere(
      (r) => r.name == row?['role'],
      orElse: () => MemberRole.choir,
    );
    final roles = [main, ...extraRolesFromMetadata(row?['metadata'])]
        .where((r) => r != MemberRole.choir)
        .map((r) => memberRoleLabel(context, r))
        .join(', ');

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('reqMyMembership'),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
              color: AppColors.gray800,
            ),
          ),
          const SizedBox(height: 12),
          if (!_loaded)
            const LinearProgressIndicator()
          else ...[
            _Row(context.tr('reqChoir'), choirName),
            _Row(
              context.tr('reqRegistrationNumber'),
              (row?['registration_number'] ?? '') as String,
            ),
            _Row(
              context.tr('reqVoicePart'),
              voice == null
                  ? context.tr('reqVoicePartNotSet')
                  : voicePartLabel(context, voice),
            ),
            _Row(
              context.tr('reqMembershipStatus'),
              ((row?['status'] ?? '') as String).toUpperCase(),
            ),
            if (roles.isNotEmpty) _Row(context.tr('portalRoles'), roles),
            if (joined != null)
              _Row(
                context.tr('reqJoinedOn'),
                DateFormat.yMMMd().format(joined),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(context.tr('cmShowInDirectory')),
              subtitle: Text(context.tr('cmShowInDirectoryNote')),
              value: _inDirectory,
              onChanged: (v) async {
                final choirId = row?['choir_id'] as String?;
                if (choirId == null) return;
                setState(() => _inDirectory = v);
                final ok = await CommunityService().setDirectoryVisibility(
                  choirId,
                  v,
                );
                if (!ok && mounted) setState(() => _inDirectory = !v);
              },
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => showRequestDialog(
                  context,
                  title: context.tr('reqCorrectProfile'),
                  hint: context.tr('reqCorrectProfileHint'),
                  type: MemberRequestType.profileCorrection,
                  choirId: row?['choir_id'] as String?,
                ),
                icon: const Icon(Icons.edit_note, size: 18),
                label: Text(context.tr('reqCorrectProfile')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.gray500),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.gray800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
