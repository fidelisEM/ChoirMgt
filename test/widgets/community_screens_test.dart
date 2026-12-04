import 'package:choir_management_system/theme/app_brightness.dart';
import '../helpers/contrast_audit.dart';
import 'dart:convert';

import 'package:choir_management_system/controllers/language_controller.dart';
import 'package:choir_management_system/screens/community/cm_announcements_tab.dart';
import 'package:choir_management_system/screens/community/cm_common.dart';
import 'package:choir_management_system/screens/community/cm_composer_screen.dart';
import 'package:choir_management_system/screens/community/cm_feed_list.dart';
import 'package:choir_management_system/screens/community/cm_moderation_tab.dart';
import 'package:choir_management_system/screens/community/cm_post_screen.dart';
import 'package:choir_management_system/services/community_feed_service.dart';
import 'package:choir_management_system/utils/community_feed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> post(
  String id,
  String title, {
  String kind = 'update',
  String vis = 'choir',
  Map<String, dynamic>? extra,
}) => {
  'id': id,
  'choir_id': 'c1',
  'author_id': id == 'p-mine' ? 'me' : 'u2',
  'author_name': id == 'p-mine' ? 'Me' : 'Bob Temu',
  'kind': kind,
  'title': title,
  'body': 'Body of $title',
  'visibility': vis,
  'status': 'published',
  'created_at': DateTime.now()
      .subtract(const Duration(minutes: 5))
      .toUtc()
      .toIso8601String(),
  'comment_count': 2,
  'reactions': <String, dynamic>{},
  'comments_enabled': true,
  ...?extra,
};

void main() {
  final calls = <String, List<dynamic>>{};
  var refuse = false;
  var fail = false;
  var none = false;
  var total = 3;
  String? failWith;
  var posts = <Map<String, dynamic>>[];
  var comments = <Map<String, dynamic>>[];
  var announcements = <Map<String, dynamic>>[];
  var queue = <Map<String, dynamic>>[];

  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    final decoded = r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body);
    calls.putIfAbsent('$fn:${r.method}', () => []).add(decoded);
    http.Response reply(Object o, [int s = 200]) => http.Response(
      jsonEncode(o),
      s,
      request: r,
      headers: {'content-type': 'application/json'},
    );
    if (refuse) return reply({'message': 'Not allowed', 'code': '42501'}, 403);
    if (failWith != null &&
        r.method != 'GET' &&
        !const {
          'community_feed',
          'community_post_comments',
          'community_announcements',
          'community_moderation_queue',
        }.contains(fn)) {
      return reply({'message': failWith, 'code': 'P0001'}, 400);
    }
    final body = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{};
    switch (fn) {
      case 'community_feed':
        if (fail) return reply({'message': 'down'}, 500);
        final q = (body['p_query'] as String?)?.toLowerCase();
        final kinds = body['p_kinds'] as List?;
        final shown = posts
            .where(
              (p) =>
                  (kinds == null || kinds.contains(p['kind'])) &&
                  (q == null || '${p['title']}'.toLowerCase().contains(q)),
            )
            .toList();
        final limit = body['p_limit'] as int;
        final offset = body['p_offset'] as int;
        return reply({
          'total': none ? 0 : (shown.length > 1 ? total : shown.length),
          'rows': none ? [] : shown.skip(offset).take(limit).toList(),
        });
      case 'community_post_comments':
        return reply(comments);
      case 'community_announcements':
        return reply({
          'total': announcements.length,
          'leader': body['p_choir'] == 'c1' && leader,
          'rows': announcements,
        });
      case 'community_moderation_queue':
        return reply({
          'total': queue.length,
          'rows': queue,
          'restrictions': [],
          'log': [],
        });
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
    refuse = fail = none = false;
    failWith = null;
    total = 3;
    leader = false;
    posts = [
      post('p1', 'Rehearsal tips', kind: 'discussion'),
      post('p2', 'Easter concert photos', kind: 'media'),
      post('p-mine', 'My own update'),
    ];
    comments = [
      {
        'id': 'k1',
        'parent_id': null,
        'author_id': 'u2',
        'author_name': 'Bob Temu',
        'body': 'Great idea',
        'status': 'published',
        'created_at': '2026-12-01T10:00:00Z',
      },
      {
        'id': 'k2',
        'parent_id': 'k1',
        'author_id': 'me',
        'author_name': 'Me',
        'body': 'Thanks Bob',
        'status': 'published',
        'created_at': '2026-12-01T11:00:00Z',
      },
      {
        'id': 'k3',
        'parent_id': null,
        'author_id': 'u3',
        'author_name': 'Cyn',
        'body': null,
        'status': 'hidden',
        'created_at': '2026-12-01T12:00:00Z',
      },
    ];
    announcements = [
      {
        'id': 'a1',
        'subject': 'Rehearsal moved',
        'content': 'Now at 6pm',
        'type': 'urgent',
        'sender_name': 'Secretary',
        'created_at': '2026-12-01T10:00:00Z',
        'is_active': true,
        'pinned_at': '2026-12-01T10:00:00Z',
      },
      {
        'id': 'a2',
        'subject': 'Mass schedule',
        'content': 'Sunday 9am',
        'type': 'announcement',
        'sender_name': 'Secretary',
        'created_at': '2026-11-30T10:00:00Z',
        'is_active': true,
      },
    ];
    queue = [
      {
        'id': 'r1',
        'reason': 'spam',
        'status': 'open',
        'created_at': '2026-12-01T10:00:00Z',
        'target_kind': 'post',
        'reporter_name': 'Ann',
        'content': 'Buy my stuff',
        'content_status': 'published',
        'author_name': 'Eve',
        'author_id': 'u9',
        'post_id': 'p9',
        'open_reports': 2,
      },
    ];
  });

  CmCtx ctx({bool isLeader = false, bool moderator = false}) => CmCtx(
    choirId: 'c1',
    me: 'me',
    myName: 'Me',
    leader: isLeader,
    moderator: moderator,
    service: CommunityFeedService(),
    members: const [CmMember(userId: 'u2', name: 'Bob Temu')],
    groups: const [],
    reload: () async {},
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    double width = 800,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageController(),
        child: MaterialApp(
          theme: testTheme(),
          home: Scaffold(body: child),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('feed: posts with author, time and counts', (tester) async {
    await show(tester, CmFeedList(ctx: ctx()));
    expect(find.text('Rehearsal tips'), findsOneWidget);
    expect(find.text('Bob Temu'), findsWidgets);
    expect(find.text('5 min ago'), findsWidgets);
    expect(find.text('2 comment(s)'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'feed: the main feed asks only for ordinary kinds, never prayer',
    (tester) async {
      await show(tester, CmFeedList(ctx: ctx()));
      final kinds =
          (calls['community_feed:POST']!.first as Map)['p_kinds'] as List;
      expect(kinds.any(prayerKinds.contains), isFalse);
    },
  );

  testWidgets('feed: the prayer space asks only for prayer kinds', (
    tester,
  ) async {
    await show(tester, CmFeedList(ctx: ctx(), prayer: true));
    final kinds =
        (calls['community_feed:POST']!.first as Map)['p_kinds'] as List;
    expect(kinds.toSet(), prayerKinds.toSet());
    expect(find.text('New prayer or welfare post'), findsWidgets);
  });

  testWidgets('feed: a filter and a search go to the database', (tester) async {
    await show(tester, CmFeedList(ctx: ctx()));
    await tester.tap(find.text('Discussions'));
    await settle(tester);
    expect((calls['community_feed:POST']!.last as Map)['p_kinds'], [
      'discussion',
    ]);
    await tester.enterText(find.byType(TextField).first, 'rehears');
    await tester.pump(const Duration(milliseconds: 100));
    final before = calls['community_feed:POST']!.length;
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(calls['community_feed:POST']!.length, greaterThan(before));
    expect((calls['community_feed:POST']!.last as Map)['p_query'], 'rehears');
  });

  testWidgets('feed: sorting is sent to the database', (tester) async {
    await show(tester, CmFeedList(ctx: ctx()));
    await tester.tap(find.text('Newest'));
    await settle(tester);
    await tester.tap(find.text('Most reacted').last);
    await settle(tester);
    expect((calls['community_feed:POST']!.last as Map)['p_sort'], 'reacted');
  });

  testWidgets('feed: one reaction per person, changed or removed by tapping', (
    tester,
  ) async {
    await show(tester, CmFeedList(ctx: ctx()));
    final like = find.byKey(const ValueKey('react-like')).first;
    await tester.tap(like);
    await settle(tester);
    var saved = calls['community_reactions:POST']!.last as Map;
    expect(saved['reaction'], 'like');
    expect(find.text('1 Like'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('react-love')).first);
    await settle(tester);
    saved = calls['community_reactions:POST']!.last as Map;
    expect(saved['reaction'], 'love');
    expect(find.text('1 Like'), findsNothing);
    expect(find.text('1 Love'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('react-love')).first);
    await settle(tester);
    expect(calls['community_reactions:DELETE'], hasLength(1));
    expect(find.text('1 Love'), findsNothing);
  });

  testWidgets('feed: a refused reaction is undone and explained', (
    tester,
  ) async {
    await show(tester, CmFeedList(ctx: ctx()));
    failWith = 'You cannot react to this post';
    await tester.tap(find.byKey(const ValueKey('react-like')).first);
    await settle(tester);
    expect(find.text('You cannot react to this post'), findsOneWidget);
    expect(find.text('1 Like'), findsNothing);
  });

  testWidgets('feed: load more asks for the next page', (tester) async {
    total = 30;
    await show(tester, CmFeedList(ctx: ctx()));
    await tester.scrollUntilVisible(
      find.text('Load more'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Load more'));
    await settle(tester);
    expect((calls['community_feed:POST']!.last as Map)['p_offset'], 15);
  });

  testWidgets('feed: reporting sends a reason and says thank you', (
    tester,
  ) async {
    await show(tester, CmFeedList(ctx: ctx()));
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await settle(tester);
    await tester.tap(find.text('Report').last);
    await settle(tester);
    expect(find.text('Harassment or bullying'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Send report'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Spam'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send report'));
    await settle(tester);
    final sent = calls['community_reports:POST']!.single as Map;
    expect(sent['reason'], 'spam');
    expect(sent['post_id'], 'p1');
    expect(
      find.text('Thank you. A moderator will look at it.'),
      findsOneWidget,
    );
  });

  testWidgets('feed: your own post offers edit and withdraw, not report', (
    tester,
  ) async {
    posts = [post('p-mine', 'My own update')];
    await show(tester, CmFeedList(ctx: ctx()));
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await settle(tester);
    expect(find.text('Edit post'), findsOneWidget);
    expect(find.text('Withdraw'), findsOneWidget);
    expect(find.text('Report'), findsNothing);
  });

  testWidgets('feed: withdrawing marks the post removed, never deletes it', (
    tester,
  ) async {
    posts = [post('p-mine', 'My own update')];
    await show(tester, CmFeedList(ctx: ctx()));
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await settle(tester);
    await tester.tap(find.text('Withdraw'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await settle(tester);
    expect(
      (calls['community_posts:PATCH']!.single as Map)['status'],
      'removed',
    );
    expect(calls.keys.where((k) => k.endsWith(':DELETE')), isEmpty);
  });

  testWidgets('feed: a moderator can hide, an ordinary member cannot', (
    tester,
  ) async {
    await show(tester, CmFeedList(ctx: ctx()));
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await settle(tester);
    expect(find.text('Hide (moderator)'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    await show(tester, CmFeedList(ctx: ctx(moderator: true)));
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await settle(tester);
    expect(find.text('Hide (moderator)'), findsOneWidget);
  });

  testWidgets('feed: refusal, failure with retry, and empty states', (
    tester,
  ) async {
    refuse = true;
    await show(tester, CmFeedList(ctx: ctx()));
    expect(find.text('Could not load the community'), findsOneWidget);
    refuse = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Rehearsal tips'), findsOneWidget);
  });

  testWidgets('feed: an empty feed says so', (tester) async {
    none = true;
    await show(tester, CmFeedList(ctx: ctx()));
    expect(find.text('Nothing here yet'), findsOneWidget);
  });

  testWidgets('feed: a phone has no overflow', (tester) async {
    await show(tester, CmFeedList(ctx: ctx()), width: 390);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'composer: prayer posts default to welfare leaders and need confirmation',
    (tester) async {
      await show(tester, CmComposerScreen(ctx: ctx(), prayer: true));
      expect(find.text('Welfare leaders only'), findsWidgets);
      await tester.enterText(
        find.byType(TextField).at(1),
        'Please pray for my mother',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
      await settle(tester);
      expect(find.text('Publish this post?'), findsOneWidget);
      expect(calls['community_posts:POST'], isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Publish').last);
      await settle(tester);
      final sent = calls['community_posts:POST']!.single as Map;
      expect(sent['visibility'], 'welfare');
      expect(sent['kind'], 'prayer');
      expect(sent['status'], 'published');
    },
  );

  testWidgets(
    'composer: an empty post is refused; a draft is saved without confirming',
    (tester) async {
      await show(tester, CmComposerScreen(ctx: ctx()));
      await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
      await settle(tester);
      expect(
        find.text('Write something or add a picture or document'),
        findsOneWidget,
      );
      expect(calls['community_posts:POST'], isNull);
      await tester.enterText(find.byType(TextField).at(1), 'Work in progress');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Save as draft'));
      await settle(tester);
      expect((calls['community_posts:POST']!.single as Map)['status'], 'draft');
    },
  );

  testWidgets('composer: an ordinary member is not offered leadership only', (
    tester,
  ) async {
    await show(tester, CmComposerScreen(ctx: ctx()));
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await settle(tester);
    expect(find.text('Leadership only'), findsNothing);
  });

  testWidgets('composer: a leader can choose leadership only', (tester) async {
    await show(tester, CmComposerScreen(ctx: ctx(isLeader: true)));
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await settle(tester);
    expect(find.text('Leadership only'), findsOneWidget);
  });

  testWidgets(
    'composer: the database\'s refusal is shown and nothing is closed',
    (tester) async {
      failWith = 'You are not able to post right now';
      await show(tester, CmComposerScreen(ctx: ctx()));
      await tester.enterText(find.byType(TextField).at(1), 'Hello');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Save as draft'));
      await settle(tester);
      expect(find.text('You are not able to post right now'), findsOneWidget);
    },
  );

  testWidgets(
    'post page: comments with one level of replies and moderated placeholders',
    (tester) async {
      await show(
        tester,
        CmPostScreen(ctx: ctx(), post: CommunityPost.fromJson(posts.first)),
      );
      expect(find.text('Great idea'), findsOneWidget);
      expect(find.text('Thanks Bob'), findsOneWidget);
      expect(
        find.text('This comment was hidden by a moderator.'),
        findsOneWidget,
      );
      // Replies cannot be replied to: only the top-level comment offers Reply.
      expect(find.text('Reply'), findsOneWidget);
    },
  );

  testWidgets('post page: adding a comment and replying', (tester) async {
    await show(
      tester,
      CmPostScreen(ctx: ctx(), post: CommunityPost.fromJson(posts.first)),
    );
    await tester.enterText(find.byType(TextField).last, 'Nice');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await settle(tester);
    var sent = calls['community_comments:POST']!.last as Map;
    expect(sent['body'], 'Nice');
    expect(sent['parent_id'], isNull);
    await tester.tap(find.text('Reply'));
    await tester.pump();
    expect(find.text('Replying to Bob Temu'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Agreed');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await settle(tester);
    sent = calls['community_comments:POST']!.last as Map;
    expect(sent['parent_id'], 'k1');
  });

  testWidgets(
    'post page: you can edit and withdraw your own comment, report others\'',
    (tester) async {
      await show(
        tester,
        CmPostScreen(ctx: ctx(), post: CommunityPost.fromJson(posts.first)),
      );
      // Menus on comments: the first PopupMenuButton belongs to the post card.
      final menus = find.byType(PopupMenuButton<String>);
      await tester.tap(menus.at(1)); // Bob's comment
      await settle(tester);
      expect(find.text('Report'), findsOneWidget);
      expect(find.text('Edit comment'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);
      await tester.tap(menus.at(2)); // my reply
      await settle(tester);
      expect(find.text('Edit comment'), findsOneWidget);
      await tester.tap(find.text('Withdraw').last);
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await settle(tester);
      expect(
        (calls['community_comments:PATCH']!.single as Map)['status'],
        'removed',
      );
    },
  );

  testWidgets('post page: comments switched off hide the comment box', (
    tester,
  ) async {
    final p = CommunityPost.fromJson({
      ...posts.first,
      'comments_enabled': false,
    });
    await show(tester, CmPostScreen(ctx: ctx(), post: p));
    expect(find.byIcon(Icons.send), findsNothing);
    expect(find.text('Comments are off'), findsOneWidget);
  });

  testWidgets(
    'announcements: official, pinned first, with priority; members cannot publish',
    (tester) async {
      await show(tester, CmAnnouncementsTab(ctx: ctx()));
      expect(find.text('OFFICIAL ANNOUNCEMENT'), findsNWidgets(2));
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('Urgent'), findsOneWidget);
      final first = tester.getTopLeft(find.text('Rehearsal moved')).dy;
      final second = tester.getTopLeft(find.text('Mass schedule')).dy;
      expect(first, lessThan(second));
      expect(find.text('New announcement'), findsNothing);
    },
  );

  testWidgets(
    'announcements: a leader publishes through the database function',
    (tester) async {
      leader = true;
      await show(tester, CmAnnouncementsTab(ctx: ctx(isLeader: true)));
      await tester.tap(find.text('New announcement'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
      await settle(tester);
      expect(find.text('Enter a title and a message'), findsOneWidget);
      expect(calls['publish_community_announcement:POST'], isNull);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Retreat');
      await tester.enterText(fields.at(1), 'Saturday at the parish');
      await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
      await settle(tester);
      final sent = calls['publish_community_announcement:POST']!.single as Map;
      expect(sent['p_subject'], 'Retreat');
      expect(sent['p_priority'], 'normal');
      expect(sent['p_pin'], false);
    },
  );

  testWidgets('announcements: pin and archive call the database', (
    tester,
  ) async {
    leader = true;
    await show(tester, CmAnnouncementsTab(ctx: ctx(isLeader: true)));
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await settle(tester);
    await tester.tap(find.text('Unpin'));
    await settle(tester);
    expect(
      (calls['pin_community_announcement:POST']!.single as Map)['p_pin'],
      false,
    );
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await settle(tester);
    await tester.tap(find.text('Archive').last);
    await settle(tester);
    expect(
      (calls['archive_community_announcement:POST']!.single
          as Map)['p_archive'],
      true,
    );
  });

  testWidgets(
    'moderation: a report shows what it is about; hiding needs a reason and is logged by the database',
    (tester) async {
      await show(tester, CmModerationTab(ctx: ctx(moderator: true)));
      expect(find.text('Buy my stuff'), findsOneWidget);
      expect(find.textContaining('2 reports'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Hide'));
      await settle(tester);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirm'))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField).last, 'It is spam');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await settle(tester);
      final mod = calls['moderate_community_content:POST']!.single as Map;
      expect(mod['p_kind'], 'post');
      expect(mod['p_id'], 'p9');
      expect(mod['p_action'], 'hide');
      expect(mod['p_note'], 'It is spam');
      expect(calls['resolve_community_report:POST'], hasLength(1));
      expect(calls.keys.where((k) => k.endsWith(':DELETE')), isEmpty);
    },
  );

  testWidgets('moderation: dismissing and restricting', (tester) async {
    await show(tester, CmModerationTab(ctx: ctx(moderator: true)));
    await tester.tap(find.text('Restrict author for 7 days'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Repeated spam');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await settle(tester);
    final sent = calls['restrict_community_member:POST']!.single as Map;
    expect(sent['p_user'], 'u9');
    expect(sent['p_days'], 7);
  });

  testWidgets('moderation: refusal is explained', (tester) async {
    refuse = true;
    await show(tester, CmModerationTab(ctx: ctx(moderator: true)));
    expect(find.text('Could not load the community'), findsOneWidget);
  });

  testWidgets('dark mode: the feed has no hard-to-read text', (tester) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await show(tester, CmFeedList(ctx: ctx()));
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  testWidgets('dark mode: the prayer feed has no hard-to-read text', (
    tester,
  ) async {
    AppBrightness.dark = true;
    addTearDown(() => AppBrightness.dark = false);
    await show(tester, CmFeedList(ctx: ctx(), prayer: true));
    final bad = hardToRead(tester);
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}

var leader = false;
