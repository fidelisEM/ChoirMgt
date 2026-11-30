import 'dart:typed_data';
import 'dart:ui' as ui;

/// The most a receipt picture is allowed to be once shrunk, in base64
/// characters. The database refuses anything larger.
const maxReceiptImageChars = 400000;

/// Shrinks a picture of a signature or a stamp to at most [maxSide] pixels on
/// its longest side and returns it as a PNG, so what is stored is small and in
/// a format the receipt can draw. Returns null when the bytes are not a
/// picture the device can read.
Future<Uint8List?> shrinkToPng(Uint8List bytes, {int maxSide = 500}) async {
  try {
    var codec = await ui.instantiateImageCodec(bytes);
    var frame = await codec.getNextFrame();
    final w = frame.image.width;
    final h = frame.image.height;
    if (w > maxSide || h > maxSide) {
      codec.dispose();
      frame.image.dispose();
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: w >= h ? maxSide : null,
        targetHeight: h > w ? maxSide : null,
      );
      frame = await codec.getNextFrame();
    }
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    codec.dispose();
    return data?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}
