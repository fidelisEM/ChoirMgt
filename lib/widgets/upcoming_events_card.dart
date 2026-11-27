import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../controllers/choir_controller.dart';
import '../models/models.dart';
import '../screens/events/event_detail_screen.dart';
import '../screens/events/event_tile.dart';
import '../services/event_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_translations.dart';
import 'custom_widgets.dart';

/// The next few events on the dashboard, with the member's own response, so
/// an event they still have to answer stands out before it happens.
class UpcomingEventsCard extends StatefulWidget {
  const UpcomingEventsCard({super.key, required this.onSeeAll});

  final VoidCallback onSeeAll;

  @override
  State<UpcomingEventsCard> createState() => _UpcomingEventsCardState();
}

class _UpcomingEventsCardState extends State<UpcomingEventsCard> {
  List<EventModel> _events = [];
  Map<String, EventRsvp> _mine = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final choirs = context.read<ChoirController>();
    final choirId =
        choirs.selectedChoir?.id ??
        (choirs.choirs.isEmpty ? null : choirs.choirs.first.id);
    final userId = context.read<AuthController>().currentUser?.id ?? '';
    if (choirId == null) return;
    final service = EventService();
    final events = await service.events(choirId);
    final mine = await service.myRsvps(userId);
    if (!mounted) return;
    final now = DateTime.now();
    setState(() {
      _mine = mine;
      _events = events
          .where((e) => !e.isDraft && !e.isCancelled && !e.isPast(now))
          .take(3)
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_events.isEmpty) return const SizedBox.shrink();
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('evUpcomingEvents'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: AppColors.gray800,
                  ),
                ),
              ),
              TextButton(
                onPressed: widget.onSeeAll,
                child: Text(context.tr('evEvents')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final e in _events)
            EventTile(
              event: e,
              showDate: true,
              myResponse: _mine[e.id],
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => EventDetailScreen(event: e),
                  ),
                );
                await _load();
              },
            ),
        ],
      ),
    );
  }
}
