import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_registry.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_style_live_preview.dart';

import '../../helpers/lossless_webp.dart';

void main() {
  const enabled = bool.fromEnvironment('GENERATE_PLAYER_PREVIEWS');
  const axisFilter = String.fromEnvironment('PREVIEW_AXIS');
  const optionFilter = String.fromEnvironment('PREVIEW_OPTION');
  final registries = {
    'stage': AppPlayerStageRegistry.instance.options.map((e) => e.metadata),
    'backdrop': AppPlayerBackdropRegistry.instance.options.map(
      (e) => e.metadata,
    ),
    'lyrics': AppPlayerLyricsRegistry.instance.options.map((e) => e.metadata),
  };
  for (final axis in registries.entries) {
    for (final option in axis.value) {
      testWidgets(
        'export ${axis.key} ${option.id} with background',
        (tester) async {
          tester.view.physicalSize = const Size(360, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.runAsync(() async {
            await (FontLoader('MaterialIcons')
                  ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
                .load();
            await (FontLoader('PreviewRoboto')..addFont(
                  File(
                    'test/assets/fonts/Roboto-Regular.ttf',
                  ).readAsBytes().then(ByteData.sublistView),
                ))
                .load();
            if (option.id == AppPlayerLyricsRegistry.kineticId) {
              // Flutter tests have no platform serif fonts; use a deterministic
              // Latin substitute while keeping the shared CJK fallback.
              await (FontLoader('Songti SC')..addFont(
                    File(
                      'test/assets/fonts/Roboto-Regular.ttf',
                    ).readAsBytes().then(ByteData.sublistView),
                  ))
                  .load();
            }
            await (FontLoader('PreviewCjk')..addFont(
                  File(
                    'test/assets/fonts/DroidSansFallback-PreviewSubset.ttf',
                  ).readAsBytes().then(ByteData.sublistView),
                ))
                .load();
          });
          const key = ValueKey('component-export');
          final artistPhotoBytes =
              option.id == AppPlayerBackdropRegistry.artistPhotoId
              ? await tester.runAsync(
                  () =>
                      File('test/assets/player/artist_photo.png').readAsBytes(),
                )
              : null;
          final albumCoverBytes =
              option.id == AppPlayerBackdropRegistry.albumCoverId
              ? await tester.runAsync(_squareAlbumCoverBytes)
              : null;
          final albumCoverImage = albumCoverBytes == null
              ? null
              : MemoryImage(albumCoverBytes);
          final artistPhotoImage = artistPhotoBytes == null
              ? null
              : MemoryImage(artistPhotoBytes);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [appConfigProvider.overrideWith(_PreviewConfig.new)],
              child: MaterialApp(
                theme: ThemeData.dark().copyWith(
                  textTheme: ThemeData.dark().textTheme.apply(
                    fontFamily: 'PreviewRoboto',
                    fontFamilyFallback: ['PreviewCjk'],
                  ),
                ),
                home: RepaintBoundary(
                  key: key,
                  child: Material(
                    child: PlayerStyleComponentPreview(
                      axis: axis.key,
                      optionId: option.id,
                      artistPhotoPreviewImage: artistPhotoImage,
                      albumCoverPreviewImage: albumCoverImage,
                    ),
                  ),
                ),
              ),
            ),
          );
          if (option.id == AppPlayerLyricsRegistry.fiftyTwoHzId) {
            await tester.runAsync(() async {
              final ready = find.byKey(const ValueKey('52hz-ripples-ready'));
              final deadline = DateTime.now().add(const Duration(seconds: 5));
              while (ready.evaluate().isEmpty &&
                  DateTime.now().isBefore(deadline)) {
                await Future<void>.delayed(const Duration(milliseconds: 20));
                await tester.pump();
              }
              expect(ready, findsOneWidget);
            });
          }
          if (artistPhotoImage != null) {
            await tester.runAsync(
              () => precacheImage(
                artistPhotoImage,
                tester.element(find.byKey(key)),
              ),
            );
          }
          if (albumCoverImage != null) {
            await tester.runAsync(
              () => precacheImage(
                albumCoverImage,
                tester.element(find.byKey(key)),
              ),
            );
          }
          await tester.pump(const Duration(milliseconds: 800));
          await tester.pump();
          expect(tester.takeException(), isNull);
          if (axis.key == 'lyrics') {
            expect(find.text('暂无歌词'), findsNothing);
            expect(find.byType(CustomPaint), findsWidgets);
          }
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(key),
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            try {
              final rgba = (await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!;
              for (var i = 3; i < rgba.lengthInBytes; i += 4) {
                expect(
                  rgba.getUint8(i),
                  255,
                  reason: 'Previews must include an opaque background',
                );
              }
              if (artistPhotoImage != null) {
                final rgbaPixels = rgba.buffer.asUint8List();
                expect(
                  rgbaPixels[4 * (100 * 360 + 180)],
                  greaterThan(100),
                  reason: 'Artist preview must contain decoded photo pixels',
                );
              }
              final png = (await image.toByteData(
                format: ui.ImageByteFormat.png,
              ))!;
              await writeLosslessWebp(
                File(option.previewAsset),
                png.buffer.asUint8List(),
              );
            } finally {
              image.dispose();
            }
          });
          await tester.pumpWidget(const SizedBox.shrink());
        },
        skip:
            !enabled ||
            (axisFilter.isNotEmpty && axisFilter != axis.key) ||
            (optionFilter.isNotEmpty && optionFilter != option.id),
      );
    }
  }
}

Future<Uint8List> _squareAlbumCoverBytes() async {
  final bytes = await File('test/assets/player/artist_photo.png').readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final source = (await codec.getNextFrame()).image;
  final recorder = ui.PictureRecorder();
  paintImage(
    canvas: Canvas(recorder),
    rect: const Rect.fromLTWH(0, 0, 360, 360),
    image: source,
    fit: BoxFit.cover,
  );
  final picture = recorder.endRecording();
  final square = await picture.toImage(360, 360);
  try {
    final png = (await square.toByteData(format: ui.ImageByteFormat.png))!;
    return png.buffer.asUint8List();
  } finally {
    square.dispose();
    picture.dispose();
    source.dispose();
    codec.dispose();
  }
}

class _PreviewConfig extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial.copyWith(localeCode: 'zh');
}
