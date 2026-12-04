import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/choir_controller.dart';
import '../models/models.dart';
import '../utils/app_translations.dart';
import 'dashboard/dash_palette.dart';

/// What to show about a choir on a pick card: its place, as far as it has one.
String choirPlaceLine(ChoirModel c) => [
  for (final v in [c.parish, c.diocese, c.location])
    if (v != null && v.trim().isNotEmpty) v.trim(),
].join(' · ');

/// Choirs matching [query] by name, place or acronym, in alphabetical order.
List<ChoirModel> filterChoirs(List<ChoirModel> choirs, String query) {
  final q = query.trim().toLowerCase();
  final list = [
    for (final c in choirs)
      if (q.isEmpty ||
          '${c.name} ${choirPlaceLine(c)} ${c.acronym ?? ''}'
              .toLowerCase()
              .contains(q))
        c,
  ];
  list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return list;
}

/// The page shown when a screen needs a choir and none is chosen: a heading
/// and the person's choirs as cards, in a grid on a wide screen, with a search
/// box when there are many.
class ChoirPickList extends StatefulWidget {
  const ChoirPickList({super.key, required this.icon, required this.onPicked});

  final IconData icon;
  final ValueChanged<ChoirModel> onPicked;

  @override
  State<ChoirPickList> createState() => _ChoirPickListState();
}

class _ChoirPickListState extends State<ChoirPickList> {
  final _search = TextEditingController();

  /// More choirs than this get a search box.
  static const _searchFrom = 6;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = context.watch<ChoirController>().choirs;
    final shown = filterChoirs(all, _search.text);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Column(
          children: [
            Icon(widget.icon, size: 44, color: Dash.mute),
            const SizedBox(height: 10),
            Text(
              context.tr('memberSelectChoirPrompt'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Dash.heading,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('memberChooseChoirHint'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Dash.mute),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (all.length > _searchFrom)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              key: const Key('choirPickSearch'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: context.tr('searchChoirs'),
              ),
            ),
          ),
        if (all.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.tr('chEmptyMine'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Dash.mute),
            ),
          )
        else if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.tr('chEmptySearch'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Dash.mute),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final columns = box.maxWidth >= 900
                  ? 3
                  : box.maxWidth >= 560
                  ? 2
                  : 1;
              const gap = 12.0;
              final width = (box.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final c in shown)
                    SizedBox(
                      width: width,
                      child: _ChoirCard(
                        choir: c,
                        onTap: () => widget.onPicked(c),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _ChoirCard extends StatelessWidget {
  const _ChoirCard({required this.choir, required this.onTap});

  final ChoirModel choir;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final place = choirPlaceLine(choir);
    final hasLogo = choir.imageUrl != null && choir.imageUrl!.isNotEmpty;
    return Material(
      color: Dash.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Dash.line),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Dash.goldSoft,
                backgroundImage: hasLogo ? NetworkImage(choir.imageUrl!) : null,
                child: hasLogo
                    ? null
                    : Icon(Icons.music_note_rounded, color: Dash.heading),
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
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Dash.ink,
                      ),
                    ),
                    if (place.isNotEmpty)
                      Text(
                        place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Dash.mute),
                      ),
                    if (choir.memberCount > 0)
                      Text(
                        '${choir.memberCount} ${context.tr('members')}',
                        style: TextStyle(fontSize: 12, color: Dash.mute),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Dash.mute),
            ],
          ),
        ),
      ),
    );
  }
}
