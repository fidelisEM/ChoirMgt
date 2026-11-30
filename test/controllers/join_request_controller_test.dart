import 'package:choir_management_system/controllers/join_request_controller.dart';
import 'package:choir_management_system/models/models.dart';
import 'package:choir_management_system/services/join_request_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeJoinRequestService implements JoinRequestService {
  FakeJoinRequestService(this.rows);

  List<JoinRequestModel> rows;
  bool reviewSucceeds = true;
  final reviews = <String>[];

  @override
  Future<List<JoinRequestModel>> getChoirRequests(
    String choirId, {
    JoinRequestStatus? status,
  }) async => rows.where((r) => r.choirId == choirId).toList();

  @override
  Future<bool> review({
    required String requestId,
    required JoinRequestStatus status,
    required String reviewerId,
  }) async {
    reviews.add('$requestId:${status.name}');
    if (!reviewSucceeds) return false;
    rows = [
      for (final r in rows)
        if (r.id == requestId)
          JoinRequestModel(
            id: r.id,
            choirId: r.choirId,
            userId: r.userId,
            status: status,
            createdAt: r.createdAt,
            userName: r.userName,
          )
        else
          r,
    ];
    return true;
  }

  Set<String> memberOf = {};
  bool createSucceeds = true;
  int created = 0;

  @override
  Future<List<JoinRequestModel>> getMyRequests(String userId) async =>
      rows.where((r) => r.userId == userId).toList();

  @override
  Future<Set<String>> getMyChoirIds(String userId) async => memberOf;

  @override
  Future<bool> createRequest({
    required String choirId,
    required String userId,
    String? message,
  }) async {
    created++;
    if (!createSucceeds) return false;
    rows = [
      ...rows,
      JoinRequestModel(
        id: 'new$created',
        choirId: choirId,
        userId: userId,
        status: JoinRequestStatus.pending,
        createdAt: DateTime(2026, 11, 2),
      ),
    ];
    return true;
  }

  @override
  Future<bool> cancel(String requestId) async {
    rows = [
      for (final r in rows)
        if (r.id == requestId)
          JoinRequestModel(
            id: r.id,
            choirId: r.choirId,
            userId: r.userId,
            status: JoinRequestStatus.cancelled,
            createdAt: r.createdAt,
          )
        else
          r,
    ];
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

JoinRequestModel request(
  String id, {
  String user = 'u1',
  String choir = 'c1',
  JoinRequestStatus status = JoinRequestStatus.pending,
}) => JoinRequestModel(
  id: id,
  choirId: choir,
  userId: user,
  status: status,
  createdAt: DateTime(2026, 11, 1),
  userName: 'Asha',
);

void main() {
  group('JoinRequestModel.fromJson', () {
    test('reads the joined user and choir names', () {
      final model = JoinRequestModel.fromJson({
        'id': 'r1',
        'choir_id': 'c1',
        'user_id': 'u1',
        'status': 'approved',
        'created_at': '2026-11-01T10:00:00Z',
        'users': {'full_name': 'Asha', 'email': 'a@x.org', 'phone_number': '1'},
        'choirs': {'name': 'Holy Family'},
      });
      expect(model.status, JoinRequestStatus.approved);
      expect(model.userName, 'Asha');
      expect(model.choirName, 'Holy Family');
      expect(model.isPending, isFalse);
    });

    test('treats an unknown status as pending and tolerates missing joins', () {
      final model = JoinRequestModel.fromJson({
        'id': 'r1',
        'choir_id': 'c1',
        'user_id': 'u1',
        'status': 'weird',
        'created_at': 'not a date',
      });
      expect(model.isPending, isTrue);
      expect(model.userName, '');
    });
  });

  group('JoinRequestController', () {
    test('approve adds the member, then marks the request approved', () async {
      final service = FakeJoinRequestService([request('r1')]);
      final added = <String>[];
      final controller = JoinRequestController(
        service: service,
        addMember: ({required userId, required choirId}) async {
          added.add('$userId@$choirId');
          return true;
        },
      );

      final ok = await controller.approve(request('r1'), 'boss');

      expect(ok, isTrue);
      expect(added, ['u1@c1']);
      expect(service.reviews, ['r1:approved']);
      expect(controller.pending, isEmpty);
    });

    test(
      'approve leaves the request pending when adding the member fails',
      () async {
        final service = FakeJoinRequestService([request('r1')]);
        final controller = JoinRequestController(
          service: service,
          addMember: ({required userId, required choirId}) async => false,
        );

        final ok = await controller.approve(request('r1'), 'boss');

        expect(ok, isFalse);
        expect(service.reviews, isEmpty);
        expect(controller.errorMessage, contains('Asha'));
      },
    );

    test(
      'approve reports a problem if the request could not be marked',
      () async {
        final service = FakeJoinRequestService([request('r1')])
          ..reviewSucceeds = false;
        final controller = JoinRequestController(
          service: service,
          addMember: ({required userId, required choirId}) async => true,
        );

        final ok = await controller.approve(request('r1'), 'boss');

        expect(ok, isFalse);
        expect(controller.errorMessage, contains('Added to the choir'));
      },
    );

    test('reject marks the request rejected without adding a member', () async {
      final service = FakeJoinRequestService([
        request('r1'),
        request('r2', user: 'u2'),
      ]);
      var addCalls = 0;
      final controller = JoinRequestController(
        service: service,
        addMember: ({required userId, required choirId}) async {
          addCalls++;
          return true;
        },
      );

      final ok = await controller.reject(request('r1'), 'boss');

      expect(ok, isTrue);
      expect(addCalls, 0);
      expect(controller.pending.map((r) => r.id), ['r2']);
    });
  });

  group('JoinRequestController (the requester)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'shows pending requests and undismissed decisions, not cancelled',
      () async {
        final service = FakeJoinRequestService([
          request('a'),
          request('b', choir: 'c2', status: JoinRequestStatus.approved),
          request('c', choir: 'c3', status: JoinRequestStatus.rejected),
          request('d', choir: 'c4', status: JoinRequestStatus.cancelled),
        ]);
        final controller = JoinRequestController(service: service);

        await controller.loadMyRequests('u1');

        expect(controller.myNotices.map((r) => r.id), ['a', 'b', 'c']);
      },
    );

    test(
      'dismissing a decision hides it but never a pending request',
      () async {
        final service = FakeJoinRequestService([
          request('a'),
          request('b', choir: 'c2', status: JoinRequestStatus.approved),
        ]);
        final controller = JoinRequestController(service: service);
        await controller.loadMyRequests('u1');

        await controller.dismiss('b');
        await controller.dismiss('a');

        expect(controller.myNotices.map((r) => r.id), ['a']);
      },
    );

    test('a dismissed decision stays hidden after a reload', () async {
      final service = FakeJoinRequestService([
        request('b', status: JoinRequestStatus.approved),
      ]);
      final first = JoinRequestController(service: service);
      await first.loadMyRequests('u1');
      await first.dismiss('b');

      final second = JoinRequestController(service: service);
      await second.loadMyRequests('u1');

      expect(second.myNotices, isEmpty);
    });

    test('cancel removes the pending request from the notices', () async {
      final service = FakeJoinRequestService([request('a')]);
      final controller = JoinRequestController(service: service);
      await controller.loadMyRequests('u1');

      await controller.cancel('a', 'u1');

      expect(controller.myNotices, isEmpty);
    });

    test(
      'requestToJoin sends a request for a choir the person is not in',
      () async {
        final service = FakeJoinRequestService([]);
        final controller = JoinRequestController(service: service);
        await controller.loadMyRequests('u1');

        final outcome = await controller.requestToJoin(
          choirId: 'c1',
          userId: 'u1',
        );

        expect(outcome, JoinOutcome.sent);
        expect(controller.hasPendingFor('c1'), isTrue);
      },
    );

    test(
      'requestToJoin refuses members and duplicates without calling the service',
      () async {
        final service = FakeJoinRequestService([request('a', choir: 'c2')])
          ..memberOf = {'c1'};
        final controller = JoinRequestController(service: service);
        await controller.loadMyRequests('u1');

        expect(
          await controller.requestToJoin(choirId: 'c1', userId: 'u1'),
          JoinOutcome.alreadyMember,
        );
        expect(
          await controller.requestToJoin(choirId: 'c2', userId: 'u1'),
          JoinOutcome.alreadyPending,
        );
        expect(service.created, 0);
      },
    );

    test('requestToJoin reports a failed insert', () async {
      final service = FakeJoinRequestService([])..createSucceeds = false;
      final controller = JoinRequestController(service: service);

      expect(
        await controller.requestToJoin(choirId: 'c1', userId: 'u1'),
        JoinOutcome.failed,
      );
    });
  });
}
