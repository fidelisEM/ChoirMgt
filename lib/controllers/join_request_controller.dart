import 'package:flutter/foundation.dart';
import '../models/models.dart';
import '../services/join_request_service.dart';
import '../services/member_service.dart';

/// Adds [userId] to [choirId] as a member. Succeeds without changes when the
/// person is already a member.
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

  List<JoinRequestModel> _requests = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<JoinRequestModel> get requests => _requests;
  List<JoinRequestModel> get pending =>
      _requests.where((r) => r.isPending).toList();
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

  Future<bool> requestToJoin({
    required String choirId,
    required String userId,
    String? message,
  }) {
    return _service.createRequest(
      choirId: choirId,
      userId: userId,
      message: message,
    );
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
