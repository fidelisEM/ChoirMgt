/// A single match returned by the `search-swahili-music` Edge Function.
///
/// This is distinct from [MusicModel]: it represents a song that only
/// exists on swahilimusicnotes.com and hasn't been saved into this app's
/// database yet.
class WebMusicSearchResult {
  const WebMusicSearchResult({
    required this.title,
    required this.sourceUrl,
    this.composer,
    this.pdfUrl,
    this.midiUrl,
  });

  factory WebMusicSearchResult.fromJson(Map<String, dynamic> json) {
    return WebMusicSearchResult(
      title: json['title']?.toString() ?? 'Unknown Title',
      sourceUrl: json['sourceUrl']?.toString() ?? '',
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

  bool get hasPdf => pdfUrl?.isNotEmpty == true;
  bool get hasMidi => midiUrl?.isNotEmpty == true;
}
