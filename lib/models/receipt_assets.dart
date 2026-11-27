import 'dart:convert';
import 'dart:typed_data';

/// The signature and stamp that were on a receipt when it was issued, with the
/// name and title of the person who signs (migration 065).
class ReceiptAssets {
  const ReceiptAssets({
    this.signature,
    this.stamp,
    this.signerName = '',
    this.signerTitle = '',
    this.language,
  });

  factory ReceiptAssets.fromJson(Map<String, dynamic> j) {
    Uint8List? image(Object? v) {
      final s = '${v ?? ''}';
      if (s.isEmpty) return null;
      try {
        return base64Decode(s);
      } catch (_) {
        return null;
      }
    }

    return ReceiptAssets(
      signature: image(j['signature']),
      stamp: image(j['stamp']),
      signerName: '${j['signer_name'] ?? ''}',
      signerTitle: '${j['signer_title'] ?? ''}',
      language: j['language'] == 'en' || j['language'] == 'sw'
          ? '${j['language']}'
          : null,
    );
  }

  final Uint8List? signature;
  final Uint8List? stamp;
  final String signerName;
  final String signerTitle;

  /// 'en' or 'sw' when the choir chose the language of its receipts.
  final String? language;

  bool get isEmpty =>
      signature == null &&
      stamp == null &&
      signerName.isEmpty &&
      signerTitle.isEmpty &&
      language == null;
}
