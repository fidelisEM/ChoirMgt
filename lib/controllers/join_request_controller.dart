import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/join_request_service.dart';

/// What happened when someone asked to join a choir.
enum JoinOutcome { sent, alreadyMember, alreadyPending, failed }

class JoinRequestController extends ChangeNotifier {
  JoinRequestController({JoinRequestService? service})
    : _service = service ?? JoinRequestService();

  final JoinRequestService _service;

  static const _seenKey = 'seen_join_request_ids';

  List<JoinRequestModel> _requests = [];
  List<JoinRequestModel> _myRequests = [];
  Set<String> _myChoirIds = {};
  Set<String> _seen = {};
  bool _isLoading = false;
  String? _errorMessage;

  List<JoinRequestModel> get requests => _requests;
  List<JoinRequestModel> get pending =>
      _requests.where((r) => r.isPending).toList();
  List<JoinRequestModel> get myRequests => _myRequests;
  Set<String> get myChoirIds => _myChoirIds;

  /// Pending requests, plus approved or declined ones the person hasn't
  /// dismissed yet. Cancelled ones are never shown.
  List<JoinRequestModel> get myNotices => _myRequests
      .where(
        (r) =>
            r.isPending ||
            ((r.status == JoinRequestStatus.approved ||
                    r.status == JoinRequestStatus.rejected) &&
                !_seen.contains(r.id)),
      )
      .toList();

  bool hasPendingFor(String choirId) =>
      _myRequests.any((r) => r.isPending && r.choirId == choirId);

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> loadChoirRequests(String choirId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _requests = await _service.getChoirRequests(choirId);
    } catch (e) {
      _requests = [];
      _errorMessage = 'Could not load join requests: $e';
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadMyRequests(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      _seen = (prefs.getStringList(_seenKey) ?? const []).toSet();
    } catch (_) {
      _seen = {};
    }
    try {
      _myRequests = await _service.getMyRequests(userId);
      _myChoirIds = await _service.getMyChoirIds(userId);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Could not load your requests: $e';
    }
    _isLoading = false;
    notifyListeners();
  }

  /// Hides an approved or declined request from the dashboard.
  Future<void> dismiss(String requestId) async {
    _seen.add(requestId);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_seenKey, _seen.toList());
    } catch (_) {
      // Only remembered for this session.
    }
  }

  Future<bool> cancel(String requestId, String userId) async {
    final ok = await _service.cancel(requestId);
    await loadMyRequests(userId);
    return ok;
  }

  Future<JoinOutcome> requestToJoin({
    required String choirId,
    required String userId,
    String? message,
  }) async {
    if (_myChoirIds.contains(choirId)) return JoinOutcome.alreadyMember;
    if (hasPendingFor(choirId)) return JoinOutcome.alreadyPending;
    final sent = await _service.createRequest(
      choirId: choirId,
      userId: userId,
      message: message,
    );
    if (!sent) return JoinOutcome.failed;
    await loadMyRequests(userId);
    return JoinOutcome.sent;
  }

  /// Approves a request. The server adds the person and marks the request
  /// approved in one step, and refuses a person answering their own request.
  Future<bool> approve(JoinRequestModel request) async {
    _errorMessage = null;
    final error = await _service.approve(request.id);
    await loadChoirRequests(request.choirId);
    if (error != null) {
      _errorMessage = error;
      notifyListeners();
    }
    return error == null;
  }

  Future<bool> reject(JoinRequestModel request, {String? response}) async {
    _errorMessage = null;
    final error = await _service.reject(request.id, response: response);
    await loadChoirRequests(request.choirId);
    if (error != null) {
      _errorMessage = error;
      notifyListeners();
    }
    return error == null;
  }
}
