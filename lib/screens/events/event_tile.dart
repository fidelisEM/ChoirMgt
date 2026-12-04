import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../utils/event_directory.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/event_ui.dart';

/// One event in a list: time, title, venue and the member's own response.
class EventTile extends StatelessWidget {
  const EventTile({
    super.key,
    required this.event,
    required this.onTap,
    this.myResponse,
    this.showDate = false,
  });

  final EventModel event;
  final EventRsvp? myResponse;
  final VoidCallback onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final color = colorFromHex(event.category?.color ?? '#94A3B8');
    final response = myResponse;
    final phase = phaseOf(event, DateTime.now());
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border(left: BorderSide(color: color, width: 4)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.gray800,
                      decoration: event.isCancelled
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    showDate ? eventWhen(event) : eventTime(event),
                    style: const TextStyle(
                      color: AppColors.gray500,
                      fontSize: 13,
                    ),
                  ),
                  if (event.venue.isNotEmpty)
                    Text(
                      event.venue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.gray500,
                        fontSize: 13,
                      ),
                    ),
                  if (event.organizerName.isNotEmpty)
                    Text(
                      '${context.tr('evOrganizer')}: ${event.organizerName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.gray500,
                        fontSize: 12,
                      ),
                    ),
                  if (event.category != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        event.category!.name,
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _Pill(context.tr('evPhase_$phase'), switch (phase) {
                  'cancelled' => AppColors.error,
                  'ongoing' => AppColors.success,
                  'upcoming' => AppColors.primary,
                  _ => AppColors.gray500,
                }),
                if (!event.isCancelled && !event.isDraft) ...[
                  if (response != null) ...[
                    const SizedBox(height: 4),
                    _Pill(
                      response.waitlisted
                          ? context.tr('evWaitlisted')
                          : rsvpLabel(context, response.response),
                      response.waitlisted
                          ? AppColors.warning
                          : rsvpColor(response.response),
                    ),
                  ] else if (event.registrationRequired &&
                      phase == 'upcoming') ...[
                    const SizedBox(height: 4),
                    _Pill(context.tr('evRespondPrompt'), AppColors.primary),
                  ],
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
