import 'package:flutter/material.dart';

import '../../models/choir_model.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_directory.dart';
import '../../utils/choir_search.dart';
import '../../widgets/dashboard/dash_palette.dart';
import '../../widgets/page_column.dart';

/// What anyone signed in may learn about a choir before joining: who it is
/// and where. Members, attendance and money are never shown here; a member
/// count is only for people in the choir. People who belong to the choir open
/// the choir's own screens instead.
class ChoirPublicDetailScreen extends StatelessWidget {
  const ChoirPublicDetailScreen({
    super.key,
    required this.choir,
    required this.relation,
    required this.onAction,
  });

  final ChoirModel choir;
  final ChoirRelation relation;

  /// Called for the join and cancel buttons; the screen closes afterwards when
  /// it returns true.
  final Future<bool> Function(ChoirAction action) onAction;

  @override
  Widget build(BuildContext context) {
    final hasLogo = (choir.imageUrl ?? '').isNotEmpty;
    final actions = actionsFor(relation)
        .where(
          (a) =>
              a == ChoirAction.requestToJoin || a == ChoirAction.cancelRequest,
        )
        .toList();
    Widget section(String title, List<Widget> children) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Dash.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Dash.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: Dash.navy,
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
    Widget line(String label, String? value) => (value ?? '').trim().isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    label,
                    style: const TextStyle(fontSize: 12, color: Dash.mute),
                  ),
                ),
                Expanded(
                  child: Text(
                    value!.trim(),
                    style: const TextStyle(fontSize: 14, color: Dash.ink),
                  ),
                ),
              ],
            ),
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(choir.name, overflow: TextOverflow.ellipsis),
        backgroundColor: Dash.navy,
        foregroundColor: Colors.white,
      ),
      body: Container(
        color: Dash.paper,
        child: PageColumn(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: Dash.headerGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: hasLogo
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(
                                choir.imageUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.music_note_rounded,
                                  color: Dash.gold,
                                  size: 30,
                                ),
                              ),
                            )
                          : const Icon(
                              Icons.music_note_rounded,
                              color: Dash.gold,
                              size: 30,
                            ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            choir.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (choir.code != null || choir.acronym != null)
                            Text(
                              [
                                if (choir.acronym != null) choir.acronym!,
                                if (choir.code != null) choir.code!,
                              ].toSet().join(' · '),
                              style: const TextStyle(
                                color: Dash.gold,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (!choir.isActive)
                section(context.tr('inactive'), [
                  Text(context.tr('chDetailInactive')),
                ]),
              if (choir.description.trim().isNotEmpty)
                section(context.tr('chDetailAbout'), [
                  Text(choir.description.trim()),
                ]),
              section(context.tr('chDetailPlace'), [
                line(context.tr('chParish'), choir.parish),
                line(context.tr('chDecania'), choir.decania),
                line(context.tr('chDiocese'), choir.diocese),
                line(context.tr('chCountry'), choir.country),
                line(context.tr('chLocation'), choir.location),
                if (choirPlace(choir).isEmpty &&
                    (choir.location ?? '').trim().isEmpty)
                  Text(
                    context.tr('chDetailNoPlace'),
                    style: const TextStyle(color: Dash.mute),
                  ),
              ]),
              if ((choir.schedule ?? '').trim().isNotEmpty)
                section(context.tr('chDetailSchedule'), [
                  Text(choir.schedule!.trim()),
                ]),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline, size: 16, color: Dash.mute),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('chDetailPrivate'),
                        style: const TextStyle(fontSize: 12, color: Dash.mute),
                      ),
                    ),
                  ],
                ),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final a in actions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: a == ChoirAction.requestToJoin
                        ? FilledButton.icon(
                            onPressed: () async {
                              if (await onAction(a) && context.mounted) {
                                Navigator.of(context).pop();
                              }
                            },
                            icon: const Icon(Icons.person_add_alt_1_rounded),
                            label: Text(context.tr('chActJoin')),
                            style: FilledButton.styleFrom(
                              backgroundColor: Dash.navy,
                              minimumSize: const Size.fromHeight(48),
                            ),
                          )
                        : OutlinedButton.icon(
                            onPressed: () async {
                              if (await onAction(a) && context.mounted) {
                                Navigator.of(context).pop();
                              }
                            },
                            icon: const Icon(Icons.close_rounded),
                            label: Text(context.tr('chActCancel')),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
