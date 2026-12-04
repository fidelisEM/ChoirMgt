import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/inapp_notification.dart';
import '../services/inapp_notification_service.dart';

/// Keeps the notification list and the unread count fresh while someone is
/// signed in, checking again every minute.
class NotificationController extends ChangeNotifier {
  NotificationController({InAppNotificationService? service})
    : _service = service ?? InAppNotificationService();

  final InAppNotificationService _service;
  Timer? _timer;
  List<AppNotification> _items = [];
  bool _loading = false;

  List<AppNotification> get items => _items;
  bool get loading => _loading;
  int get unread => _items.where((n) => !n.isRead).length;

  /// Starts checking. Safe to call again; it does not stack up timers.
  void start() {
    _timer?.cancel();
    refresh();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
  }

  /// Stops checking and forgets the list. It does not notify, so it is safe
  /// to call while a screen is being closed.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _items = [];
  }

  Future<void> refresh() async {
    _loading = true;
    final fresh = await _service.recent();
    _items = fresh;
    _loading = false;
    notifyListeners();
  }

  Future<void> markRead(AppNotification n) async {
    if (n.isRead) return;
    _items = [for (final i in _items) i.id == n.id ? i.markedRead() : i];
    notifyListeners();
    await _service.markRead(n.id);
  }

  Future<void> markAllRead() async {
    _items = [for (final i in _items) i.markedRead()];
    notifyListeners();
    await _service.markAllRead();
  }

  Future<void> remove(AppNotification n) async {
    _items = [
      for (final i in _items)
        if (i.id != n.id) i,
    ];
    notifyListeners();
    await _service.delete(n.id);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
