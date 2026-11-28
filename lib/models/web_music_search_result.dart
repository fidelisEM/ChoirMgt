/// A single match returned by the `search-swahili-music` Edge Function,
/// which now searches both swahilimusicnotes.com and IMSLP.
///
/// This is distinct from [MusicModel]: it represents a song that only
/// exists on the source site and hasn't been saved into this app's
/// database yet.
class WebMusicSearchResult {
  const WebMusicSearchResult({
    required this.title,
    required this.sourceUrl,
    required this.source,
    required this.downloadable,
    this.composer,
    this.pdfUrl,
    this.midiUrl,
  });

  factory WebMusicSearchResult.fromJson(Map<String, dynamic> json) {
    return WebMusicSearchResult(
      title: json['title']?.toString() ?? 'Unknown Title',
      sourceUrl: json['sourceUrl']?.toString() ?? '',
      source: json['source']?.toString() ?? 'swahilimusicnotes',
      // Missing only for results from before this field existed; those
      // were always the directly-downloadable swahilimusicnotes source.
      downloadable: json['downloadable'] as bool? ?? true,
      composer: json['composer']?.toString(),
      pdfUrl: json['pdfUrl']?.toString(),
      midiUrl: json['midiUrl']?.toString(),
    );
  }

  final String title;
  final String sourceUrl;
  final String? composer;
  final String? pdfUrl;
  final String? midiUrl;

  /// 'swahilimusicnotes' or 'imslp' - which site this came from.
  final String source;

  /// False for IMSLP: its files are behind a copyright-disclaimer page the
  /// person must accept themselves, so the app only opens it in the
  /// browser and never fetches or stores the PDF bytes itself.
  final bool downloadable;

  bool get hasPdf => pdfUrl?.isNotEmpty == true;
  bool get hasMidi => midiUrl?.isNotEmpty == true;
  String get sourceLabel => switch (source) {
    'imslp' => 'IMSLP',
    'kmn' => 'Katoliki Muziki Nota',
    _ => 'swahilimusicnotes.com',
  };
}
