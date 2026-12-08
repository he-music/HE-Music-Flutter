import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'raster_tolerant_golden_comparator.dart';

void main() {
  final golden = Uri.parse('baseline.png');
  late RasterTolerantGoldenComparator comparator;

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp('raster_golden_');
    addTearDown(() => directory.delete(recursive: true));
    comparator = RasterTolerantGoldenComparator(
      directory.uri.resolve('raster_test.dart'),
    );
    await comparator.update(golden, await _render());
  });

  test(
    'accepts identical images and small bounded raster differences',
    () async {
      expect(await comparator.compare(await _render(), golden), isTrue);
      final antialiasing = await _render(changedPixels: 35, channelDelta: 40);
      expect(await comparator.compare(antialiasing, golden), isTrue);
    },
  );

  test('rejects subtle changes over too many pixels', () async {
    final image = await _render(changedPixels: 36, channelDelta: 1);
    await expectLater(comparator.compare(image, golden), throwsFlutterError);
  });

  test('rejects one pixel with too much contrast', () async {
    final image = await _render(changedPixels: 1, channelDelta: 41);
    await expectLater(comparator.compare(image, golden), throwsFlutterError);
  });

  test('rejects screenshots of a different size', () async {
    final image = await _render(width: 99);
    await expectLater(comparator.compare(image, golden), throwsFlutterError);
  });
}

Future<Uint8List> _render({
  int width = 100,
  int changedPixels = 0,
  int channelDelta = 0,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xff808080), ui.BlendMode.src);
  if (changedPixels > 0) {
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, changedPixels.toDouble(), 1),
      ui.Paint()..color = ui.Color.fromARGB(255, 128 + channelDelta, 128, 128),
    );
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, 100);
  picture.dispose();
  try {
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } finally {
    image.dispose();
  }
}
