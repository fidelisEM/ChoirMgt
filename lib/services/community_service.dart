import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../utils/community_helpers.dart';

/// Directory, gallery and certificates. What each person may see is decided
/// by the database (migration 029).
class CommunityService {
  SupabaseClient get _supabase => Supabase.instance.client;

  static const _bucket = 'choir-gallery';

  // ----------------------------------------------------------- directory
  Future<List<DirectoryEntry>> directory(String choirId) async {
    try {
      final rows = await _supabase.rpc(
        'choir_directory',
        params: {'p_choir': choirId},
      );
      return (rows as List)
          .map<DirectoryEntry>(
            (r) => DirectoryEntry.fromJson(Map<String, dynamic>.from(r as Map)),
          )
          .toList();
    } catch (e) {
      debugPrint('Could not load the directory: $e');
      return [];
    }
  }

  Future<bool> setDirectoryVisibility(String choirId, bool visible) async {
    try {
      await _supabase.rpc(
        'set_directory_visibility',
        params: {'p_choir': choirId, 'p_visible': visible},
      );
      return true;
    } catch (e) {
      debugPrint('Could not change the directory setting: $e');
      return false;
    }
  }

  // ------------------------------------------------------------- gallery
  Future<List<GalleryItem>> gallery(String choirId) async {
    try {
      final rows = await _supabase
          .from('gallery_items')
          .select()
          .eq('choir_id', choirId)
          .order('created_at', ascending: false);
      return rows.map<GalleryItem>(GalleryItem.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load the gallery: $e');
      return [];
    }
  }

  /// Short-lived links to the private photo files, by storage path.
  Future<Map<String, String>> signedUrls(List<String> paths) async {
    if (paths.isEmpty) return {};
    try {
      final signed = await _supabase.storage
          .from(_bucket)
          .createSignedUrls(paths, 3600);
      return {
        for (final s in signed)
          if (s.signedUrl.isNotEmpty) s.path: s.signedUrl,
      };
    } catch (e) {
      debugPrint('Could not sign the photo links: $e');
      return {};
    }
  }

  /// A photo goes in as pending; a moderator's own upload is approved at once.
  Future<bool> addPhoto({
    required String choirId,
    required Uint8List bytes,
    required String fileName,
    required String album,
    required String caption,
    required String uploadedBy,
    required bool moderator,
  }) async {
    final path = galleryPath(choirId, const Uuid().v4(), fileName);
    try {
      await _supabase.storage
          .from(_bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      await _supabase.from('gallery_items').insert({
        'choir_id': choirId,
        'album': album.trim().isEmpty ? 'General' : album.trim(),
        'caption': caption.trim(),
        'kind': 'photo',
        'file_path': path,
        'status': moderator ? 'approved' : 'pending',
        'uploaded_by': uploadedBy,
      });
      return true;
    } catch (e) {
      debugPrint('Could not add the photo: $e');
      return false;
    }
  }

  Future<bool> addVideo({
    required String choirId,
    required String url,
    required String album,
    required String caption,
    required String uploadedBy,
    required bool moderator,
  }) async {
    try {
      await _supabase.from('gallery_items').insert({
        'choir_id': choirId,
        'album': album.trim().isEmpty ? 'General' : album.trim(),
        'caption': caption.trim(),
        'kind': 'video',
        'video_url': url.trim(),
        'status': moderator ? 'approved' : 'pending',
        'uploaded_by': uploadedBy,
      });
      return true;
    } catch (e) {
      debugPrint('Could not add the video: $e');
      return false;
    }
  }

  Future<bool> setGalleryStatus(String id, GalleryStatus status) async {
    try {
      final rows = await _supabase
          .from('gallery_items')
          .update({'status': status.name})
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not change the gallery item: $e');
      return false;
    }
  }

  Future<bool> deleteGalleryItem(GalleryItem item) async {
    try {
      final rows = await _supabase
          .from('gallery_items')
          .delete()
          .eq('id', item.id)
          .select('id');
      if (rows.isNotEmpty && item.filePath != null) {
        await _supabase.storage.from(_bucket).remove([item.filePath!]);
      }
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not delete the gallery item: $e');
      return false;
    }
  }

  // -------------------------------------------------------- certificates
  static const _certSelect =
      '*, users!certificates_user_id_fkey(full_name), choirs!certificates_choir_id_fkey(name)';

  /// The signed-in member's own certificates.
  Future<List<CertificateModel>> myCertificates(String userId) async {
    try {
      final rows = await _supabase
          .from('certificates')
          .select(_certSelect)
          .eq('user_id', userId)
          .order('issued_on', ascending: false);
      return rows.map<CertificateModel>(CertificateModel.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load my certificates: $e');
      return [];
    }
  }

  /// Every certificate in the choir, for the people who issue them.
  Future<List<CertificateModel>> choirCertificates(String choirId) async {
    try {
      final rows = await _supabase
          .from('certificates')
          .select(_certSelect)
          .eq('choir_id', choirId)
          .order('issued_on', ascending: false);
      return rows.map<CertificateModel>(CertificateModel.fromJson).toList();
    } catch (e) {
      debugPrint('Could not load certificates: $e');
      return [];
    }
  }

  Future<bool> issueCertificate({
    required String choirId,
    required String userId,
    required String kind,
    required String title,
    required String note,
    required String issuedBy,
  }) async {
    try {
      // The member's ID is written on the certificate as it stands today.
      String memberCode = '';
      try {
        final row = await _supabase
            .from('choir_members')
            .select('registration_number')
            .eq('choir_id', choirId)
            .eq('user_id', userId)
            .maybeSingle();
        memberCode = (row?['registration_number'] ?? '') as String;
      } catch (_) {
        // A certificate without the ID is still a certificate.
      }
      final row = {
        'choir_id': choirId,
        'user_id': userId,
        'kind': kind,
        'title': title.trim(),
        'note': note.trim(),
        'issued_by': issuedBy,
      };
      try {
        await _supabase.from('certificates').insert({
          ...row,
          'member_code': memberCode,
        });
      } on PostgrestException {
        // The column comes with migration 039; until it is run, issue the
        // certificate without the ID rather than not at all.
        await _supabase.from('certificates').insert(row);
      }
      return true;
    } catch (e) {
      debugPrint('Could not issue the certificate: $e');
      return false;
    }
  }

  /// Checks a certificate by the code in its QR code. Works without signing
  /// in. Returns null when no certificate has that code.
  Future<Map<String, dynamic>?> verifyCertificate(String code) async {
    try {
      final rows = await _supabase.rpc(
        'verify_certificate',
        params: {'p_code': code},
      );
      final list = rows as List;
      if (list.isEmpty) return null;
      return Map<String, dynamic>.from(list.first as Map);
    } catch (e) {
      debugPrint('Could not verify the certificate: $e');
      return null;
    }
  }

  Future<bool> withdrawCertificate(String id) async {
    try {
      final rows = await _supabase
          .from('certificates')
          .delete()
          .eq('id', id)
          .select('id');
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('Could not withdraw the certificate: $e');
      return false;
    }
  }
}
