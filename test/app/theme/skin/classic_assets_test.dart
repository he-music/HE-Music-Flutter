import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_theme_accent.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_models.dart';
import 'package:he_music_flutter/app/theme/skins/classic_skin.dart';

const _lightPreviewPath = 'assets/skins/classic/preview_light.webp';
const _lightPreviewHash =
    'aa91f40afc0f44b63489e42aa52048e2a78bc0ce296fcd08c4849fa0459f0bce';
const _darkPreviewPath = 'assets/skins/classic/preview_dark.webp';
const _darkPreviewHash =
    '7361ab47abef9d65ed7dbf11ea05a31323ecada5d223628dea4757f1559ec534';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('classic previews match their recorded provenance', () async {
    final lightBytes = await File(_lightPreviewPath).readAsBytes();
    final darkBytes = await File(_darkPreviewPath).readAsBytes();

    expect(sha256.convert(lightBytes).toString(), _lightPreviewHash);
    expect(sha256.convert(darkBytes).toString(), _darkPreviewHash);
    for (final bytes in [lightBytes, darkBytes]) {
      final image = await decodeImageFromList(bytes);
      addTearDown(image.dispose);
      expect((image.width, image.height), (360, 640));
    }
    expect(AppConfigState.initial.themeAccent, AppThemeAccent.forest);

    final provenance = await File(
      'assets/skins/classic/LICENSES.md',
    ).readAsString();
    expect(provenance, contains(_lightPreviewHash));
    expect(provenance, contains(_darkPreviewHash));
    expect(provenance, contains('AppThemeAccent.forest'));
    expect(provenance, contains('make skin-previews'));
  });

  test('runtime packages both classic previews', () async {
    final pubspec = await File('pubspec.yaml').readAsString();
    expect(pubspec, contains('    - $_lightPreviewPath'));
    expect(pubspec, contains('    - $_darkPreviewPath'));

    final skin = classicSkinForAccent(AppConfigState.initial.themeAccent);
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
  });
}
