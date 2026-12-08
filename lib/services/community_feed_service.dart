import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../utils/community_feed.dart';

/// The community feed, comments, reactions, announcements, groups and
/// moderation, through the tables and functions of migration 083. The
/// database decides who may read or change what; each call returns the
/// database's own reason when it refuses.
class CommunityFeedService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String? _blank(String? v) =>
      v == null || v.trim().isEmpty ? null : v.trim();

  Future<String?> _run(Future<dynamic> Function() run, String what) async {
    try {
      await run();
      return null;
    } on PostgrestException catch (e) {
      debugPrint('Community: could not $what: ${e.message}');
      return e.message;
    } catch (e) {
      debugPrint('Community: could not $what: $e');
      return '$e';
    }
  }

  // ----------------------------------------------------------------- feed

  /// One page of posts the signed-in person may read. Throws if the person
  /// may not see this choir's community, or the read fails.
  Future<FeedPage> feed(String choirId, FeedQuery q) async {
    final r = await _supabase.rpc(
      'community_feed',
      params: {
        'p_choir': choirId,
        'p_kinds': q.kinds,
        'p_group': q.groupId,
        'p_query': q.text.trim().isEmpty ? null : q.text.trim(),
        'p_sort': q.sort.value,
        'p_drafts': q.drafts,
        'p_limit': q.pageSize,
        'p_offset': q.page * q.pageSize,
      },
    );
    return FeedPage.fromJson(Map<String, dynamic>.from(r as Map));
  }

  /// Saves a post as a draft or publishes it. [attachment] is stored in the
  /// private bucket first; if the post is then refused the file is removed.
  /// Returns null on success, otherwise the reason to show.
  Future<String?> createPost({
    required String choirId,
    required String authorId,
    required String kind,
    required String title,
    required String body,
    required String visibility,
    required bool publish,
    String? groupId,
    String? aboutUserId,
    bool commentsEnabled = true,
    PickedAttachment? attachment,
  }) async {
    String? path;
    if (attachment != null) {
      final safe = attachment.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      path = '$choirId/${const Uuid().v4()}_$safe';
      try {
        await _supabase.storage
            .from('community-media')
            .uploadBinary(
              path,
              attachment.bytes,
              fileOptions: FileOptions(contentType: attachment.mime),
            );
      } catch (e) {
        debugPrint('Community: upload: $e');
        return '$e';
      }
    }
    final err = await _run(
      () => _supabase.from('community_posts').insert({
        'choir_id': choirId,
        'author_id': authorId,
        'kind': kind,
        'title': title.trim(),
        'body': body.trim(),
        'visibility': visibility,
        'group_id': visibility == 'group' ? groupId : null,
        'about_user_id': aboutUserId,
        'comments_enabled': commentsEnabled,
        'media_path': path,
        'media_name': attachment?.name,
        'media_kind': attachment?.kind,
        'status': publish ? 'published' : 'draft',
      }),
      'save the post',
    );
    if (err != null && path != null) {
      try {
        await _supabase.storage.from('community-media').remove([path]);
      } catch (_) {}
    }
    return err;
  }

  Future<String?> editPost(
    String id, {
    required String title,
    required String body,
    bool? publish,
    bool? commentsEnabled,
    String? visibility,
  }) => _run(
    () => _supabase
        .from('community_posts')
        .update({
          'title': title.trim(),
          'body': body.trim(),
          if (publish == true) 'status': 'published',
          if (commentsEnabled != null) 'comments_enabled': commentsEnabled,
          if (visibility != null) 'visibility': visibility,
        })
        .eq('id', id),
    'change the post',
  );

  /// The author withdraws a post. It is kept, not erased.
  Future<String?> withdrawPost(String id) => _run(
    () => _supabase
        .from('community_posts')
        .update({'status': 'removed'})
        .eq('id', id),
    'withdraw the post',
  );

  /// A short-lived link to a private picture or document.
  Future<String?> mediaUrl(String path) async {
    try {
      return await _supabase.storage
          .from('community-media')
          .createSignedUrl(path, 600);
    } catch (e) {
      debugPrint('Community: media url: $e');
      return null;
    }
  }

  // ------------------------------------------------------------ reactions

  /// Sets the person's one reaction on a post, or clears it with null.
  Future<String?> react(String postId, String userId, String? reaction) =>
      _run(() async {
        if (reaction == null) {
          await _supabase
              .from('community_reactions')
              .delete()
              .eq('post_id', postId)
              .eq('user_id', userId);
        } else {
          await _supabase.from('community_reactions').upsert({
            'post_id': postId,
            'user_id': userId,
            'reaction': reaction,
          });
        }
      }, 'save the reaction');

  // ------------------------------------------------------------- comments

  Future<List<CommunityComment>> comments(String postId) async {
    try {
      final r = await _supabase.rpc(
        'community_post_comments',
        params: {'p_post': postId},
      );
      return [
        for (final c in (r as List))
          CommunityComment.fromJson(Map<String, dynamic>.from(c as Map)),
      ];
    } catch (e) {
      debugPrint('Community: comments: $e');
      return [];
    }
  }

  Future<String?> addComment(
    String postId,
    String authorId,
    String body, {
    String? parentId,
  }) => _run(
    () => _supabase.from('community_comments').insert({
      'post_id': postId,
      'author_id': authorId,
      'body': body.trim(),
      'parent_id': parentId,
    }),
    'add the comment',
  );

  Future<String?> editComment(String id, String body) => _run(
    () => _supabase
        .from('community_comments')
        .update({'body': body.trim()})
        .eq('id', id),
    'change the comment',
  );

  Future<String?> withdrawComment(String id) => _run(
    () => _supabase
        .from('community_comments')
        .update({'status': 'removed'})
        .eq('id', id),
    'withdraw the comment',
  );

  // -------------------------------------------------------------- reports

  Future<String?> report({
    required String reporterId,
    required String reason,
    String? details,
    String? postId,
    String? commentId,
  }) => _run(
    () => _supabase.from('community_reports').insert({
      'reporter_id': reporterId,
      'reason': reason,
      'details': _blank(details),
      'post_id': postId,
      'comment_id': commentId,
      // The database sets the real choir from what is reported.
      'choir_id': '00000000-0000-0000-0000-000000000000',
    }),
    'send the report',
  );

  // -------------------------------------------------------- announcements

  Future<({List<Announcement> rows, int total, bool leader})> announcements(
    String choirId, {
    bool archived = false,
    int page = 0,
    int size = 20,
  }) async {
    final r = await _supabase.rpc(
      'community_announcements',
      params: {
        'p_choir': choirId,
        'p_archived': archived,
        'p_limit': size,
        'p_offset': page * size,
      },
    );
    final j = Map<String, dynamic>.from(r as Map);
    return (
      rows: [
        for (final a in (j['rows'] as List? ?? const []))
          Announcement.fromJson(Map<String, dynamic>.from(a as Map)),
      ],
      total: (j['total'] as num?)?.toInt() ?? 0,
      leader: j['leader'] == true,
    );
  }

  Future<String?> publishAnnouncement({
    required String choirId,
    required String subject,
    required String content,
    String priority = 'normal',
    DateTime? expires,
    bool pin = false,
  }) => _run(
    () => _supabase.rpc(
      'publish_community_announcement',
      params: {
        'p_choir': choirId,
        'p_subject': subject,
        'p_content': content,
        'p_priority': priority,
        'p_expires': expires?.toUtc().toIso8601String(),
        'p_pin': pin,
      },
    ),
    'publish the announcement',
  );

  Future<String?> updateAnnouncement(
    String id, {
    required String subject,
    required String content,
    required String priority,
    DateTime? expires,
  }) => _run(
    () => _supabase.rpc(
      'update_community_announcement',
      params: {
        'p_id': id,
        'p_subject': subject,
        'p_content': content,
        'p_priority': priority,
        'p_expires': expires?.toUtc().toIso8601String(),
      },
    ),
    'change the announcement',
  );

  Future<String?> pinAnnouncement(String id, bool pin) => _run(
    () => _supabase.rpc(
      'pin_community_announcement',
      params: {'p_id': id, 'p_pin': pin},
    ),
    'pin the announcement',
  );

  Future<String?> archiveAnnouncement(String id, bool archive) => _run(
    () => _supabase.rpc(
      'archive_community_announcement',
      params: {'p_id': id, 'p_archive': archive},
    ),
    'archive the announcement',
  );

  // --------------------------------------------------------------- groups

  Future<List<CommunityGroup>> groups(String choirId) async {
    try {
      final r = await _supabase.rpc(
        'community_groups_list',
        params: {'p_choir': choirId},
      );
      return [
        for (final g in (r as List))
          CommunityGroup.fromJson(Map<String, dynamic>.from(g as Map)),
      ];
    } catch (e) {
      debugPrint('Community: groups: $e');
      return [];
    }
  }

  Future<String?> createGroup({
    required String choirId,
    required String name,
    required String description,
    required String adminUserId,
  }) => _run(
    () => _supabase.rpc(
      'create_community_group',
      params: {
        'p_choir': choirId,
        'p_name': name,
        'p_description': description,
        'p_admin': adminUserId,
      },
    ),
    'create the group',
  );

  Future<List<Map<String, dynamic>>> groupPeople(String groupId) async {
    try {
      final r = await _supabase.rpc(
        'community_group_people',
        params: {'p_group': groupId},
      );
      return [for (final p in (r as List)) Map<String, dynamic>.from(p as Map)];
    } catch (e) {
      debugPrint('Community: group people: $e');
      return [];
    }
  }

  Future<String?> addGroupMember(String groupId, String userId, String by) =>
      _run(
        () => _supabase.from('community_group_members').insert({
          'group_id': groupId,
          'user_id': userId,
          'added_by': by,
        }),
        'add the member',
      );

  Future<String?> removeGroupMember(String groupId, String userId) => _run(
    () => _supabase
        .from('community_group_members')
        .delete()
        .eq('group_id', groupId)
        .eq('user_id', userId),
    'remove the member',
  );

  // ----------------------------------------------------------- moderation

  Future<ModerationQueue?> moderation(
    String choirId, {
    String status = 'open',
  }) async {
    try {
      final r = await _supabase.rpc(
        'community_moderation_queue',
        params: {'p_choir': choirId, 'p_status': status},
      );
      return ModerationQueue.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Community: moderation: $e');
      return null;
    }
  }

  /// [kind] is post or comment; [action] is hide, restore or remove.
  Future<String?> moderate(
    String kind,
    String id,
    String action, {
    String? note,
  }) => _run(
    () => _supabase.rpc(
      'moderate_community_content',
      params: {'p_kind': kind, 'p_id': id, 'p_action': action, 'p_note': note},
    ),
    'moderate',
  );

  Future<String?> resolveReport(String id, String status, {String? note}) =>
      _run(
        () => _supabase.rpc(
          'resolve_community_report',
          params: {'p_report': id, 'p_status': status, 'p_note': note},
        ),
        'close the report',
      );

  Future<String?> restrict(
    String choirId,
    String userId,
    int days,
    String reason,
  ) => _run(
    () => _supabase.rpc(
      'restrict_community_member',
      params: {
        'p_choir': choirId,
        'p_user': userId,
        'p_days': days,
        'p_reason': reason,
      },
    ),
    'restrict the member',
  );

  Future<String?> liftRestriction(String choirId, String userId) => _run(
    () => _supabase.rpc(
      'lift_community_restriction',
      params: {'p_choir': choirId, 'p_user': userId},
    ),
    'lift the restriction',
  );

  // ----------------------------------------------- guidelines and insight

  /// The choir's own guidelines, or null when it has not written any.
  Future<String?> guidelines(String choirId) async {
    try {
      final r = await _supabase
          .from('community_guidelines')
          .select('body')
          .eq('choir_id', choirId)
          .maybeSingle();
      return r?['body'] as String?;
    } catch (e) {
      debugPrint('Community: guidelines: $e');
      return null;
    }
  }

  Future<String?> setGuidelines(String choirId, String body) => _run(
    () => _supabase.rpc(
      'set_community_guidelines',
      params: {'p_choir': choirId, 'p_body': body},
    ),
    'save the guidelines',
  );

  Future<CommunitySummary?> summary(
    String choirId,
    DateTime from,
    DateTime to,
  ) async {
    try {
      final r = await _supabase.rpc(
        'community_summary',
        params: {'p_choir': choirId, 'p_from': _day(from), 'p_to': _day(to)},
      );
      return CommunitySummary.fromJson(Map<String, dynamic>.from(r as Map));
    } catch (e) {
      debugPrint('Community: summary: $e');
      return null;
    }
  }

  // ------------------------------------------------------------ recognition

  Future<bool> recognitionAllowed(String choirId, String userId) async {
    try {
      final r = await _supabase
          .from('choir_members')
          .select('allow_recognition')
          .eq('choir_id', choirId)
          .eq('user_id', userId)
          .maybeSingle();
      return r?['allow_recognition'] != false;
    } catch (_) {
      return true;
    }
  }

  Future<String?> setRecognitionAllowed(String choirId, bool allowed) => _run(
    () => _supabase.rpc(
      'set_recognition_allowed',
      params: {'p_choir': choirId, 'p_allowed': allowed},
    ),
    'save the choice',
  );
}
