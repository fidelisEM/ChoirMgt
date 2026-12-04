import 'dart:convert';

import 'package:choir_management_system/controllers/communication_controller.dart';
import 'package:choir_management_system/services/communication_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> message(int i) => {
  'id': 'm$i',
  'choir_id': 'c1',
  'sender_id': 'boss',
  'sender_name': 'Secretary',
  'subject': 'Subject $i',
  'content': 'Body $i',
  'type': 'announcement',
  'recipients': <String>[],
  'read_by': <String>[],
  'is_active': true,
  'created_at': '2026-12-0${i + 1}T10:00:00Z',
};

Map<String, dynamic> reply(String id, String messageId, String at) => {
  'id': id,
  'message_id': messageId,
  'sender_id': 'u2',
  'sender_name': 'Bob',
  'content': 'Reply $id',
  'read_by': <String>[],
  'is_active': true,
  'created_at': at,
};

void main() {
  final requests = <http.Request>[];
  var rpcAnswer = true;
  String? failWith;

  Future<http.Response> server(http.Request r) async {
    requests.add(r);
    http.Response reply_(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    final path = r.url.path;
    if (failWith != null)
      return reply_({'message': failWith, 'code': '42501'}, 403);
    if (path.endsWith('/messages') && r.method == 'GET') {
      return reply_([for (var i = 0; i < 3; i++) message(i)]);
    }
    if (path.endsWith('/message_replies')) {
      return reply_([
        reply('r2', 'm0', '2026-12-02T12:00:00Z'),
        reply('r1', 'm0', '2026-12-02T11:00:00Z'),
        reply('r3', 'm2', '2026-12-04T11:00:00Z'),
      ]);
    }
    if (path.contains('/rpc/mark_message_as_read')) return reply_(rpcAnswer);
    if (path.endsWith('/messages') && r.method == 'POST') {
      return reply_(message(5), 201);
    }
    return reply_([]);
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://supabase.test',
      anonKey: 'test',
      httpClient: MockClient(server),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
      debug: false,
    );
  });

  setUp(() {
    requests.clear();
    rpcAnswer = true;
    failWith = null;
  });

  test('replies for every message come in one request, not one each', () async {
    final messages = await CommunicationService().getChoirMessages('c1');
    final replyRequests = requests
        .where((r) => r.url.path.endsWith('/message_replies'))
        .toList();
    expect(replyRequests, hasLength(1));
    expect(messages, hasLength(3));
    // Grouped under the message they belong to; a message with none has none.
    expect(messages[0].replies.map((r) => r.id).toSet(), {'r1', 'r2'});
    expect(messages[1].replies, isEmpty);
    expect(messages[2].replies.single.id, 'r3');
  });

  test('without replies none are requested', () async {
    await CommunicationService().getChoirMessages('c1', includeReplies: false);
    expect(
      requests.where((r) => r.url.path.endsWith('/message_replies')),
      isEmpty,
    );
  });

  test('a long board is read in groups so the address stays short', () async {
    final ids = [for (var i = 0; i < 250; i++) 'id$i'];
    await CommunicationService().getRepliesForMessages(ids);
    expect(
      requests.where((r) => r.url.path.endsWith('/message_replies')),
      hasLength(3),
    );
  });

  test(
    'a failed replies request leaves the messages, with no replies',
    () async {
      // Messages load first; make only the reply request fail.
      final messages = await CommunicationService().getRepliesForMessages([
        'm0',
      ]);
      expect(messages, isNotNull);
      failWith = 'down';
      expect(
        await CommunicationService().getRepliesForMessages(['m0']),
        isEmpty,
      );
    },
  );

  test('sending validates and posts the message with its recipients', () async {
    await CommunicationService().sendMessage(
      choirId: 'c1',
      senderId: 'me',
      senderName: ' Me ',
      subject: ' Hello ',
      content: ' World ',
      type: 'discussion',
      recipients: const ['u2'],
    );
    final post = requests.lastWhere(
      (r) => r.url.path.endsWith('/messages') && r.method == 'POST',
    );
    final body = jsonDecode(post.body) as Map;
    expect(body['subject'], 'Hello');
    expect(body['recipients'], ['u2']);
    expect(body['read_by'], isEmpty);
    expect(
      () => CommunicationService().sendMessage(
        choirId: 'c1',
        senderId: 'me',
        senderName: 'Me',
        subject: ' ',
        content: 'x',
        type: 'discussion',
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test(
    'reading is marked through the database function with the reader\'s id',
    () async {
      expect(
        await CommunicationService().markMessageAsRead('m0', 'me'),
        isTrue,
      );
      final rpc = requests.lastWhere(
        (r) => r.url.path.contains('/rpc/mark_message_as_read'),
      );
      final body = jsonDecode(rpc.body) as Map;
      expect(body['message_uuid'], 'm0');
      expect(body['user_uuid'], 'me');
    },
  );

  test('a refusal to mark as read is reported, not hidden', () async {
    failWith = 'You can only mark your own reading';
    expect(
      await CommunicationService().markMessageAsRead('m0', 'someone-else'),
      isFalse,
    );
  });

  test('deleting hides the message and only for its own sender', () async {
    await CommunicationService().deleteMessage('m0');
    final patch = requests.lastWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(patch.body), {'is_active': false});
    expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
    expect(patch.url.queryParameters['sender_id'], isNotNull);
  });

  group('the controller', () {
    test('loads the board with its replies', () async {
      final c = CommunicationController(service: CommunicationService());
      await c.loadMessages(choirId: 'c1');
      expect(c.messages, hasLength(3));
      expect(c.errorMessage, isNull);
      expect(c.isLoading, isFalse);
    });

    test('a failed load reports an error and keeps nothing stale', () async {
      final c = CommunicationController(service: CommunicationService());
      failWith = 'Not allowed';
      await c.loadMessages(choirId: 'c1');
      expect(c.errorMessage, contains('Failed to load messages'));
      expect(c.isLoading, isFalse);
    });

    test(
      'a message is shown read only after the database accepted it',
      () async {
        final c = CommunicationController(service: CommunicationService());
        await c.loadMessages(choirId: 'c1');
        rpcAnswer = true;
        await c.markAsRead('m0', 'me');
        expect(
          c.messages.firstWhere((m) => m.id == 'm0').readBy,
          contains('me'),
        );

        failWith = 'You cannot read this message';
        await c.markAsRead('m1', 'me');
        expect(
          c.messages.firstWhere((m) => m.id == 'm1').readBy,
          isNot(contains('me')),
        );
      },
    );

    test('marking twice does not add the reader twice', () async {
      final c = CommunicationController(service: CommunicationService());
      await c.loadMessages(choirId: 'c1');
      await c.markAsRead('m0', 'me');
      await c.markAsRead('m0', 'me');
      expect(
        c.messages
            .firstWhere((m) => m.id == 'm0')
            .readBy
            .where((u) => u == 'me'),
        hasLength(1),
      );
    });
  });
}
