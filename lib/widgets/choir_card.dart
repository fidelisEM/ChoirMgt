import 'package:flutter/material.dart';

import '../models/choir_model.dart';
import '../models/choir_member_model.dart';
import '../utils/app_translations.dart';
import '../utils/choir_directory.dart';
import '../utils/choir_search.dart';
import '../utils/member_role_labels.dart';
import 'dashboard/dash_palette.dart';

/// One choir in the list, with what the person is to it and the actions that
/// fit. It only draws: the screen decides the relation and what each action
/// does.
class ChoirCard extends StatelessWidget {
  const ChoirCard({
    super.key,
    required this.choir,
    required this.relation,
    required this.actions,
    required this.onAction,
    this.roles = const [],
    this.selected = false,
    this.busy = false,
  });

  final ChoirModel choir;
  final ChoirRelation relation;
  final List<ChoirAction> actions;
  final void Function(ChoirAction action) onAction;

  /// Their roles in this choir, as stored; only for choirs they belong to.
  final List<String> roles;

  /// The choir the rest of the app is currently showing.
  final bool selected;

  /// An action on this card is in progress.
  final bool busy;

  (String, Color, IconData) _status(BuildContext context) {
    switch (relation) {
      case ChoirRelation.manager:
        return (context.tr('chRelManager'), Dash.gold, Icons.verified_rounded);
      case ChoirRelation.member:
        return (context.tr('chRelMember'), Dash.present, Icons.check_circle);
      case ChoirRelation.pending:
        return (context.tr('chRelPending'), Dash.late, Icons.hourglass_top);
      case ChoirRelation.available:
        return (
          context.tr('chRelAvailable'),
          Dash.navyLight,
          Icons.person_add_alt_1_rounded,
        );
      case ChoirRelation.closed:
        return (context.tr('chRelClosed'), Dash.mute, Icons.pause_circle);
    }
  }

  String _label(BuildContext context, ChoirAction a) => context.tr(switch (a) {
    ChoirAction.openDashboard => 'chActOpen',
    ChoirAction.viewChoir => 'chActView',
    ChoirAction.viewDetails => 'chActDetails',
    ChoirAction.requestToJoin => 'chActJoin',
    ChoirAction.cancelRequest => 'chActCancel',
    ChoirAction.manage => 'chActManage',
    ChoirAction.viewMembers => 'chActMembers',
    ChoirAction.manageRequests => 'chActRequests',
  });

  /// Their roles by name, leaving out the plain member role.
  List<String> _roleNames(BuildContext context) {
    final seen = <MemberRole>{};
    for (final r in roles) {
      final role = MemberRole.values.where((m) => m.name == r);
      if (role.isNotEmpty && role.first != MemberRole.choir) {
        seen.add(role.first);
      }
    }
    return [for (final r in seen) memberRoleLabel(context, r)];
  }

  @override
  Widget build(BuildContext context) {
    final (statusText, statusColor, statusIcon) = _status(context);
    final place = choirPlace(choir);
    final hasLogo = (choir.imageUrl ?? '').isNotEmpty;
    final roleNames = _roleNames(context);
    final primary = actions.isEmpty ? null : actions.first;
    return Opacity(
      opacity: relation == ChoirRelation.closed || !choir.isActive ? 0.7 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Dash.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? Dash.gold : Dash.line,
            width: selected ? 2 : 1,
          ),
          boxShadow: Dash.shadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: primary == null ? null : () => onAction(primary),
              borderRadius: BorderRadius.circular(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Dash.navy,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: hasLogo
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.network(
                              choir.imageUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.music_note_rounded,
                                color: Dash.gold,
                              ),
                            ),
                          )
                        : const Icon(
                            Icons.music_note_rounded,
                            color: Dash.gold,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          choir.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Dash.navy,
                          ),
                        ),
                        if (choir.code != null || choir.acronym != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              [
                                if (choir.acronym != null) choir.acronym!,
                                if (choir.code != null) choir.code!,
                              ].toSet().join(' · '),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: Color(0xFF8A6A1A),
                              ),
                            ),
                          ),
                        if (place.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.place_outlined,
                                  size: 14,
                                  color: Dash.mute,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    place,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Dash.mute,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if ((choir.location ?? '').trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              choir.location!.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Dash.mute,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _Chip(statusText, statusColor, icon: statusIcon),
                for (final r in roleNames) _Chip(r, Dash.navyLight),
                if (mayShowMemberCount(relation))
                  _Chip(
                    '${choir.memberCount} ${context.tr('choirMembersSuffix')}',
                    Dash.navyMid,
                  ),
                if (!choir.isActive) _Chip(context.tr('inactive'), Dash.late),
                if (selected) _Chip(context.tr('chSelected'), Dash.gold),
              ],
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < actions.length; i++)
                    i == 0
                        ? FilledButton(
                            onPressed: busy ? null : () => onAction(actions[i]),
                            style: FilledButton.styleFrom(
                              backgroundColor: Dash.navy,
                              visualDensity: VisualDensity.compact,
                            ),
                            child: Text(_label(context, actions[i])),
                          )
                        : OutlinedButton(
                            onPressed: busy ? null : () => onAction(actions[i]),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: Dash.navy,
                            ),
                            child: Text(_label(context, actions[i])),
                          ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color, {this.icon});

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}
