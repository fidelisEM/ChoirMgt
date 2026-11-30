import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// The kinds of notification the database writes (migration 037).
const notificationKinds = [
  'join_request',
  'join_approved',
  'join_rejected',
  'member_request',
  'request_in_review',
  'request_resolved',
  'request_rejected',
  'event',
  'event_cancelled',
  'programme',
  'role_changed',
  'choir_request',
  'choir_request_approved',
  'choir_request_rejected',
  'message',
  'contribution',
  'contribution_asked',
  'payment_recorded',
  'payment_reversed',
  'receipt_issued',
  'payment_claim',
  'claim_rejected',
];

/// The translation key for a notification's heading.
String notificationTitleKey(String kind) =>
    notificationKinds.contains(kind) ? 'nt_$kind' : 'nt_generic';

IconData notificationIcon(String kind) {
  switch (kind) {
    case 'join_request':
    case 'join_approved':
    case 'join_rejected':
      return Icons.person_add_alt_1_outlined;
    case 'member_request':
    case 'request_in_review':
    case 'request_resolved':
    case 'request_rejected':
      return Icons.mark_email_unread_outlined;
    case 'event':
      return Icons.event_outlined;
    case 'event_cancelled':
      return Icons.event_busy_outlined;
    case 'programme':
      return Icons.queue_music_outlined;
    case 'role_changed':
      return Icons.manage_accounts_outlined;
    case 'message':
      return Icons.chat_bubble_outline;
    case 'contribution':
    case 'contribution_asked':
      return Icons.volunteer_activism;
    case 'payment_recorded':
      return Icons.payments_outlined;
    case 'payment_reversed':
      return Icons.undo;
    case 'receipt_issued':
      return Icons.receipt_long_outlined;
    case 'payment_claim':
      return Icons.mark_email_unread_outlined;
    case 'claim_rejected':
      return Icons.cancel_outlined;
    case 'choir_request':
    case 'choir_request_approved':
    case 'choir_request_rejected':
      return Icons.church_outlined;
    default:
      return Icons.notifications_none;
  }
}

/// The dashboard tab to open when a notification is tapped, or null to stay.
/// Tabs: 0 dashboard, 1 choirs, 3 music, 8 events.
int? notificationTab(String kind) {
  switch (kind) {
    case 'join_request':
    case 'member_request':
    case 'request_in_review':
    case 'request_resolved':
    case 'request_rejected':
    case 'role_changed':
    case 'choir_request':
    case 'choir_request_rejected':
    case 'message':
      return 0;
    case 'join_approved':
    case 'join_rejected':
    case 'choir_request_approved':
      return 1;
    case 'event':
    case 'event_cancelled':
      return 8;
    case 'programme':
      return 3;
    case 'contribution':
    case 'contribution_asked':
    case 'payment_recorded':
    case 'payment_reversed':
    case 'receipt_issued':
    case 'payment_claim':
    case 'claim_rejected':
      return 5;
    default:
      return null;
  }
}

/// "14:05" for today, "12 Nov" for this year, "12 Nov 2025" otherwise.
String notificationTime(DateTime when, DateTime now) {
  final sameDay =
      when.year == now.year && when.month == now.month && when.day == now.day;
  if (sameDay) return DateFormat('HH:mm').format(when);
  if (when.year == now.year) return DateFormat('d MMM').format(when);
  return DateFormat('d MMM yyyy').format(when);
}
