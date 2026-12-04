import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../utils/app_translations.dart';
import 'dash_palette.dart';

/// The top of the dashboard: a personal greeting, the choir being looked at
/// with its logo, today's date, the notification bell and the account menu.
class DashHeader extends StatelessWidget {
  const DashHeader({
    super.key,
    required this.name,
    required this.roleLabel,
    required this.date,
    this.photoUrl,
    this.choirName,
    this.choirImageUrl,
    this.unread = 0,
    this.onNotifications,
    this.onAccount,
  });

  final String name;
  final String roleLabel;
  final DateTime date;
  final String? photoUrl;
  final String? choirName;
  final String? choirImageUrl;
  final int unread;
  final VoidCallback? onNotifications;
  final VoidCallback? onAccount;

  String _greeting(BuildContext context) {
    final hour = date.hour;
    return context.tr(
      hour < 12
          ? 'dashGreetMorning'
          : hour < 17
          ? 'dashGreetAfternoon'
          : 'dashGreetEvening',
    );
  }

  /// The first name only: it reads as a greeting, not a form.
  String get _firstName {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.first.isEmpty ? name : parts.first;
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = photoUrl != null && photoUrl!.isNotEmpty;
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
      decoration: BoxDecoration(
        gradient: Dash.headerGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Dash.navy.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_rounded,
                      size: 13,
                      color: Dash.gold,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        DateFormat('EEEE, d MMMM y').format(date),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${_greeting(context)}, $_firstName',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _Pill(text: roleLabel, gold: true),
                    if (choirName != null && choirName!.isNotEmpty)
                      _ChoirChip(name: choirName!, imageUrl: choirImageUrl),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: context.tr('notifications'),
                onPressed: onNotifications,
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(
                    Icons.notifications_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              InkWell(
                onTap: onAccount,
                customBorder: const CircleBorder(),
                child: Tooltip(
                  message: context.tr('accountMenu'),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: Dash.gold,
                    backgroundImage: hasPhoto ? NetworkImage(photoUrl!) : null,
                    child: hasPhoto
                        ? null
                        : Text(
                            initial,
                            style: const TextStyle(
                              color: Dash.navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.gold = false});

  final String text;
  final bool gold;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: gold
          ? Dash.gold.withValues(alpha: 0.22)
          : Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: gold ? Dash.gold : Colors.white.withValues(alpha: 0.25),
      ),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: gold ? const Color(0xFFF1DDA0) : Colors.white,
      ),
    ),
  );
}

class _ChoirChip extends StatelessWidget {
  const _ChoirChip({required this.name, this.imageUrl});

  final String name;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final hasLogo = imageUrl != null && imageUrl!.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: Colors.white,
            backgroundImage: hasLogo ? NetworkImage(imageUrl!) : null,
            child: hasLogo
                ? null
                : const Icon(
                    Icons.music_note_rounded,
                    size: 13,
                    color: Dash.navy,
                  ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
