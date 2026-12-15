import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_theme_accent.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_models.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_registry.dart';

const _light = _WallpaperContract(
  sourcePath:
      'assets/skins/city_sound_creator/sources/'
      'wallpaper_light_provider_v5.png',
  sourceHash:
      '6716a96c0e87206237c020d1d5268d0dcdf0b11c351860b2e1c8b25f47a24808',
  productionPath: 'assets/skins/city_sound_creator/wallpaper_light.webp',
  productionHash:
      'f4791c7b82ed090e044320cb4a19448d0048c4e43b4752d397a4b845c643ad83',
);

const _dark = _WallpaperContract(
  sourcePath:
      'assets/skins/city_sound_creator/sources/'
      'wallpaper_dark_graded_v1.png',
  sourceHash:
      '5d6b1dc447f70dfc2c05be26e87fd649a4d69b290345838b86864568a09949f0',
  productionPath: 'assets/skins/city_sound_creator/wallpaper_dark.webp',
  productionHash:
      '89d987f6b4c2d11d6f950489b6c0e8c27e82ea16921094342498a835530b9e36',
);

const _lightPreview = _PreviewContract(
  path: 'assets/skins/city_sound_creator/preview_light.webp',
  hash: '5e0a5b5effd477bf20f1b06a6a0e57e4e2b1ef50a65898a415de19c57cc4e310',
);

const _darkPreview = _PreviewContract(
  path: 'assets/skins/city_sound_creator/preview_dark.webp',
  hash: '121b11b48ad185e4681b1bd2927793e80c285b9aea6349fe938058aa77bdc300',
);

const _iconDirectory = 'assets/skins/city_sound_creator/icons';
const _iconSourceColorValue = 0xFFE85D52;
const _ambientPath = 'assets/skins/city_sound_creator/ambient.riv';
const _ambientHash =
    '0c40df781b4f6d0125a9d1054cb7080a6e67ef2c7ad1bafbb308de546761d218';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('production wallpapers match approved provenance', () async {
    for (final contract in <_WallpaperContract>[_light, _dark]) {
      final sourceBytes = await File(contract.sourcePath).readAsBytes();
      final productionBytes = await File(contract.productionPath).readAsBytes();

      expect(sha256.convert(sourceBytes).toString(), contract.sourceHash);
      expect(_pngSize(sourceBytes), (941, 1672));
      expect(
        sha256.convert(productionBytes).toString(),
        contract.productionHash,
      );
      final wallpaper = await decodeImageFromList(productionBytes);
      addTearDown(wallpaper.dispose);
      expect((wallpaper.width, wallpaper.height), (1882, 3344));
    }

    final provenance = await File(
      'assets/skins/city_sound_creator/LICENSES.md',
    ).readAsString();
    expect(provenance, contains('upscaled=true'));
    expect(provenance, contains('ImageMagick `7.1.2-13 Q16-HDRI`'));
    expect(provenance, contains('Face restoration: disabled'));
    expect(provenance, contains('Deterministic dark grade correction'));
    expect(provenance, contains('no spatial transform'));
    expect(
      provenance,
      contains(
        'Replacement dark derivative approval: approved by the user on '
        '2026-07-27',
      ),
    );
  });

  test('runtime packages derivatives but excludes provider sources', () async {
    final pubspec = await File('pubspec.yaml').readAsString();
    for (final contract in <_WallpaperContract>[_light, _dark]) {
      expect(pubspec, contains('    - ${contract.productionPath}'));
      expect(pubspec, isNot(contains(contract.sourcePath)));
    }

    final skin = AppSkinRegistry.builtIn(
      AppThemeAccent.graphite,
    ).resolve('city_sound_creator');
    expect(
      skin.light.background.wallpaper.descriptor,
      AppSkinAssetDescriptor(
        path: _light.productionPath,
        type: AppSkinAssetType.rasterImage,
      ),
    );
    expect(
      skin.dark.background.wallpaper.descriptor,
      AppSkinAssetDescriptor(
        path: _dark.productionPath,
        type: AppSkinAssetType.rasterImage,
      ),
    );
  });

  test('production icon catalog matches the approved V2 contract', () async {
    final skin = AppSkinRegistry.builtIn(
      AppThemeAccent.graphite,
    ).resolve('city_sound_creator');
    final catalogPaths = <String>{};

    for (final role in AppSkinIconRole.values) {
      final descriptor = skin.icons[role]!.asset.descriptor;
      // V2 的 81 个角色不含后续新增的资料库导航，新增角色保留 SDK 回退。
      if (role == AppSkinIconRole.navigationLibrary ||
          role == AppSkinIconRole.navigationLibrarySelected) {
        expect(descriptor, isNull);
        expect(skin.icons[role]!.asset.kind, AppSkinAssetSlotKind.none);
        continue;
      }
      expect(descriptor, isNotNull, reason: '$role must use a themed SVG');
      expect(descriptor!.type, AppSkinAssetType.svg);
      final preservesOriginalColors =
          role == AppSkinIconRole.back ||
          role == AppSkinIconRole.forward ||
          role == AppSkinIconRole.searchSubmit;
      expect(
        descriptor.themeColorSource?.toARGB32(),
        preservesOriginalColors ? null : _iconSourceColorValue,
      );
      expect(descriptor.path, startsWith('$_iconDirectory/'));

      final file = File(descriptor.path);
      expect(file.existsSync(), isTrue, reason: descriptor.path);
      final svg = await file.readAsString();
      expect(svg, contains('viewBox="0 0 24 24"'), reason: descriptor.path);
      expect(svg, contains('#E85D52'), reason: descriptor.path);
      expect(
        svg,
        isNot(
          matches(
            RegExp(
              r'<(text|image|script|foreignObject)\b',
              caseSensitive: false,
            ),
          ),
        ),
        reason: descriptor.path,
      );
      catalogPaths.add(descriptor.path);
    }

    expect(
      skin.icons[AppSkinIconRole.searchSubmit]!.asset.descriptor,
      skin.icons[AppSkinIconRole.forward]!.asset.descriptor,
    );

    expect(catalogPaths, hasLength(55));
    final diskPaths = Directory(_iconDirectory)
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.svg'))
        .map((file) => file.path.replaceAll(Platform.pathSeparator, '/'))
        .toSet();
    expect(diskPaths, catalogPaths);

    final pubspec = await File('pubspec.yaml').readAsString();
    expect(pubspec, contains('    - $_iconDirectory/'));
    final provenance = await File(
      'assets/skins/city_sound_creator/LICENSES.md',
    ).readAsString();
    expect(provenance, contains('81 semantic roles'));
    expect(provenance, contains('55 unique `24x24` SVG files'));
    expect(provenance, contains('Incremental V2 extension'));
  });

  test('Rive ambient asset matches the approved runtime contract', () async {
    final bytes = await File(_ambientPath).readAsBytes();
    expect(bytes, hasLength(8603));
    expect(bytes.take(4), <int>[0x52, 0x49, 0x56, 0x45]);
    expect(sha256.convert(bytes).toString(), _ambientHash);

    final skin = AppSkinRegistry.builtIn(
      AppThemeAccent.graphite,
    ).resolve('city_sound_creator');
    for (final config in <AppSkinBrightnessConfig>[skin.light, skin.dark]) {
      final animation = config.background.animation;
      expect(animation, isA<AppSkinRiveAnimationDescriptor>());
      final riveAnimation = animation as AppSkinRiveAnimationDescriptor;
      expect(
        riveAnimation.asset,
        const AppSkinAssetDescriptor(
          path: _ambientPath,
          type: AppSkinAssetType.rive,
        ),
      );
      expect(riveAnimation.artboard, 'CitySoundAmbient');
      expect(riveAnimation.stateMachine, 'AmbientLoop');
      expect(riveAnimation.fit, config.background.fit);
      expect(riveAnimation.alignment, config.background.alignment);
      expect(riveAnimation.opacity, 0.92);
    }

    final pubspec = await File('pubspec.yaml').readAsString();
    expect(pubspec, contains('    - $_ambientPath'));
    expect(pubspec, contains('  rive: ^0.14.11'));
    final provenance = await File(
      'assets/skins/city_sound_creator/LICENSES.md',
    ).readAsString();
    expect(provenance, contains(_ambientPath));
    expect(provenance, contains(_ambientHash));
    expect(provenance, contains('approved V2 for an in-App trial'));
  });

  test('real UI previews match metadata and provenance', () async {
    final contracts = <_PreviewContract>[_lightPreview, _darkPreview];
    final skin = AppSkinRegistry.builtIn(
      AppThemeAccent.graphite,
    ).resolve('city_sound_creator');
    final descriptors = <AppSkinAssetDescriptor?>[
      skin.metadata.lightPreview.descriptor,
      skin.metadata.darkPreview.descriptor,
    ];
    final pubspec = await File('pubspec.yaml').readAsString();
    final provenance = await File(
      'assets/skins/city_sound_creator/LICENSES.md',
    ).readAsString();

    for (var index = 0; index < contracts.length; index += 1) {
      final contract = contracts[index];
      final bytes = await File(contract.path).readAsBytes();
      expect(sha256.convert(bytes).toString(), contract.hash);
      final image = await decodeImageFromList(bytes);
      addTearDown(image.dispose);
      expect((image.width, image.height), (360, 640));
      expect(
        descriptors[index],
        AppSkinAssetDescriptor(
          path: contract.path,
          type: AppSkinAssetType.rasterImage,
        ),
      );
      expect(pubspec, contains('    - ${contract.path}'));
      expect(provenance, contains(contract.path));
      expect(provenance, contains(contract.hash));
    }

    expect(provenance, contains('make skin-previews'));
    expect(provenance, contains('360x640'));
  });
}

(int, int) _pngSize(Uint8List bytes) {
  const signature = <int>[137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < 24) {
    throw const FormatException('PNG header is incomplete');
  }
  for (var index = 0; index < signature.length; index++) {
    if (bytes[index] != signature[index]) {
      throw const FormatException('Invalid PNG signature');
    }
  }
  final header = ByteData.sublistView(bytes);
  return (header.getUint32(16), header.getUint32(20));
}

class _WallpaperContract {
  const _WallpaperContract({
    required this.sourcePath,
    required this.sourceHash,
    required this.productionPath,
    required this.productionHash,
  });

  final String sourcePath;
  final String sourceHash;
  final String productionPath;
  final String productionHash;
}

class _PreviewContract {
  const _PreviewContract({required this.path, required this.hash});

  final String path;
  final String hash;
}
