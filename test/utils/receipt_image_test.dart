import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:choir_management_system/utils/receipt_image.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> png(int w, int h) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF204060),
  );
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<ui.Image> decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

void main() {
  testWidgets('a big picture is shrunk to the longest side', (tester) async {
    await tester.runAsync(() async {
      final small = await shrinkToPng(await png(1600, 800));
      expect(small, isNotNull);
      final image = await decode(small!);
      expect(image.width, 500);
      expect(image.height, 250);
    });
  });

  testWidgets('a tall picture is shrunk by its height', (tester) async {
    await tester.runAsync(() async {
      final small = await shrinkToPng(await png(300, 900));
      final image = await decode(small!);
      expect(image.height, 500);
      expect(image.width, lessThan(300));
    });
  });

  testWidgets('a small picture is kept as it is and stays a PNG', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final small = await shrinkToPng(await png(120, 60));
      final image = await decode(small!);
      expect(image.width, 120);
      expect(small.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);
    });
  });

  testWidgets('bytes that are not a picture give null', (tester) async {
    await tester.runAsync(() async {
      expect(await shrinkToPng(Uint8List.fromList([1, 2, 3])), isNull);
    });
  });
}
