import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/join_request_service.dart';
import '../services/member_service.dart';

/// Adds [userId] to [choirId] as a member. Succeeds without changes when the
/// person is already a member.
/// What happened when someone asked to join a choir.
enum JoinOutcome { sent, alreadyMember, alreadyPending, failed }

typedef AddMemberCallback =
    Future<bool> Function({required String userId, required String choirId});

class JoinRequestController extends ChangeNotifier {
  JoinRequestController({
    JoinRequestService? service,
    AddMemberCallback? addMember,
  }) : _service = service ?? JoinRequestService(),
       _addMember = addMember ?? _addWithMemberService;

  final JoinRequestService _service;
  final AddMemberCallback _addMember;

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

  static Future<bool> _addWithMemberService({
    required String userId,
    required String choirId,
  }) async {
    final members = MemberService();
    final already = await members.isUserAlreadyMember(
      userId: userId,
      choirId: choirId,
    );
    if (already) return true;
    final number = await members.generateRegistrationNumber(choirId);
    final member = await members.addMemberToChoir(
      userId: userId,
      choirId: choirId,
      registrationNumber: number,
    );
    return member != null;
  }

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

  /// Adds the person as a member first, then marks the request approved. If
  /// the second step fails the person is still a member and the request stays
  /// pending, so approving it again is safe.
  Future<bool> approve(JoinRequestModel request, String reviewerId) async {
    _errorMessage = null;
    final added = await _addMember(
      userId: request.userId,
      choirId: request.choirId,
    );
    if (!added) {
      _errorMessage = 'Could not add ${request.userName} to the choir';
      notifyListeners();
      return false;
    }
    final marked = await _service.review(
      requestId: request.id,
      status: JoinRequestStatus.approved,
      reviewerId: reviewerId,
    );
    await loadChoirRequests(request.choirId);
    if (!marked) {
      _errorMessage = 'Added to the choir, but the request was not updated';
      notifyListeners();
    }
    return marked;
  }

  Future<bool> reject(JoinRequestModel request, String reviewerId) async {
    _errorMessage = null;
    final marked = await _service.review(
      requestId: request.id,
      status: JoinRequestStatus.rejected,
      reviewerId: reviewerId,
    );
    await loadChoirRequests(request.choirId);
    if (!marked) {
      _errorMessage = 'Could not reject the request';
      notifyListeners();
    }
    return marked;
  }
}
