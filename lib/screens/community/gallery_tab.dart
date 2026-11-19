import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/my_choir_permissions.dart';
import '../../models/models.dart';
import '../../services/community_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_permissions.dart';
import '../../utils/community_helpers.dart';
import '../../utils/helpers.dart';
import '../../widgets/ui_kit.dart';

/// Approved choir photos and videos, grouped by album. Members can submit
/// their own; a leader approves them before everyone sees them.
class GalleryTab extends StatefulWidget {
  const GalleryTab({super.key, required this.choirId});

  final String choirId;

  @override
  State<GalleryTab> createState() => _GalleryTabState();
}

class _GalleryTabState extends State<GalleryTab> {
  final _service = CommunityService();
  List<GalleryItem> _items = [];
  Map<String, String> _urls = {};
  bool _loading = true;

  String get _me => context.read<AuthController>().currentUser?.id ?? '';

  bool get _moderator {
    final perms = context.read<MyChoirPermissions>();
    return perms.can(ChoirPermission.manageEvents, widget.choirId) ||
        perms.can(ChoirPermission.manageCommitteeEvents, widget.choirId);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await _service.gallery(widget.choirId);
    final urls = await _service.signedUrls([
      for (final i in items)
        if (i.filePath != null) i.filePath!,
    ]);
    if (!mounted) return;
    setState(() {
      _items = items;
      _urls = urls;
      _loading = false;
    });
  }

  Future<({String album, String caption, String url})?> _ask({
    required bool video,
  }) async {
    final album = TextEditingController(text: 'General');
    final caption = TextEditingController();
    final url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          video ? context.tr('cmAddVideo') : context.tr('cmAddPhoto'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (video)
              TextField(
                controller: url,
                decoration: InputDecoration(
                  labelText: context.tr('cmVideoLink'),
                ),
              ),
            TextField(
              controller: album,
              decoration: InputDecoration(labelText: context.tr('cmAlbum')),
            ),
            TextField(
              controller: caption,
              decoration: InputDecoration(labelText: context.tr('cmCaption')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('evSave')),
          ),
        ],
      ),
    );
    final result = (album: album.text, caption: caption.text, url: url.text);
    album.dispose();
    caption.dispose();
    url.dispose();
    return ok == true ? result : null;
  }

  Future<void> _addPhoto() async {
    // A file chooser only: no camera. Listing the extensions, rather than
    // asking for "any image", keeps phones from offering the camera.
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    final file = picked?.files.firstOrNull;
    final bytes = file?.bytes;
    if (file == null || bytes == null || !mounted) return;
    if (bytes.length > 8 * 1024 * 1024) {
      if (mounted) Helpers.showErrorSnackbar(context.tr('cmTooBig'));
      return;
    }
    if (!mounted) return;
    final details = await _ask(video: false);
    if (details == null) return;
    final ok = await _service.addPhoto(
      choirId: widget.choirId,
      bytes: Uint8List.fromList(bytes),
      fileName: file.name,
      album: details.album,
      caption: details.caption,
      uploadedBy: _me,
      moderator: _moderator,
    );
    if (!mounted) return;
    _report(ok);
    await _load();
  }

  Future<void> _addVideo() async {
    final details = await _ask(video: true);
    if (details == null || details.url.trim().isEmpty) return;
    final ok = await _service.addVideo(
      choirId: widget.choirId,
      url: details.url,
      album: details.album,
      caption: details.caption,
      uploadedBy: _me,
      moderator: _moderator,
    );
    if (!mounted) return;
    _report(ok);
    await _load();
  }

  void _report(bool ok) {
    if (!ok) {
      Helpers.showErrorSnackbar(context.tr('evSaveFailed'));
    } else if (!_moderator) {
      Helpers.showSuccessSnackbar(context.tr('cmSubmitted'));
    } else {
      Helpers.showSuccessSnackbar(context.tr('evSaved'));
    }
  }

  Future<void> _setStatus(GalleryItem item, GalleryStatus status) async {
    await _service.setGalleryStatus(item.id, status);
    if (mounted) await _load();
  }

  Future<void> _delete(GalleryItem item) async {
    await _service.deleteGalleryItem(item);
    if (mounted) await _load();
  }

  void _open(GalleryItem item) {
    if (item.isPhoto) {
      final url = _urls[item.filePath];
      if (url == null) return;
      showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: InteractiveViewer(child: Image.network(url))),
              if (item.caption.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(item.caption),
                ),
            ],
          ),
        ),
      );
    } else if ((item.videoUrl ?? '').isNotEmpty) {
      launchUrl(
        Uri.parse(item.videoUrl!),
        mode: LaunchMode.externalApplication,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final moderator = _moderator;
    final approved = _items.where((i) => i.status == GalleryStatus.approved);
    final waiting = _items
        .where((i) => i.status == GalleryStatus.pending)
        .where((i) => moderator || i.uploadedBy == _me)
        .toList();
    final albums = groupByAlbum(approved.toList());

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          HeroHeader(
            icon: Icons.photo_library_rounded,
            title: context.tr('cmGallery'),
            stats: [
              HeroStat('${approved.length}', context.tr('cmGallery')),
              HeroStat('${albums.length}', context.tr('cmAlbum')),
              HeroStat('${waiting.length}', context.tr('cmWaitingApproval')),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: _addVideo,
                icon: const Icon(Icons.videocam_outlined, size: 18),
                label: Text(context.tr('cmAddVideo')),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _addPhoto,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: Text(context.tr('cmAddPhoto')),
              ),
            ],
          ),
          if (waiting.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              moderator
                  ? context.tr('cmWaitingApproval')
                  : context.tr('cmYourSubmissions'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            _grid(waiting, moderator: moderator, pending: true),
          ],
          if (albums.isEmpty && waiting.isEmpty)
            EmptyState(
              icon: Icons.photo_outlined,
              text: context.tr('cmGalleryEmpty'),
            ),
          for (final entry in albums.entries) ...[
            const SizedBox(height: 16),
            Text(
              entry.key,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
            const SizedBox(height: 8),
            _grid(entry.value, moderator: moderator),
          ],
        ],
      ),
    );
  }

  Widget _grid(
    List<GalleryItem> items, {
    required bool moderator,
    bool pending = false,
  }) {
    return GridView.extent(
      maxCrossAxisExtent: 160,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final item in items)
          Stack(
            fit: StackFit.expand,
            children: [
              InkWell(
                onTap: () => _open(item),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: item.isPhoto && _urls[item.filePath] != null
                      ? Image.network(_urls[item.filePath]!, fit: BoxFit.cover)
                      : Container(
                          color: AppColors.gray400.withValues(alpha: 0.2),
                          child: Icon(
                            item.isPhoto
                                ? Icons.image_outlined
                                : Icons.play_circle_outline,
                            size: 40,
                            color: AppColors.gray500,
                          ),
                        ),
                ),
              ),
              Positioned(
                right: 2,
                top: 2,
                child: PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 18),
                  onSelected: (v) {
                    switch (v) {
                      case 'approve':
                        _setStatus(item, GalleryStatus.approved);
                      case 'reject':
                        _setStatus(item, GalleryStatus.rejected);
                      case 'delete':
                        _delete(item);
                    }
                  },
                  itemBuilder: (context) => [
                    if (moderator && pending)
                      PopupMenuItem(
                        value: 'approve',
                        child: Text(context.tr('cmApprove')),
                      ),
                    if (moderator && pending)
                      PopupMenuItem(
                        value: 'reject',
                        child: Text(context.tr('reqReject')),
                      ),
                    if (moderator || item.uploadedBy == _me)
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(context.tr('pjDelete')),
                      ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}
