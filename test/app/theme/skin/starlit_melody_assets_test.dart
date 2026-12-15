import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_theme_accent.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_models.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_registry.dart';
import 'package:he_music_flutter/app/theme/skins/classic_skin.dart';

const _sourcePath =
    'assets/skins/starlit_melody/sources/wallpaper_light_provider.png';
const _sourceHash =
    'ef01feb3bc440b514881287d9bf2c271fc3c8b25fa94e890722e6f41b3577820';
const _wallpaperPath = 'assets/skins/starlit_melody/wallpaper_light.webp';
const _wallpaperHash =
    'c3ae19332c62abd56971b5258b1ebf4d45230d646170c848f375f9ab354ac061';
const _darkEvaluationPath =
    'assets/skins/starlit_melody/wallpaper_dark_evaluation.webp';
const _darkEvaluationHash =
    'ba8bbbbf6d5cc62507b79bcaf55ed2e75bb9885e56d8e991a94287d1631a49dd';
const _lightPreviewPath = 'assets/skins/starlit_melody/preview_light.webp';
const _lightPreviewHash =
    '4bb97ed19e0f7038235cd4cd7dc840b72c412b291ea44db23ed685f986c7384d';
const _darkPreviewPath = 'assets/skins/starlit_melody/preview_dark.webp';
const _darkPreviewHash =
    '8640874f0d37032b106e1c46cae847312b6ca0157e488daf2c02b324d71f7740';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('evaluation assets match their recorded provenance', () async {
    final sourceBytes = await File(_sourcePath).readAsBytes();
    final wallpaperBytes = await File(_wallpaperPath).readAsBytes();
    final lightPreviewBytes = await File(_lightPreviewPath).readAsBytes();
    final darkPreviewBytes = await File(_darkPreviewPath).readAsBytes();
    final darkEvaluationBytes = await File(_darkEvaluationPath).readAsBytes();

    expect(sha256.convert(sourceBytes).toString(), _sourceHash);
    expect(_pngSize(sourceBytes), (941, 1672));
    expect(sha256.convert(wallpaperBytes).toString(), _wallpaperHash);
    final wallpaper = await decodeImageFromList(wallpaperBytes);
    addTearDown(wallpaper.dispose);
    expect((wallpaper.width, wallpaper.height), (1882, 3344));
    expect(sha256.convert(lightPreviewBytes).toString(), _lightPreviewHash);
    expect(sha256.convert(darkPreviewBytes).toString(), _darkPreviewHash);
    for (final bytes in [lightPreviewBytes, darkPreviewBytes]) {
      final image = await decodeImageFromList(bytes);
      addTearDown(image.dispose);
      expect((image.width, image.height), (360, 640));
    }
    expect(sha256.convert(darkEvaluationBytes).toString(), _darkEvaluationHash);
    final darkWallpaper = await decodeImageFromList(darkEvaluationBytes);
    addTearDown(darkWallpaper.dispose);
    expect((darkWallpaper.width, darkWallpaper.height), (941, 1672));

    final provenance = await File(
      'assets/skins/starlit_melody/LICENSES.md',
    ).readAsString();
    for (final hash in <String>[
      _sourceHash,
      _wallpaperHash,
      _lightPreviewHash,
      _darkPreviewHash,
      _darkEvaluationHash,
    ]) {
      expect(provenance, contains(hash));
    }
    expect(provenance, contains('upscaled=true'));
    expect(provenance, contains('Face restoration: disabled'));
    expect(provenance, contains('matched byte-for-byte'));
    expect(provenance, contains('make skin-previews'));
  });

  test('runtime packages only the approved evaluation assets', () async {
    final pubspec = await File('pubspec.yaml').readAsString();
    expect(pubspec, contains('    - $_wallpaperPath'));
    expect(pubspec, contains('    - $_lightPreviewPath'));
    expect(pubspec, contains('    - $_darkPreviewPath'));
    expect(pubspec, contains('    - $_darkEvaluationPath'));
    expect(pubspec, isNot(contains(_sourcePath)));
    expect(
      pubspec,
      isNot(contains('assets/skins/starlit_melody/wallpaper_dark.webp')),
    );
    expect(pubspec, isNot(contains('assets/skins/starlit_melody/icons/')));
    expect(
      File('assets/skins/starlit_melody/wallpaper_dark.webp').existsSync(),
      isFalse,
    );
    expect(
      Directory('assets/skins/starlit_melody/icons').existsSync(),
      isFalse,
    );

    final skin = AppSkinRegistry.builtIn(
      AppThemeAccent.rose,
    ).resolve(AppSkinRegistry.starlitMelodyId);
    final graphite = classicSkinForAccent(AppThemeAccent.graphite);
    expect(
      skin.light.background.wallpaper.descriptor,
      const AppSkinAssetDescriptor(
        path: _wallpaperPath,
        type: AppSkinAssetType.rasterImage,
      ),
    );
    expect(
      skin.metadata.lightPreview.descriptor,
      const AppSkinAssetDescriptor(
        path: _lightPreviewPath,
        type: AppSkinAssetType.rasterImage,
      ),
    );
    expect(
      skin.metadata.darkPreview.descriptor,
      const AppSkinAssetDescriptor(
        path: _darkPreviewPath,
        type: AppSkinAssetType.rasterImage,
      ),
    );
    expect(
      skin.dark.background.wallpaper.descriptor,
      const AppSkinAssetDescriptor(
        path: _darkEvaluationPath,
        type: AppSkinAssetType.rasterImage,
      ),
    );
    expect(skin.dark, isNot(graphite.dark));
    expect(skin.icons, graphite.icons);
  });
}

(int, int) _pngSize(Uint8List bytes) {
  const signature = <int>[137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < 24) {
    throw const FormatException('PNG header is incomplete');
  }
  for (var index = 0; index < signature.length; index += 1) {
    if (bytes[index] != signature[index]) {
      throw const FormatException('Invalid PNG signature');
    }
  }
  final header = ByteData.sublistView(bytes);
  return (header.getUint32(16), header.getUint32(20));
}
