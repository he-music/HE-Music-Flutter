import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_theme_accent.dart';
import 'package:he_music_flutter/app/theme/app_theme.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_asset_resolver.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_background.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_models.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_registry.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_rive_animation.dart';
import 'package:he_music_flutter/app/theme/skins/classic_skin.dart';

void main() {
  testWidgets('background selects the current light and dark fallback', (
    tester,
  ) async {
    final classic = classicSkinForAccent(AppThemeAccent.forest);
    var mode = ThemeMode.light;

    Future<void> pump() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(classic),
          darkTheme: AppTheme.dark(classic),
          themeMode: mode,
          home: AppSkinBackgroundLayer(skin: classic, enableAnimation: true),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump();
    expect(_fallbackColor(tester), classic.light.colors.wallpaperFallback);

    mode = ThemeMode.dark;
    await pump();
    expect(_fallbackColor(tester), classic.dark.colors.wallpaperFallback);
  });

  testWidgets('background does not block taps or expose semantics', (
    tester,
  ) async {
    final classic = classicSkinForAccent(AppThemeAccent.forest);
    var taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(classic),
        home: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            AppSkinBackgroundLayer(skin: classic, enableAnimation: true),
            Center(
              child: FilledButton(
                onPressed: () => taps += 1,
                child: const Text('Tap'),
              ),
            ),
          ],
        ),
      ),
    );

    await tester.tap(find.text('Tap'));
    expect(taps, 1);
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey<String>('app-skin-background')),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
  });

  testWidgets('asset failure keeps the fallback instead of an empty page', (
    tester,
  ) async {
    final classic = classicSkinForAccent(AppThemeAccent.forest);
    final withWallpaper = classic.copyWith(
      light: classic.light.copyWith(
        background: classic.light.background.copyWith(
          wallpaper: const AppSkinAssetSlot.asset(
            AppSkinAssetDescriptor(
              path: 'assets/skins/test/missing.png',
              type: AppSkinAssetType.rasterImage,
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(withWallpaper),
        home: AppSkinBackgroundLayer(
          skin: withWallpaper,
          enableAnimation: true,
          assetResolver: const _FailingResolver(),
        ),
      ),
    );
    await tester.pump();

    expect(_fallbackColor(tester), classic.light.colors.wallpaperFallback);
    expect(
      find.byKey(const ValueKey<String>('app-skin-wallpaper')),
      findsNothing,
    );
  });

  testWidgets('background rebuild reuses the loaded image provider', (
    tester,
  ) async {
    final classic = classicSkinForAccent(AppThemeAccent.forest);
    final withWallpaper = classic.copyWith(
      light: classic.light.copyWith(
        background: classic.light.background.copyWith(
          wallpaper: const AppSkinAssetSlot.asset(
            AppSkinAssetDescriptor(
              path: 'assets/skins/test/wallpaper.png',
              type: AppSkinAssetType.rasterImage,
            ),
          ),
        ),
      ),
    );
    final resolver = _CountingResolver();

    Future<void> pumpBackground() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(withWallpaper),
          home: AppSkinBackgroundLayer(
            skin: withWallpaper,
            enableAnimation: true,
            assetResolver: resolver,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpBackground();
    final firstProvider = tester
        .widget<Image>(find.byKey(const ValueKey<String>('app-skin-wallpaper')))
        .image;

    await pumpBackground();
    final secondProvider = tester
        .widget<Image>(find.byKey(const ValueKey<String>('app-skin-wallpaper')))
        .image;

    expect(resolver.loadCount, 1);
    expect(identical(secondProvider, firstProvider), isTrue);
  });

  testWidgets('transparent skins suppress legacy page decoration', (
    tester,
  ) async {
    final immersive = AppSkinRegistry.builtIn(
      AppThemeAccent.forest,
    ).resolve(AppSkinRegistry.citySoundCreatorId);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(immersive),
        home: const AppSkinLegacyPageBackground(
          child: ColoredBox(
            key: ValueKey<String>('legacy-page-decoration'),
            color: Colors.red,
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey<String>('legacy-page-decoration')),
      findsNothing,
    );
  });

  testWidgets('readability overlay is rendered below the Rive animation', (
    tester,
  ) async {
    final immersive = AppSkinRegistry.builtIn(
      AppThemeAccent.forest,
    ).resolve(AppSkinRegistry.citySoundCreatorId);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(immersive),
        home: AppSkinBackgroundLayer(
          skin: immersive,
          enableAnimation: false,
          assetResolver: const _FailingResolver(),
        ),
      ),
    );
    await tester.pump();

    final stack = tester.widget<Stack>(
      find.byKey(const ValueKey<String>('app-skin-background')),
    );
    final overlayIndex = stack.children.indexWhere(
      (child) =>
          child.key == const ValueKey<String>('app-skin-background-overlay'),
    );
    final riveIndex = stack.children.indexWhere(
      (child) => child is AppSkinRiveAnimation,
    );
    expect(overlayIndex, greaterThanOrEqualTo(0));
    expect(riveIndex, greaterThan(overlayIndex));
  });
  testWidgets(
    'authored reading gradients survive animation and UI style changes',
    (tester) async {
      final skin = AppSkinRegistry.builtIn(
        AppThemeAccent.graphite,
      ).resolve(AppSkinRegistry.orbitalObservatoryId);
      for (final brightness in Brightness.values) {
        for (final style in AppUiStyle.values) {
          for (final enabled in [false, true]) {
            await tester.pumpWidget(
              MaterialApp(
                theme: brightness == Brightness.light
                    ? AppTheme.light(skin, uiStyle: style)
                    : AppTheme.dark(skin, uiStyle: style),
                home: MediaQuery(
                  data: const MediaQueryData(disableAnimations: true),
                  child: AppSkinBackgroundLayer(
                    skin: skin,
                    enableAnimation: enabled,
                    assetResolver: const _FailingResolver(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final gradient = tester.widget<DecoratedBox>(
              find.byKey(const ValueKey('app-skin-reading-gradient')),
            );
            expect(
              (gradient.decoration as BoxDecoration).gradient,
              skin.configFor(brightness).background.readingGradient,
            );
            expect(
              find.byKey(const ValueKey('app-skin-reading-veil')),
              findsNothing,
            );
            expect(
              find.byKey(const ValueKey('app-skin-rive-widget')),
              findsNothing,
            );
            expect(tester.takeException(), isNull);
          }
        }
      }
    },
  );

  test(
    'background transitions retain and interpolate authored reading masks',
    () {
      final config = AppSkinRegistry.builtIn(
        AppThemeAccent.graphite,
      ).resolve(AppSkinRegistry.orbitalObservatoryId).light.background;
      final unmasked = config.copyWith(clearReadingGradient: true);
      expect(config, isNot(unmasked));
      expect(unmasked.readingGradient, isNull);
      expect(config.copyWith().readingGradient, config.readingGradient);
      final halfway = AppSkinBackgroundConfig.lerp(unmasked, config, 0.5);
      expect(halfway.readingGradient, isNotNull);
      final originalAlpha = config.readingGradient!.colors.first.a;
      expect(
        halfway.readingGradient!.colors.first.a,
        closeTo(originalAlpha / 2, 0.01),
      );
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'Cupertino wallpaper readability in $brightness uses one static veil',
      (tester) async {
        final registry = AppSkinRegistry.builtIn(AppThemeAccent.appleBlue);
        for (final style in AppUiStyle.values) {
          for (final skinId in [
            AppSkinRegistry.classicId,
            AppSkinRegistry.starlitMelodyId,
            AppSkinRegistry.citySoundCreatorId,
          ]) {
            final skin = registry.resolve(skinId);
            final config = skin.configFor(brightness);
            await tester.pumpWidget(
              MaterialApp(
                theme: brightness == Brightness.light
                    ? AppTheme.light(skin, uiStyle: style)
                    : AppTheme.dark(skin, uiStyle: style),
                home: AppSkinBackgroundLayer(
                  skin: skin,
                  enableAnimation: false,
                  assetResolver: const _FailingResolver(),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final veil = find.byKey(const ValueKey('app-skin-reading-veil'));
            if (style == AppUiStyle.material ||
                skinId == AppSkinRegistry.classicId) {
              expect(veil, findsNothing);
            } else {
              var alpha = config.background.overlayColor.a;
              if (veil.evaluate().isNotEmpty) {
                final color = tester.widget<ColoredBox>(veil).color;
                alpha = Color.alphaBlend(
                  color,
                  config.background.overlayColor,
                ).a;
                final stack = tester.widget<Stack>(
                  find.byKey(const ValueKey('app-skin-background')),
                );
                expect(
                  stack.children.last.key,
                  const ValueKey('app-skin-reading-veil'),
                );
              }
              expect(
                alpha,
                greaterThanOrEqualTo(
                  brightness == Brightness.light ? 0.29 : 0.35,
                ),
              );
            }
            expect(find.byType(BackdropFilter), findsNothing);
            expect(tester.takeException(), isNull);
          }
        }
      },
    );
  }
}

Color _fallbackColor(WidgetTester tester) {
  return tester
      .widget<ColoredBox>(
        find.byKey(const ValueKey<String>('app-skin-background-fallback')),
      )
      .color;
}

class _FailingResolver implements AppSkinAssetResolver {
  const _FailingResolver();

  @override
  Future<AppSkinAssetLoadResult> load(AppSkinAssetDescriptor descriptor) async {
    return AppSkinAssetLoadFailure(StateError('missing'));
  }
}

class _CountingResolver implements AppSkinAssetResolver {
  static final _pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8A'
    'AQUBAScY42YAAAAASUVORK5CYII=',
  );

  var loadCount = 0;

  @override
  Future<AppSkinAssetLoadResult> load(AppSkinAssetDescriptor descriptor) async {
    loadCount += 1;
    return AppSkinAssetLoadSuccess(_pngBytes.buffer.asByteData());
  }
}
