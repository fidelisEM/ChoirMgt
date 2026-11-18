import '../models/models.dart';

/// The directory narrowed by a name search and a voice part. An empty search
/// and a null voice part keep everyone.
List<DirectoryEntry> filterDirectory(
  List<DirectoryEntry> entries, {
  String query = '',
  String? voicePart,
}) {
  final q = query.trim().toLowerCase();
  return [
    for (final e in entries)
      if ((q.isEmpty || e.fullName.toLowerCase().contains(q)) &&
          (voicePart == null || e.voicePart == voicePart))
        e,
  ];
}

/// How many people sing each part, for the people with a voice part set.
Map<String, int> voicePartCounts(List<DirectoryEntry> entries) {
  final counts = <String, int>{};
  for (final e in entries) {
    final part = e.voicePart;
    if (part != null) counts[part] = (counts[part] ?? 0) + 1;
  }
  return counts;
}

/// Photos and videos grouped by album, albums in name order.
Map<String, List<GalleryItem>> groupByAlbum(List<GalleryItem> items) {
  final grouped = <String, List<GalleryItem>>{};
  for (final item in items) {
    grouped.putIfAbsent(item.album, () => []).add(item);
  }
  return Map.fromEntries(
    grouped.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}

/// A storage path for a photo: the choir folder first, which is what the
/// bucket's access rules check.
String galleryPath(String choirId, String id, String fileName) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot < 0 ? 'jpg' : fileName.substring(dot + 1).toLowerCase();
  final safe = RegExp(r'^[a-z0-9]{1,5}$').hasMatch(ext) ? ext : 'jpg';
  return '$choirId/$id.$safe';
}
