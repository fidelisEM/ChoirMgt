import 'package:choir_management_system/utils/community_feed.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> post(Map<String, dynamic> extra) => {
  'id': 'p1',
  'choir_id': 'c1',
  'author_id': 'u1',
  'author_name': 'Ann',
  'kind': 'update',
  'visibility': 'choir',
  'created_at': '2026-12-01T10:00:00Z',
  ...extra,
};

void main() {
  group('privacy defaults', () {
    test('prayer and welfare posts start with the welfare leaders only', () {
      for (final k in prayerKinds) {
        expect(defaultVisibility(k), 'welfare', reason: k);
      }
    });

    test('ordinary posts start with the whole choir', () {
      for (final k in mainFeedKinds) {
        expect(defaultVisibility(k), 'choir', reason: k);
      }
    });

    test('an ordinary member cannot choose leadership only', () {
      final o = visibilityOptions('update', leader: false, hasGroups: false);
      expect(o, ['choir']);
      expect(visibilityOptions('update', leader: true, hasGroups: true), [
        'choir',
        'leadership',
        'group',
      ]);
    });

    test(
      'prayer posts can be shared, kept to leaders, or kept private; not leadership',
      () {
        final o = visibilityOptions('prayer', leader: true, hasGroups: false);
        expect(o, containsAll(['choir', 'welfare', 'private']));
        expect(o, isNot(contains('leadership')));
      },
    );

    test('ordinary posts cannot be limited to welfare or private', () {
      final o = visibilityOptions('discussion', leader: true, hasGroups: true);
      expect(o, isNot(contains('welfare')));
      expect(o, isNot(contains('private')));
    });

    test('the main feed leaves prayer and welfare out', () {
      expect(mainFeedKinds.any(prayerKinds.contains), isFalse);
      for (final kinds in feedFilters.values) {
        if (kinds != null) expect(kinds.any(prayerKinds.contains), isFalse);
      }
    });
  });

  group('posts', () {
    String? problem({
      String title = '',
      String body = 'Hello',
      String visibility = 'choir',
      String? group,
      bool file = false,
    }) => postProblem(
      kind: 'update',
      title: title,
      body: body,
      visibility: visibility,
      groupId: group,
      hasAttachment: file,
    );

    test('text only is fine; empty is not; an attachment alone is fine', () {
      expect(problem(), isNull);
      expect(problem(body: '  '), 'cmPostEmpty');
      expect(problem(body: '', file: true), isNull);
      expect(problem(body: '', title: 'Only a title'), isNull);
    });

    test('length limits', () {
      expect(problem(body: 'x' * (maxBodyLength + 1)), 'cmBodyTooLong');
      expect(problem(title: 'x' * (maxTitleLength + 1)), 'cmTitleTooLong');
    });

    test('a group post needs a group', () {
      expect(problem(visibility: 'group'), 'cmPickGroup');
      expect(problem(visibility: 'group', group: 'g1'), isNull);
    });
  });

  group('attachments', () {
    test('images and documents are allowed, anything else is not', () {
      expect(attachmentKind('photo.JPG'), 'image');
      expect(attachmentKind('note.pdf'), 'document');
      expect(attachmentKind('sheet.xlsx'), 'document');
      expect(attachmentKind('run.exe'), isNull);
      expect(attachmentKind('noextension'), isNull);
      expect(attachmentKind('script.html'), isNull);
    });

    test('size limit and empty files', () {
      expect(attachmentProblem('a.png', 1000), isNull);
      expect(attachmentProblem('a.png', maxAttachmentBytes), isNull);
      expect(
        attachmentProblem('a.png', maxAttachmentBytes + 1),
        'cmFileTooBig',
      );
      expect(attachmentProblem('a.png', 0), 'cmFileEmpty');
      expect(attachmentProblem('a.exe', 10), 'cmBadFileType');
    });

    test('the type sent matches the file', () {
      expect(attachmentMime('a.png'), 'image/png');
      expect(attachmentMime('a.pdf'), 'application/pdf');
    });
  });

  group('reactions: one per person', () {
    test('tapping the same one removes it; another replaces it', () {
      expect(nextReaction(mine: 'like', tapped: 'like'), isNull);
      expect(nextReaction(mine: 'like', tapped: 'love'), 'love');
      expect(nextReaction(mine: null, tapped: 'pray'), 'pray');
    });

    test('counts move from the old reaction to the new one', () {
      final after = countsAfter({'like': 2, 'love': 1}, 'like', 'love');
      expect(after, {'like': 1, 'love': 2});
      expect(countsAfter({'like': 1}, 'like', null), isEmpty);
      expect(countsAfter({}, null, 'pray'), {'pray': 1});
      expect(totalCount(after), 3);
    });

    test('a post shows the change at once', () {
      final p = CommunityPost.fromJson(
        post({
          'reactions': {'like': 1},
          'my_reaction': 'like',
        }),
      );
      final q = p.withReaction('celebrate');
      expect(q.myReaction, 'celebrate');
      expect(q.reactions, {'celebrate': 1});
      expect(q.reactionTotal, 1);
      expect(p.withReaction(null).reactions, isEmpty);
    });
  });

  test('a post reads its fields, counts and draft state', () {
    final p = CommunityPost.fromJson(
      post({
        'title': 'Hi',
        'status': 'draft',
        'comment_count': 3,
        'reactions': {'love': 2},
        'i_reported': true,
      }),
    );
    expect(p.isDraft, isTrue);
    expect(p.commentCount, 3);
    expect(p.reactionTotal, 2);
    expect(p.iReported, isTrue);
    expect(p.commentsEnabled, isTrue);
  });

  test('comments are threaded one level, replies under their comment', () {
    CommunityComment c(String id, {String? parent}) => CommunityComment(
      id: id,
      parentId: parent,
      authorId: 'u',
      authorName: 'n',
      status: 'published',
      createdAt: DateTime(2026, 12, 1),
    );
    final list = threaded([
      c('a'),
      c('b'),
      c('a1', parent: 'a'),
      c('b1', parent: 'b'),
      c('a2', parent: 'a'),
    ]);
    expect(list.map((x) => x.id), ['a', 'a1', 'a2', 'b', 'b1']);
  });

  group('announcements', () {
    Announcement a(Map<String, dynamic> extra) => Announcement.fromJson({
      'id': '1',
      'subject': 'S',
      'content': 'C',
      'type': 'announcement',
      'sender_name': 'Sec',
      'created_at': '2026-12-01T10:00:00Z',
      'is_active': true,
      ...extra,
    });

    test('type reads as priority', () {
      expect(a({}).priority, 'normal');
      expect(a({'type': 'reminder'}).priority, 'important');
      expect(a({'type': 'urgent'}).priority, 'urgent');
    });

    test('pinned and expired', () {
      expect(a({}).pinned, isFalse);
      expect(a({'pinned_at': '2026-12-01T10:00:00Z'}).pinned, isTrue);
      final e = a({'expires_at': '2026-12-02T00:00:00Z'});
      expect(e.isExpired(DateTime.utc(2026, 12, 3)), isTrue);
      expect(e.isExpired(DateTime.utc(2026, 12, 1)), isFalse);
      expect(a({}).isExpired(DateTime.utc(2030)), isFalse);
    });
  });

  test('reports and the moderation queue are read', () {
    final q = ModerationQueue.fromJson({
      'total': 1,
      'rows': [
        {
          'id': 'r1',
          'reason': 'spam',
          'status': 'open',
          'created_at': '2026-12-01T10:00:00Z',
          'target_kind': 'post',
          'reporter_name': 'Bob',
          'content': 'Buy now',
          'content_status': 'published',
          'author_name': 'Eve',
          'author_id': 'u9',
          'post_id': 'p1',
          'open_reports': 3,
        },
      ],
      'restrictions': [],
      'log': [],
    });
    expect(q.reports.single.openReports, 3);
    expect(q.reports.single.targetKind, 'post');
    expect(q.reports.single.authorId, 'u9');
  });

  test('guidelines have eight principles', () {
    expect(defaultGuidelines, hasLength(8));
    expect(reportReasons, contains('privacy'));
    expect(reactionKinds, ['like', 'love', 'celebrate', 'support', 'pray']);
  });
}
