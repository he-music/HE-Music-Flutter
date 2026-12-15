import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';

import 'lossless_webp.dart';

/// Opts the current test into bounded raster tolerance without changing its
/// baseline, failure artifacts, or support for --update-goldens.
void useRasterTolerantGoldens() {
  final previous = goldenFileComparator;
  if (previous is! LocalFileComparator) return;

  goldenFileComparator = RasterTolerantGoldenComparator(
    previous.basedir.resolve('golden_test.dart'),
  );
  addTearDown(() => goldenFileComparator = previous);
}

class RasterTolerantGoldenComparator extends LocalFileComparator {
  RasterTolerantGoldenComparator(super.testFile);

  // Current macOS renders differ in at most 0.33% of pixels and by at most
  // 38 levels per channel. Bound both so large areas of subtle change and
  // even isolated high-contrast changes still fail.
  static const _maxChangedPixelFraction = 0.0035;
  static const _maxChannelDelta = 40;

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) {
    if (golden.path.endsWith('.webp')) {
      return writeLosslessWebp(
        File.fromUri(basedir.resolveUri(golden)),
        imageBytes,
      );
    }
    return super.update(golden, imageBytes);
  }

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    try {
      if (result.passed || await _isWithinRasterTolerance(result)) return true;

      throw FlutterError(await generateFailureOutput(result, golden, basedir));
    } finally {
      result.dispose();
    }
  }

  Future<bool> _isWithinRasterTolerance(ComparisonResult result) async {
    if (result.diffPercent > _maxChangedPixelFraction) return false;

    final actual = await result.diffs?['testImage']?.toByteData();
    final expected = await result.diffs?['masterImage']?.toByteData();
    if (actual == null ||
        expected == null ||
        actual.lengthInBytes != expected.lengthInBytes) {
      return false;
    }

    for (var i = 0; i < actual.lengthInBytes; i++) {
      if ((actual.getUint8(i) - expected.getUint8(i)).abs() >
          _maxChannelDelta) {
        return false;
      }
    }
    return true;
  }
}
