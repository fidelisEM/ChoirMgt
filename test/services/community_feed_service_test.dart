import 'dart:convert';

import 'package:choir_management_system/services/community_feed_service.dart';
import 'package:choir_management_system/utils/community_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final calls = <String, List<dynamic>>{};
  String? failWith;

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    calls
        .putIfAbsent('$fn:${r.method}', () => [])
        .add(r.body.isEmpty ? {} : jsonDecode(r.body));
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (failWith != null)
      return reply({'message': failWith, 'code': '42501'}, 403);
    switch (fn) {
      case 'community_feed':
        return reply({
          'total': 1,
          'rows': [
            {
              'id': 'p',
              'choir_id': 'c',
              'author_id': 'u',
              'author_name': 'A',
              'kind': 'update',
              'visibility': 'choir',
              'created_at': '2026-12-01T10:00:00Z',
            },
          ],
        });
      case 'community_summary':
        return reply({
          'posts': 4,
          'announcements': 1,
          'contributors': 3,
          'comments': 9,
          'reports': 2,
          'moderation': 1,
        });
      case 'community_announcements':
        return reply({'total': 0, 'leader': true, 'rows': []});
      default:
        return reply([]);
    }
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
    calls.clear();
    failWith = null;
  });

  final svc = CommunityFeedService();

  test(
    'the feed is asked for by choir, kinds, group, search, sort and page',
    () async {
      final page = await svc.feed(
        'c1',
        const FeedQuery(
          kinds: ['discussion'],
          groupId: 'g1',
          text: ' choir ',
          sort: FeedSort.commented,
          page: 2,
          pageSize: 10,
        ),
      );
      final p = calls['community_feed:POST']!.single as Map;
      expect(p['p_choir'], 'c1');
      expect(p['p_kinds'], ['discussion']);
      expect(p['p_group'], 'g1');
      expect(p['p_query'], 'choir');
      expect(p['p_sort'], 'commented');
      expect(p['p_limit'], 10);
      expect(p['p_offset'], 20);
      expect(page.total, 1);
      expect(page.rows.single.authorName, 'A');
    },
  );

  test('a refusal is thrown, not shown as an empty feed', () async {
    failWith = 'Not allowed';
    expect(() => svc.feed('c1', const FeedQuery()), throwsA(anything));
  });

  test(
    'a text post goes in as published or as a draft, with its audience',
    () async {
      expect(
        await svc.createPost(
          choirId: 'c1',
          authorId: 'me',
          kind: 'prayer',
          title: ' ',
          body: ' Pray for us ',
          visibility: 'welfare',
          publish: true,
        ),
        isNull,
      );
      final row = calls['community_posts:POST']!.single as Map;
      expect(row['visibility'], 'welfare');
      expect(row['status'], 'published');
      expect(row['body'], 'Pray for us');
      expect(row['group_id'], isNull);
      expect(row['media_path'], isNull);
      await svc.createPost(
        choirId: 'c1',
        authorId: 'me',
        kind: 'update',
        title: 'T',
        body: 'B',
        visibility: 'group',
        groupId: 'g9',
        publish: false,
      );
      final draft = calls['community_posts:POST']!.last as Map;
      expect(draft['status'], 'draft');
      expect(draft['group_id'], 'g9');
    },
  );

  test('a group id is dropped when the post is not for a group', () async {
    await svc.createPost(
      choirId: 'c1',
      authorId: 'me',
      kind: 'update',
      title: 'T',
      body: 'B',
      visibility: 'choir',
      groupId: 'g9',
      publish: true,
    );
    expect((calls['community_posts:POST']!.single as Map)['group_id'], isNull);
  });

  test('the database\'s reason comes back when a post is refused', () async {
    failWith = 'You are not able to post right now';
    expect(
      await svc.createPost(
        choirId: 'c1',
        authorId: 'me',
        kind: 'update',
        title: '',
        body: 'x',
        visibility: 'choir',
        publish: true,
      ),
      contains('not able to post'),
    );
  });

  test(
    'a reaction is set, replaced or removed; there is one per person',
    () async {
      await svc.react('p1', 'me', 'like');
      await svc.react('p1', 'me', null);
      final up = calls['community_reactions:POST']!.single as Map;
      expect(up['post_id'], 'p1');
      expect(up['user_id'], 'me');
      expect(up['reaction'], 'like');
      expect(calls['community_reactions:DELETE'], hasLength(1));
    },
  );

  test(
    'comments and replies, edits and withdrawals; nothing is deleted',
    () async {
      await svc.addComment('p1', 'me', ' Hello ', parentId: 'k1');
      await svc.editComment('k2', ' Better ');
      await svc.withdrawComment('k2');
      final add = calls['community_comments:POST']!.single as Map;
      expect(add['body'], 'Hello');
      expect(add['parent_id'], 'k1');
      final patches = calls['community_comments:PATCH']!;
      expect((patches[0] as Map)['body'], 'Better');
      expect((patches[1] as Map)['status'], 'removed');
      expect(calls.keys.where((k) => k.endsWith(':DELETE')), isEmpty);
    },
  );

  test('a report names the reason and what it is about', () async {
    expect(
      await svc.report(
        reporterId: 'me',
        reason: 'harassment',
        details: ' rude ',
        commentId: 'k1',
      ),
      isNull,
    );
    final r = calls['community_reports:POST']!.single as Map;
    expect(r['reason'], 'harassment');
    expect(r['details'], 'rude');
    expect(r['comment_id'], 'k1');
    expect(r['post_id'], isNull);
  });

  test('official announcements go through the database functions', () async {
    await svc.publishAnnouncement(
      choirId: 'c1',
      subject: 'S',
      content: 'C',
      priority: 'urgent',
      expires: DateTime.utc(2027, 1, 1),
      pin: true,
    );
    final p = calls['publish_community_announcement:POST']!.single as Map;
    expect(p['p_priority'], 'urgent');
    expect(p['p_pin'], true);
    expect(p['p_expires'], '2027-01-01T00:00:00.000Z');
    await svc.pinAnnouncement('a1', false);
    await svc.archiveAnnouncement('a1', true);
    expect(calls['pin_community_announcement:POST'], hasLength(1));
    expect(calls['archive_community_announcement:POST'], hasLength(1));
    final list = await svc.announcements(
      'c1',
      archived: true,
      page: 1,
      size: 10,
    );
    expect(list.leader, isTrue);
    final q = calls['community_announcements:POST']!.single as Map;
    expect(q['p_archived'], true);
    expect(q['p_offset'], 10);
  });

  test('moderation hides or removes and is never a delete', () async {
    await svc.moderate('post', 'p1', 'hide', note: 'Spam');
    await svc.resolveReport('r1', 'resolved', note: 'Done');
    await svc.restrict('c1', 'u9', 7, 'Spam');
    await svc.liftRestriction('c1', 'u9');
    expect(
      (calls['moderate_community_content:POST']!.single as Map)['p_action'],
      'hide',
    );
    expect(
      (calls['restrict_community_member:POST']!.single as Map)['p_days'],
      7,
    );
    expect(calls.keys.where((k) => k.endsWith(':DELETE')), isEmpty);
  });

  test('activity totals are read; unreadable is null, not zero', () async {
    final s = await svc.summary(
      'c1',
      DateTime(2026, 12),
      DateTime(2026, 12, 31),
    );
    expect(s!.posts, 4);
    expect(
      (calls['community_summary:POST']!.single as Map)['p_from'],
      '2026-12-01',
    );
    failWith = 'down';
    expect(await svc.summary('c1', DateTime(2026), DateTime(2026, 2)), isNull);
  });
}
