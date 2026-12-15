import 'dart:io';
import 'dart:typed_data';

/// Encodes a Flutter-rendered PNG for use as a bundled raster asset.
Future<void> writeLosslessWebp(File destination, Uint8List pngBytes) async {
  final temporary = await Directory.systemTemp.createTemp('preview-webp-');
  try {
    final input = await File(
      '${temporary.path}/preview.png',
    ).writeAsBytes(pngBytes);
    final output = File('${temporary.path}/preview.webp');
    final result = await Process.run('cwebp', [
      '-quiet',
      '-lossless',
      '-z',
      '6',
      '-exact',
      '-metadata',
      'all',
      input.path,
      '-o',
      output.path,
    ]);
    if (result.exitCode != 0) {
      throw StateError(
        'cwebp failed for ${destination.path}: ${result.stderr}',
      );
    }
    await output.copy(destination.path);
  } on ProcessException catch (error) {
    throw StateError('Install cwebp (libwebp) to export previews: $error');
  } finally {
    await temporary.delete(recursive: true);
  }
}
