import 'package:he_music_flutter/app/config/app_lyric_highlight_color.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_mode.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_registry.dart';
import 'package:flutter/foundation.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_boundary.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_bottom_sheet.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:he_music_flutter/shared/widgets/app_button.dart';
import 'package:he_music_flutter/shared/widgets/app_list_tile.dart';
import 'package:he_music_flutter/shared/widgets/app_sheet_close_button.dart';
import 'package:he_music_flutter/features/lyrics/data/storage/lyric_store.dart';
import 'package:flutter_lyric/flutter_lyric.dart' as fl;
import 'package:he_music_flutter/app/config/app_lyric_font_preset.dart';
import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_lyric_auxiliary_mode.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_request.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_line.dart';
import 'package:he_music_flutter/features/lyrics/presentation/providers/lyrics_providers.dart';
import 'package:he_music_flutter/features/lyrics/presentation/pages/lyric_search_page.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_platform.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/full_lyric_controls.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/lyric_card_sheet.dart';
import 'package:he_music_flutter/features/lyrics/data/lyric_card_exporter.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/lyric_panel.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/lyric_offset_control.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';

import '../../../../helpers/raster_tolerant_golden_comparator.dart';

const _document = LyricDocument(
  lines: [
    LyricLine(
      start: Duration.zero,
      text: '城市回声',
      translation: 'City echoes',
      romanization: 'Cheng shi hui sheng',
    ),
    LyricLine(
      start: Duration(seconds: 10),
      text: '玻璃天台',
      translation: 'A rooftop of glass',
      romanization: 'Bo li tian tai',
    ),
    LyricLine(
      start: Duration(seconds: 20),
      text: '低频大厅',
      translation: 'Low frequency hall',
      romanization: 'Di pin da ting',
    ),
  ],
);
final _documentProvider = NotifierProvider<_Document, LyricDocument>(
  _Document.new,
);

class _Document extends Notifier<LyricDocument> {
  @override
  LyricDocument build() => _document;
  void replace(LyricDocument document) => state = document;
}

void main() {
  for (final style in AppUiStyle.values) {
    testWidgets(
      'lyric card selects at most four lines and previews a stable quote in $style',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final exporter = _RecordingLyricCardExporter();
        await tester.pumpWidget(
          AppUiStyleScope(
            style: style,
            child: _app(
              store: _Store(),
              request: const LyricRequest(trackId: 'song'),
              document: LyricDocument(
                lines: [
                  ..._document.lines,
                  const LyricLine(start: Duration(seconds: 30), text: '第四句'),
                  const LyricLine(start: Duration(seconds: 40), text: '第五句'),
                ],
              ),
              cardExporter: exporter,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('lyric-options-control')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('歌词卡片'));
        await tester.pumpAndSettle();
        expect(find.text('歌词选项'), findsNothing);
        expect(find.text('选择 1–4 句歌词 · 1/4'), findsOneWidget);
        Finder line(int index) =>
            find.byKey(ValueKey('lyric-card-line-$index'));
        for (final index in [3, 2, 1, 4]) {
          await tester.tap(line(index));
          await tester.pump();
        }
        expect(find.text('选择 1–4 句歌词 · 4/4'), findsOneWidget);
        await tester.tap(find.text('预览卡片'));
        await tester.pumpAndSettle();
        expect(find.text('第五句'), findsNothing);
        expect(
          tester.getTopLeft(find.text('玻璃天台')).dy,
          lessThan(tester.getTopLeft(find.text('第四句')).dy),
        );
        expect(find.text('A rooftop of glass'), findsNothing);
        await tester.tap(find.text('附上译文'));
        await tester.pumpAndSettle();
        expect(find.text('A rooftop of glass'), findsOneWidget);

        final sharing = style == AppUiStyle.cupertino;
        final button = tester.widget<AppButton>(
          find.ancestor(
            of: find.text(sharing ? '分享图片' : '保存图片'),
            matching: find.byType(AppButton),
          ),
        );
        final png = await tester.runAsync(() async {
          button.onPressed!();
          return exporter.exported.future.timeout(const Duration(seconds: 5));
        });
        expect(png, isNotNull);
        expect(png!.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        expect(ByteData.sublistView(png).getUint32(16), 1080);
        if (sharing) {
          expect(exporter.origin?.isEmpty, isFalse);
        } else {
          expect(exporter.origin, isNull);
        }
        await tester.pumpAndSettle();
        await tester.tap(find.text('重新选句'));
        await tester.pumpAndSettle();
        expect(find.text('选择 1–4 句歌词 · 4/4'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final brightness in Brightness.values) {
    for (final accent in [Colors.deepOrange, Colors.teal]) {
      testWidgets(
        'Material lyric actions and nested choices follow $accent in $brightness',
        (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            _app(
              playerBoundary: true,
              brightness: brightness,
              accent: accent,
              store: _Store(),
            ),
          );
          await tester.pumpAndSettle();
          final expected = ColorScheme.fromSeed(
            seedColor: accent,
            brightness: brightness,
          ).primary;
          await tester.tap(find.byKey(const ValueKey('lyric-options-control')));
          await tester.pumpAndSettle();
          final list = find.byKey(const ValueKey('lyric-options-list'));
          for (final glyph in [
            Icons.search,
            Icons.style_outlined,
            Icons.text_fields,
            Icons.palette_outlined,
            Icons.lyrics_outlined,
          ]) {
            final icon = find.descendant(
              of: list,
              matching: find.byIcon(glyph),
            );
            await tester.scrollUntilVisible(
              icon,
              80,
              scrollable: find.descendant(
                of: list,
                matching: find.byType(Scrollable),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.widget<Icon>(icon).color ??
                  IconTheme.of(tester.element(icon)).color,
              expected,
            );
          }
          final colorChoice = find.text('歌词颜色');
          await tester.ensureVisible(colorChoice);
          await tester.tap(colorChoice);
          await tester.pumpAndSettle();
          final automatic = find.byIcon(Icons.auto_awesome_rounded);
          expect(
            tester.widget<Icon>(automatic).color ??
                IconTheme.of(tester.element(automatic)).color,
            expected,
          );
          expect(
            tester.widget<Icon>(find.byIcon(Icons.circle).first).color,
            AppLyricHighlightColor.sky.color,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final brightness in Brightness.values) {
    testWidgets(
      'Cupertino lyric options use native groups, live background preferences and nested choices in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        if (const bool.fromEnvironment('GENERATE_LYRIC_INTERFACE_PREVIEWS')) {
          await _loadFonts(tester);
          await tester.runAsync(() async {
            for (final family in [
              'CupertinoSystemText',
              'CupertinoSystemDisplay',
            ]) {
              await (FontLoader(family)..addFont(
                    File(
                      'test/assets/fonts/Roboto-Regular.ttf',
                    ).readAsBytes().then(ByteData.sublistView),
                  ))
                  .load();
            }
            await (FontLoader('packages/cupertino_icons/CupertinoIcons')
                  ..addFont(
                    rootBundle.load(
                      'packages/cupertino_icons/assets/CupertinoIcons.ttf',
                    ),
                  ))
                .load();
          });
        }
        await tester.pumpWidget(
          AppUiStyleScope(
            style: AppUiStyle.cupertino,
            child: _app(
              playerBoundary: true,
              brightness: brightness,
              store: _Store(),
              request: const LyricRequest(trackId: 'song'),
              document: _document.withSource(LyricSource.cache),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (const bool.fromEnvironment('GENERATE_LYRIC_INTERFACE_PREVIEWS')) {
          final player =
              ProviderScope.containerOf(
                    tester.element(find.byType(FullLyricControls)),
                  ).read(playerControllerProvider.notifier)
                  as _Player;
          player.updatePlayback(
            const PlayerTrack(id: 'song', title: 'City Echoes'),
            Duration.zero,
          );
          await tester.pumpAndSettle();
        }
        final optionsButton = find.byKey(
          const ValueKey('lyric-options-control'),
        );
        expect(
          find.descendant(
            of: optionsButton,
            matching: find.byType(CupertinoButton),
          ),
          findsOneWidget,
        );
        await tester.tap(optionsButton);
        await tester.pumpAndSettle();
        expect(find.text('歌词选项'), findsOneWidget);
        expect(find.text('歌词来源'), findsOneWidget);
        expect(find.byType(CupertinoListTile), findsWidgets);
        final list = find.byKey(const ValueKey('lyric-options-list'));
        final route = ModalRoute.of(tester.element(list));
        final container = ProviderScope.containerOf(tester.element(list));
        final config = container.read(appConfigProvider.notifier);
        await tester.ensureVisible(find.text('歌词大小'));
        await tester.pumpAndSettle();
        final position = tester
            .state<ScrollableState>(
              find.descendant(of: list, matching: find.byType(Scrollable)),
            )
            .position;
        final offset = position.pixels;
        for (final enabled in [false, true, false]) {
          config.setShowContentBackground(enabled);
          await tester.pumpAndSettle();
          expect(ModalRoute.of(tester.element(list)), same(route));
          expect(position.pixels, offset);
          for (final section in tester.widgetList<CupertinoListSection>(
            find.byType(CupertinoListSection),
          )) {
            expect(section.decoration!.color!.a, enabled ? 1 : 0);
          }
        }
        await tester.tap(find.text('歌词大小'));
        await tester.pumpAndSettle();
        expect(find.byType(PlayerSheetSurface), findsNWidgets(2));
        expect(
          find.byKey(const ValueKey('settings-lyric-preview')),
          findsNothing,
        );
        expect(find.text('让每一句，都清晰动听'), findsNothing);
        for (final (label, size) in [('小', 20.0), ('中', 24.0), ('大', 28.0)]) {
          final option = find.descendant(
            of: find.byType(PlayerSheetSurface).last,
            matching: find.text(label),
          );
          expect(tester.widget<Text>(option).style?.fontSize, size);
        }
        await tester.tap(find.text('大'));
        await tester.pumpAndSettle();
        expect(
          container.read(appConfigProvider).lyricFontPreset,
          AppLyricFontPreset.large,
        );
        await tester.tap(find.text('歌词大小'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('settings-lyric-preview')),
          findsNothing,
        );
        expect(find.text('让每一句，都清晰动听'), findsNothing);
        Navigator.of(
          tester.element(find.byType(PlayerSheetSurface).last),
        ).pop();
        await tester.pumpAndSettle();
        expect(find.text('歌词选项'), findsOneWidget);
        final toggle = find.byType(CupertinoSwitch);
        await tester.ensureVisible(toggle);
        await tester.pumpAndSettle();
        final oldValue = tester.widget<CupertinoSwitch>(toggle).value;
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(tester.widget<CupertinoSwitch>(toggle).value, !oldValue);
        expect(
          container.read(appConfigProvider).enableWordByWordLyric,
          !oldValue,
        );
        final surface = find.byType(PlayerSheetSurface).last;
        expect(Theme.of(tester.element(list)).brightness, brightness);
        expect(
          tester
              .widget<ColoredBox>(
                find
                    .descendant(of: surface, matching: find.byType(ColoredBox))
                    .first,
              )
              .color
              .a,
          1,
        );
        if (const bool.fromEnvironment('GENERATE_LYRIC_INTERFACE_PREVIEWS')) {
          config.setLocaleCode('en');
          position.jumpTo(0);
          for (final enabled in [false, true]) {
            config.setShowContentBackground(enabled);
            await tester.pumpAndSettle();
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('route-golden')),
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              try {
                final bytes = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                final file = File(
                  '/tmp/he-lyric-interface-previews/cupertino-${brightness.name}-background-$enabled.png',
                );
                await file.parent.create(recursive: true);
                await file.writeAsBytes(bytes!.buffer.asUint8List());
                expect(await file.length(), greaterThan(1024));
              } finally {
                image.dispose();
              }
            });
          }
          config.setLocaleCode('zh');
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byType(AppSheetCloseButton));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('lyric-options-list')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final scenario in ['audio', 'metadata', 'switched']) {
    testWidgets('search navigation passes target duration: $scenario', (
      tester,
    ) async {
      await tester.pumpWidget(_app(store: _Store()));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FullLyricControls)),
      );
      final player =
          container.read(playerControllerProvider.notifier) as _Player;
      const target = PlayerTrack(
        id: 'song',
        title: '城市回声',
        artist: '歌手',
        duration: Duration(seconds: 279),
      );
      player.updatePlayback(target, Duration.zero);
      await tester.pump();
      await tester.tap(find.text('词'));
      await tester.pumpAndSettle();
      player.updatePlayback(
        scenario == 'switched' ? target.copyWith(id: 'next') : target,
        scenario == 'metadata'
            ? Duration.zero
            : const Duration(milliseconds: 301900),
      );
      await tester.tap(find.text('搜索歌词'));
      await tester.pumpAndSettle();
      final page = tester.widget<LyricSearchPage>(find.byType(LyricSearchPage));
      expect(page.target.id, target.id);
      expect(page.target.title, target.title);
      expect(page.target.artist, target.artist);
      expect(
        page.target.duration,
        scenario == 'audio'
            ? const Duration(milliseconds: 301900)
            : target.duration,
      );
      player.updatePlayback(
        target.copyWith(id: 'another'),
        const Duration(seconds: 400),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<LyricSearchPage>(find.byType(LyricSearchPage)).target,
        same(page.target),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final platform in [
    TargetPlatform.macOS,
    TargetPlatform.android,
    TargetPlatform.iOS,
  ]) {
    testWidgets(
      '$platform footer transport remains available at narrow width',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await tester.binding.setSurfaceSize(const Size(390, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(_app());
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('lyric-play-control')),
          findsOneWidget,
        );
        expect(find.text('词'), findsOneWidget);
        expect(find.text('译'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  for (final backdrop in AppPlayerBackdropRegistry.instance.options) {
    final photo = backdrop.backdropKind.supportsLyricBrightness;
    testWidgets(
      'background brightness follows image backdrop support: ${backdrop.metadata.id}',
      (tester) async {
        await tester.pumpWidget(_app(store: _Store()));
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(FullLyricControls)),
        );
        (container.read(appConfigProvider.notifier) as _Config)
            .setPlayerBackdropId(backdrop.metadata.id);
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('lyric-options-control')));
        await tester.pumpAndSettle();
        expect(find.text('背景明暗'), photo ? findsOneWidget : findsNothing);
        expect(find.byType(Slider), findsNothing);
        if (photo) {
          final tile = find.byKey(
            const ValueKey('lyric-photo-brightness-tile'),
          );
          expect(
            find.descendant(of: tile, matching: find.text('100% · 原图')),
            findsOneWidget,
          );
          await tester.ensureVisible(tile);
          await tester.tap(tile);
          await tester.pumpAndSettle();
          expect(find.byType(Slider), findsOneWidget);
          final value = find.byKey(
            const ValueKey('lyric-photo-brightness-value'),
          );
          expect(tester.widget<Text>(value).data, '100% · 原图');
          final slider = tester.widget<Slider>(find.byType(Slider));
          slider.onChanged!(.42);
          slider.onChangeEnd!(.42);
          await tester.pump();
          expect(tester.widget<Text>(value).data, '42%');
          Navigator.of(tester.element(value)).pop();
          await tester.pumpAndSettle();
          expect(find.byType(Slider), findsNothing);
          expect(
            find.descendant(of: tile, matching: find.text('42%')),
            findsOneWidget,
          );
          await tester.tap(tile);
          await tester.pumpAndSettle();
          expect(tester.widget<Slider>(find.byType(Slider)).value, .42);
        }
      },
    );
  }

  testWidgets('English lyric options and automatic color icon are localized', (
    tester,
  ) async {
    await tester.pumpWidget(_app(store: _Store()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(FullLyricControls)),
    );
    final config = container.read(appConfigProvider.notifier) as _Config;
    config.setLocaleCode('en');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('lyric-options-control')));
    await tester.pumpAndSettle();
    expect(find.text('Search lyrics'), findsOneWidget);
    expect(find.text('Lyric style'), findsOneWidget);
    await tester.tap(find.text('Lyric Highlight Color'));
    await tester.pumpAndSettle();
    expect(find.text('Auto'), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);
    expect(find.textContaining('settings.'), findsNothing);
    expect(find.textContaining('player.'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'options opens within player route and $brightness theme boundary',
      (tester) async {
        await tester.pumpWidget(
          _app(playerBoundary: true, brightness: brightness, store: _Store()),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('词'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('搜索歌词'), findsOneWidget);
        final tileContext = tester.element(find.text('搜索歌词'));
        expect(Theme.of(tileContext).brightness, brightness);
        expect(
          Theme.of(tileContext).colorScheme.onSurface,
          isNot(Theme.of(tileContext).colorScheme.surface),
        );
        expect(find.byType(PlayerSheetSurface), findsOneWidget);
        final container = ProviderScope.containerOf(tileContext);
        for (final title in ['歌词大小', '歌词颜色', '歌词样式']) {
          await tester.tap(find.text(title));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(PlayerSheetSurface), findsNWidgets(2));
          final tiles = find.descendant(
            of: find.byType(PlayerSheetSurface).last,
            matching: find.byType(ListTile),
          );
          expect(tiles, findsWidgets);
          expect(Theme.of(tester.element(tiles.first)).brightness, brightness);
          final target = find.text(switch (title) {
            '歌词大小' => '大',
            '歌词颜色' => '樱粉',
            _ => '镜幕',
          });
          await tester.scrollUntilVisible(
            target,
            100,
            scrollable: find
                .descendant(
                  of: find.byType(PlayerSheetSurface).last,
                  matching: find.byType(Scrollable),
                )
                .last,
          );
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
          expect(find.byType(PlayerSheetSurface), findsOneWidget);
        }
        final config = container.read(appConfigProvider);
        expect(config.lyricFontPreset, AppLyricFontPreset.large);
        expect(config.lyricHighlightPreset, AppLyricHighlightColor.values.last);
        expect(config.playerLyricsId, AppPlayerLyricsRegistry.cinemaId);
      },
    );
  }

  testWidgets(
    'legacy model reloads same target when only middle auxiliary content changes',
    (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LyricPanel)),
      );
      final controller = tester
          .widget<fl.LyricView>(find.byType(fl.LyricView))
          .controller;
      final middle = _document.lines[1];
      container
          .read(_documentProvider.notifier)
          .replace(
            LyricDocument(
              lines: [
                _document.lines.first,
                LyricLine(
                  start: middle.start,
                  text: middle.text,
                  translation: 'Replacement translation',
                  romanization: 'Replacement romanization',
                ),
                _document.lines.last,
              ],
            ),
          );
      await tester.pumpAndSettle();
      expect(
        tester.widget<fl.LyricView>(find.byType(fl.LyricView)).controller,
        same(controller),
      );
      expect(
        controller.lyricNotifier.value!.lines[1].translation,
        'Replacement translation',
      );
      await tester.tap(find.text('译'));
      await tester.pumpAndSettle();
      expect(
        controller.lyricNotifier.value!.lines[1].translation,
        'Replacement romanization',
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'auxiliary toggles update rendering, play toggles and progress does not rebuild controls',
    (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FullLyricControls)),
      );
      List<String?> renderedTranslations() => tester
          .widget<fl.LyricView>(find.byType(fl.LyricView))
          .controller
          .lyricNotifier
          .value!
          .lines
          .map((line) => line.translation)
          .toList();
      expect(
        renderedTranslations(),
        _document.lines.map((line) => line.translation),
      );
      expect(find.text('译'), findsOneWidget);
      await tester.tap(find.text('译'));
      await tester.pumpAndSettle();
      expect(find.text('音'), findsOneWidget);
      expect(
        renderedTranslations(),
        _document.lines.map((line) => line.romanization),
      );
      expect(
        container
            .read(displayedLyricDocumentProvider)
            .value!
            .lines
            .first
            .translation,
        'Cheng shi hui sheng',
      );
      await tester.tap(find.text('音'));
      await tester.pumpAndSettle();
      expect(find.text('原'), findsOneWidget);
      expect(renderedTranslations(), everyElement(isNull));
      expect(
        container
            .read(displayedLyricDocumentProvider)
            .value!
            .lines
            .first
            .translation,
        isEmpty,
      );
      await tester.tap(find.byTooltip('播放'));
      await tester.pump();
      expect(find.byTooltip('暂停'), findsOneWidget);
      final before = tester.widget(
        find.byKey(const ValueKey('lyric-options-control')),
      );
      (container.read(playerControllerProvider.notifier) as _Player).progress();
      await tester.pump();
      expect(
        tester.widget(find.byKey(const ValueKey('lyric-options-control'))),
        same(before),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty lyrics retain options and large text fits narrow controls',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(document: const LyricDocument.empty(), scale: 2),
      );
      await tester.pumpAndSettle();
      expect(find.text('词'), findsOneWidget);
      expect(find.text('译'), findsNothing);
      expect(find.text('原'), findsNothing);
      expect(
        find.byKey(const ValueKey('lyric-auxiliary-control')),
        findsNothing,
      );
      expect(find.byTooltip('播放'), findsOneWidget);
      expect(find.text('搜索歌词'), findsOneWidget);
      await tester.tap(find.text('搜索歌词'));
      await tester.pumpAndSettle();
      expect(find.byType(LyricSearchPage), findsOneWidget);
      expect(
        tester.widget<LyricSearchPage>(find.byType(LyricSearchPage)).target.id,
        'song',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('original-only lyrics hide auxiliary control', (tester) async {
    await tester.pumpWidget(
      _app(
        document: const LyricDocument(
          lines: [LyricLine(start: Duration.zero, text: '只有原文')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lyric-auxiliary-control')), findsNothing);
    expect(find.text('词'), findsOneWidget);
  });

  testWidgets(
    'small outlined controls group at left and larger playback sits at right',
    (tester) async {
      tester.view.physicalSize = const Size(390, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
      final auxiliary = rect('lyric-auxiliary-outline');
      final options = rect('lyric-options-outline');
      final play = rect('lyric-play-control');
      expect(auxiliary.width, 28);
      expect(options.width, 28);
      expect(tester.widget<Text>(find.text('词')).style!.fontSize, 14);
      expect(rect('lyric-auxiliary-control').width, greaterThanOrEqualTo(48));
      expect(rect('lyric-options-control').width, greaterThanOrEqualTo(48));
      expect(auxiliary.left - options.right, inInclusiveRange(12, 20));
      expect(auxiliary.right, lessThan(130));
      expect(play.width, 52);
      expect(play.right, 374);
      expect(play.left - auxiliary.right, greaterThan(150));
      expect(auxiliary.center.dy, play.center.dy);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cached lyrics show source and offer a targeted refresh', (
    tester,
  ) async {
    final store = _Store();
    await tester.pumpWidget(
      _app(
        document: _document.withSource(LyricSource.cache),
        request: const LyricRequest(trackId: 'song'),
        store: store,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('词'));
    await tester.pumpAndSettle();
    expect(find.text('歌词来源：缓存'), findsOneWidget);
    expect(find.text('恢复默认歌词'), findsNothing);
    await tester.tap(find.text('清除缓存并重新获取'));
    await tester.pumpAndSettle();
    expect(store.refreshed, isTrue);
    expect(find.text('歌词来源：缓存'), findsNothing);
  });
  for (final style in AppUiStyle.values) {
    testWidgets(
      'lyric options mark navigation and show current values in $style',
      (tester) async {
        await tester.pumpWidget(
          AppUiStyleScope(
            style: style,
            child: _app(
              document: _document.withSource(LyricSource.cache),
              request: const LyricRequest(trackId: 'song'),
              store: _Store(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('词'));
        await tester.pumpAndSettle();

        Finder row(String title) {
          final row = find.ancestor(
            of: find.text(title),
            matching: find.byType(AppListTile),
          );
          expect(row, findsOneWidget);
          return row;
        }

        Finder rowChevron(String title) => find.descendant(
          of: row(title),
          matching: style == AppUiStyle.cupertino
              ? find.byType(CupertinoListTileChevron)
              : find.byIcon(Icons.chevron_right_rounded),
        );
        Finder rowValue(String title, String value) =>
            find.descendant(of: row(title), matching: find.text(value));

        for (final title in [
          '歌词卡片',
          '搜索歌词',
          '歌词时间偏移',
          '歌词样式',
          '歌词大小',
          '歌词颜色',
        ]) {
          expect(rowChevron(title), findsOneWidget, reason: title);
        }
        expect(rowChevron('清除缓存并重新获取'), findsNothing);
        expect(tester.widget<AppListTile>(row('搜索歌词')).subtitle, isNull);
        expect(tester.widget<AppListTile>(row('歌词卡片')).subtitle, isNull);
        expect(rowValue('歌词样式', '经典歌词'), findsOneWidget);
        expect(rowValue('歌词大小', '中'), findsOneWidget);
        expect(rowValue('歌词颜色', '天蓝'), findsOneWidget);

        final container = ProviderScope.containerOf(
          tester.element(row('歌词样式')),
        );
        final config = container.read(appConfigProvider.notifier);
        config.setPlayerLyricsId(AppPlayerLyricsRegistry.cinemaId);
        config.setLyricFontPreset(AppLyricFontPreset.large);
        config.setLyricHighlightMode(AppLyricHighlightMode.auto);
        await tester.pumpAndSettle();
        expect(rowValue('歌词样式', '镜幕'), findsOneWidget);
        expect(rowValue('歌词大小', '大'), findsOneWidget);
        expect(rowValue('歌词颜色', '自动'), findsOneWidget);

        config.setLyricHighlightMode(AppLyricHighlightMode.custom);
        await tester.pumpAndSettle();
        expect(rowValue('歌词颜色', '自定义'), findsOneWidget);

        config.setLyricHighlightPreset(AppLyricHighlightColor.pink);
        await tester.pumpAndSettle();
        expect(rowValue('歌词颜色', '樱粉'), findsOneWidget);
      },
    );
  }
  for (final cupertino in [false, true]) {
    testWidgets(
      'lyric offset sheet replaces options and preserves button order with cupertino=$cupertino',
      (tester) async {
        tester.view.physicalSize = const Size(390, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = _Store();
        const request = LyricRequest(trackId: 'song');
        await tester.pumpWidget(
          AppUiStyleScope(
            style: cupertino ? AppUiStyle.cupertino : AppUiStyle.material,
            child: _app(
              playerBoundary: true,
              document: _document.withSource(LyricSource.cache),
              request: request,
              store: store,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(FullLyricControls)),
        );
        await tester.tap(find.byKey(const ValueKey('lyric-options-control')));
        await tester.pumpAndSettle();
        final tile = find.byKey(const ValueKey('lyric-offset-tile'));
        expect(tile, findsOneWidget);
        expect(find.byType(LyricOffsetControl), findsNothing);
        expect(find.text('提前 0.1 秒'), findsNothing);
        expect(find.text('延后 0.1 秒'), findsNothing);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        final sheet = find.byKey(const ValueKey('lyric-offset-sheet'));
        expect(sheet, findsOneWidget);
        expect(tile, findsNothing);
        expect(find.text('搜索歌词'), findsNothing);
        expect(find.text('清除缓存并重新获取'), findsNothing);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(
          tester.getRect(sheet).top,
          greaterThan(tester.getRect(find.byType(LyricPanel)).center.dy),
        );
        final advance = find.byKey(const ValueKey('lyric-offset-advance'));
        final reset = find.byKey(const ValueKey('lyric-offset-reset'));
        final delay = find.byKey(const ValueKey('lyric-offset-delay'));
        expect(
          tester.getCenter(advance).dx,
          lessThan(tester.getCenter(reset).dx),
        );
        expect(
          tester.getCenter(reset).dx,
          lessThan(tester.getCenter(delay).dx),
        );
        expect(tester.getCenter(reset).dy, tester.getCenter(advance).dy);
        await tester.tap(advance);
        await tester.pumpAndSettle();
        expect(await store.readOffset(request, manual: false), 100);
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('lyric-offset-value')))
              .data,
          '已提前 0.1 秒',
        );
        Navigator.of(tester.element(sheet)).pop();
        await tester.pumpAndSettle();
        expect(find.byType(LyricOffsetControl), findsNothing);
        expect(tile, findsNothing);
        expect(find.text('搜索歌词'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('lyric-options-control')));
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: tile, matching: find.text('已提前 0.1 秒')),
          findsOneWidget,
        );
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('lyric-offset-value')))
              .data,
          '已提前 0.1 秒',
        );
        final player =
            container.read(playerControllerProvider.notifier) as _Player;
        final control = tester.widget<LyricOffsetControl>(
          find.byType(LyricOffsetControl),
        );
        player.progress();
        await tester.pump();
        expect(
          tester.widget<LyricOffsetControl>(find.byType(LyricOffsetControl)),
          same(control),
        );
        player.updatePlayback(
          const PlayerTrack(id: 'next', title: '下一首'),
          Duration.zero,
        );
        await tester.pumpAndSettle();
        expect(tester.widget<AppButton>(advance).onPressed, isNull);
        expect(tester.widget<AppButton>(delay).onPressed, isNull);
        expect(tester.widget<AppButton>(reset).onPressed, isNull);
        expect(await store.readOffset(request, manual: false), 100);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'player boundary footer and open options visual evidence',
    (tester) async {
      useRasterTolerantGoldens();
      await _loadFonts(tester);
      tester.view.physicalSize = const Size(390, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(playerBoundary: true, golden: true, store: _Store()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('词'));
      await tester.pumpAndSettle();
      expect(find.text('搜索歌词'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(const ValueKey('route-golden')),
        matchesGoldenFile('goldens/lyric_options_light.png'),
      );
      await tester.tap(find.text('歌词大小'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('route-golden')),
        matchesGoldenFile('goldens/lyric_size_light.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      tester.view.physicalSize = const Size(800, 640);
      await tester.pumpWidget(_app(golden: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lyric-play-control')), findsOneWidget);
      await expectLater(
        find.byKey(const ValueKey('route-golden')),
        matchesGoldenFile('goldens/full_lyric_controls_desktop.png'),
      );
      debugDefaultTargetPlatformOverride = null;
    },
    skip: !Platform.isMacOS,
  );

  testWidgets('full lyric controls reproducible portrait golden', (
    tester,
  ) async {
    useRasterTolerantGoldens();
    await _loadFonts(tester);
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(golden: true));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('lyric-golden')),
      matchesGoldenFile('goldens/full_lyric_controls.png'),
    );
  }, skip: !Platform.isMacOS);
}

Widget _app({
  LyricDocument document = _document,
  double scale = 1,
  bool golden = false,
  bool playerBoundary = false,
  Brightness brightness = Brightness.light,
  Color? accent,
  LyricStore? store,
  LyricRequest? request,
  LyricCardExporter? cardExporter,
}) => ProviderScope(
  overrides: [
    if (store != null) lyricStoreProvider.overrideWithValue(store),
    if (cardExporter != null)
      lyricCardExporterProvider.overrideWithValue(cardExporter),
    appConfigProvider.overrideWith(_Config.new),
    onlinePlatformsProvider.overrideWith(_EmptyPlatforms.new),
    playerControllerProvider.overrideWith(_Player.new),
    currentLyricDocumentProvider.overrideWith(
      (ref) => AsyncData(
        identical(document, _document)
            ? ref.watch(_documentProvider)
            : document,
      ),
    ),
    currentLyricRequestProvider.overrideWithValue(request),
    lyricPositionProvider.overrideWithValue(Duration.zero),
  ],
  child: MaterialApp(
    builder: (context, child) =>
        RepaintBoundary(key: const ValueKey('route-golden'), child: child!),
    theme:
        (playerBoundary ? ThemeData(brightness: brightness) : ThemeData.dark())
            .copyWith(
              colorScheme: accent == null
                  ? null
                  : ColorScheme.fromSeed(
                      seedColor: accent,
                      brightness: playerBoundary ? brightness : Brightness.dark,
                    ),
              textTheme:
                  (playerBoundary
                          ? ThemeData(brightness: brightness)
                          : ThemeData.dark())
                      .textTheme
                      .apply(
                        fontFamily: 'PreviewRoboto',
                        fontFamilyFallback: ['PreviewCjk'],
                      ),
            ),
    home: Builder(
      builder: (context) {
        final body = MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(
            key: const ValueKey('lyric-golden'),
            child: Scaffold(
              backgroundColor: const Color(0xff182532),
              body: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 40, bottom: 20),
                    child: Text('城市回声', style: TextStyle(fontSize: 24)),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 28),
                      child: golden
                          ? const _GoldenLyricPanel()
                          : const LyricPanel(emptyText: '暂无歌词'),
                    ),
                  ),
                  FullLyricControls(),
                ],
              ),
            ),
          ),
        );
        return playerBoundary ? AppPlayerStyleBoundary(child: body) : body;
      },
    ),
  ),
);

class _RecordingLyricCardExporter extends LyricCardExporter {
  late final exported = Completer<Uint8List>();
  Rect? origin;

  @override
  bool get canSave => true;

  @override
  bool get canShare => true;

  @override
  Future<LyricCardSaveResult> save(Uint8List bytes) async {
    exported.complete(bytes);
    return LyricCardSaveResult.saved;
  }

  @override
  Future<void> share(Uint8List bytes, Rect origin) async {
    this.origin = origin;
    exported.complete(bytes);
  }
}

class _Config extends AppConfigController {
  @override
  void setShowContentBackground(bool value) {
    state = state.copyWith(showContentBackground: value);
  }

  @override
  void setEnableWordByWordLyric(bool value) {
    state = state.copyWith(enableWordByWordLyric: value);
  }

  @override
  void setLyricPhotoBrightness(double brightness, {bool persist = true}) {
    state = state.copyWith(lyricPhotoBrightness: brightness);
  }

  @override
  void setPlayerBackdropId(String id) {
    state = state.copyWith(playerBackdropId: id);
  }

  @override
  void setLocaleCode(String locale) {
    state = state.copyWith(localeCode: locale);
  }

  @override
  void setLyricFontPreset(AppLyricFontPreset preset) {
    state = state.copyWith(lyricFontPreset: preset);
  }

  @override
  void setPlayerLyricsId(String id) {
    state = state.copyWith(playerLyricsId: id);
  }

  @override
  void setLyricHighlightMode(AppLyricHighlightMode mode) {
    state = state.copyWith(lyricHighlightMode: mode);
  }

  @override
  void setLyricHighlightPreset(AppLyricHighlightColor preset) {
    state = state.copyWith(
      lyricHighlightMode: AppLyricHighlightMode.preset,
      lyricHighlightPreset: preset,
    );
  }

  @override
  AppConfigState build() => AppConfigState.initial;
  @override
  void setLyricAuxiliaryMode(AppLyricAuxiliaryMode mode) {
    state = state.copyWith(lyricAuxiliaryMode: mode);
  }
}

class _EmptyPlatforms extends OnlinePlatformsController {
  @override
  Future<List<OnlinePlatform>> build() async => [];
}

class _Player extends PlayerController {
  void updatePlayback(PlayerTrack track, Duration duration) {
    state = state.copyWith(queue: [track], duration: duration);
  }

  @override
  PlayerPlaybackState build() => PlayerPlaybackState.initial(const [
    PlayerTrack(id: 'song', title: '城市回声'),
  ]);
  @override
  Future<void> togglePlayPause() async {
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  void progress() {
    state = state.copyWith(position: const Duration(seconds: 1));
  }
}

// flutter_lyric paints directly and does not inherit Theme fonts. Apply only
// the deterministic test fonts to the real shared lyric style and model.
class _GoldenLyricPanel extends StatefulWidget {
  const _GoldenLyricPanel();
  @override
  State<_GoldenLyricPanel> createState() => _GoldenLyricPanelState();
}

class _GoldenLyricPanelState extends State<_GoldenLyricPanel> {
  final _controller = fl.LyricController();
  @override
  void initState() {
    super.initState();
    _controller.loadLyricModel(
      buildFlutterLyricModel(_document, enableWordByWordLyric: false),
    );
    _controller.setProgress(Duration.zero);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = buildLyricStyle(
      compact: false,
      fontPreset: AppLyricFontPreset.medium,
      activeHighlightColor: const Color(0xff38bdf8),
    );
    TextStyle font(TextStyle style) => style.copyWith(
      fontFamily: 'PreviewRoboto',
      fontFamilyFallback: ['PreviewCjk'],
    );
    return fl.LyricView(
      controller: _controller,
      width: double.infinity,
      height: double.infinity,
      style: style.copyWith(
        textStyle: font(style.textStyle),
        activeStyle: font(style.activeStyle),
        translationStyle: font(style.translationStyle),
      ),
    );
  }
}

class _Store extends LyricStore {
  _Store()
    : super(
        manualDirectory: () async => Directory('/unused'),
        automaticDirectory: () async => Directory('/unused'),
      );
  bool refreshed = false;
  @override
  Future<void> refreshAutomatic(LyricRequest target) async {
    refreshed = true;
  }

  @override
  Future<bool> hasManual(target) async => false;
}

Future<void> _loadFonts(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final pair in [
      ('PreviewRoboto', 'test/assets/fonts/Roboto-Regular.ttf'),
      ('Roboto', 'test/assets/fonts/DroidSansFallback-LyricSubset.ttf'),
      ('PreviewCjk', 'test/assets/fonts/DroidSansFallback-LyricSubset.ttf'),
    ]) {
      final loader = FontLoader(pair.$1)
        ..addFont(File(pair.$2).readAsBytes().then(ByteData.sublistView));
      await loader.load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
}
