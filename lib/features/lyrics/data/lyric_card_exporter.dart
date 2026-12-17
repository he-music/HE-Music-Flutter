import 'dart:ui';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:saver_gallery/saver_gallery.dart';
import 'package:share_plus/share_plus.dart';

enum LyricCardSaveResult { saved, cancelled, permissionDenied }

class LyricCardExporter {
  const LyricCardExporter();

  bool get canShare =>
      kIsWeb ||
      switch (defaultTargetPlatform) {
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.macOS ||
        TargetPlatform.windows => true,
        _ => false,
      };

  bool get canSave =>
      !kIsWeb && defaultTargetPlatform != TargetPlatform.fuchsia;

  Future<LyricCardSaveResult> save(Uint8List bytes) async {
    final fileName = _fileName();
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        final status = await Permission.photosAddOnly.request();
        if (!status.isGranted && !status.isLimited) {
          return LyricCardSaveResult.permissionDenied;
        }
      case TargetPlatform.android:
        final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
        if (sdk < 29 && !(await Permission.storage.request()).isGranted) {
          return LyricCardSaveResult.permissionDenied;
        }
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        final location = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [
            XTypeGroup(
              label: 'PNG',
              extensions: ['png'],
              uniformTypeIdentifiers: ['public.png'],
            ),
          ],
        );
        if (location == null) return LyricCardSaveResult.cancelled;
        final path = location.path;
        await XFile.fromData(bytes, mimeType: 'image/png').saveTo(path);
        return LyricCardSaveResult.saved;
      case TargetPlatform.fuchsia:
        throw UnsupportedError('Saving lyric cards is not supported');
    }

    final result = await SaverGallery.saveImage(
      bytes,
      fileName: fileName,
      albumPath: defaultTargetPlatform == TargetPlatform.android
          ? 'HE Music'
          : null,
      skipIfExists: false,
    );
    if (!result.isSuccess) throw StateError('Unable to save the lyric card');
    return LyricCardSaveResult.saved;
  }

  Future<void> share(Uint8List bytes, Rect origin) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'image/png')],
        fileNameOverrides: [_fileName()],
        sharePositionOrigin: origin,
      ),
    );
  }

  String _fileName() =>
      'he-music-lyrics-${DateTime.now().millisecondsSinceEpoch}.png';
}
