import 'package:flutter/material.dart';

/// The kinds of in-app notification a person can switch off. Notifications
/// about their own membership (join requests and decisions, member requests,
/// role changes, choir requests) are essential and always arrive.
const notificationCategories = [
  'events',
  'payments',
  'messages',
  'community',
  'projects',
];

/// The category a kind of notification belongs to, or null when it is
/// essential. This is the same rule as `notification_category()` in
/// migration 087, which is what really decides what is delivered.
String? notificationCategory(String kind) {
  switch (kind) {
    case 'event':
    case 'event_cancelled':
    case 'event_changed':
    case 'programme':
      return 'events';
    case 'contribution':
    case 'contribution_asked':
    case 'payment_recorded':
    case 'payment_reversed':
    case 'receipt_issued':
    case 'payment_claim':
    case 'claim_rejected':
      return 'payments';
    case 'message':
    case 'community_announcement':
      return 'messages';
    case 'community_comment':
    case 'community_reply':
    case 'community_reaction':
      return 'community';
  }
  return kind.startsWith('project_') ? 'projects' : null;
}

IconData notificationCategoryIcon(String category) => switch (category) {
  'events' => Icons.event_outlined,
  'payments' => Icons.payments_outlined,
  'messages' => Icons.campaign_outlined,
  'community' => Icons.forum_outlined,
  _ => Icons.assignment_outlined,
};

/// What is switched on, given what is saved: everything not saved is on.
Map<String, bool> withDefaults(Map<String, bool> saved) => {
  for (final c in notificationCategories) c: saved[c] ?? true,
};
