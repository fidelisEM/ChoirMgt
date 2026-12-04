import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../theme/app_colors.dart';
import 'app_translations.dart';

/// "#6366F1" to a colour; grey when it cannot be read.
Color colorFromHex(String hex) {
  final cleaned = hex.replaceFirst('#', '');
  final value = int.tryParse(
    cleaned.length == 6 ? 'FF$cleaned' : cleaned,
    radix: 16,
  );
  return value == null ? AppColors.gray400 : Color(value);
}

String rsvpLabel(BuildContext context, RsvpResponse response) {
  switch (response) {
    case RsvpResponse.going:
      return context.tr('evGoing');
    case RsvpResponse.notGoing:
      return context.tr('evNotGoing');
    case RsvpResponse.maybe:
      return context.tr('evMaybe');
  }
}

Color rsvpColor(RsvpResponse response) {
  switch (response) {
    case RsvpResponse.going:
      return AppColors.success;
    case RsvpResponse.notGoing:
      return AppColors.error;
    case RsvpResponse.maybe:
      return AppColors.warning;
  }
}

/// "Fri 20 Nov, 15:00" or "15:00 - 17:00" style text for an event's time.
String eventWhen(EventModel e) {
  final day = DateFormat('EEE d MMM').format(e.startsAt);
  final from = DateFormat.Hm().format(e.startsAt);
  final to = e.endsAt == null ? '' : ' - ${DateFormat.Hm().format(e.endsAt!)}';
  return '$day, $from$to';
}

String eventTime(EventModel e) {
  final from = DateFormat.Hm().format(e.startsAt);
  return e.endsAt == null
      ? from
      : '$from - ${DateFormat.Hm().format(e.endsAt!)}';
}
