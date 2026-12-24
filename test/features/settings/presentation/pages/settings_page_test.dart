import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:he_music_flutter/shared/widgets/app_adaptive_controls.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_data_source.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/config/app_theme_mode.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_playback_engine.dart';
import 'package:he_music_flutter/app/config/app_lyric_font_preset.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_color.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_mode.dart';
import 'package:he_music_flutter/app/config/app_online_audio_quality.dart';
import 'package:he_music_flutter/app/config/app_theme_accent.dart';
import 'package:he_music_flutter/app/router/app_routes.dart';
import 'package:he_music_flutter/app/theme/app_theme.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_icon.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_models.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_registry.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_feature_state.dart';
import 'package:he_music_flutter/features/online/presentation/controllers/online_controller.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/features/settings/domain/settings_catalog.dart';
import 'package:he_music_flutter/features/settings/presentation/pages/about_page.dart';
import 'package:he_music_flutter/features/settings/presentation/pages/settings_navigation_registry.dart';
import 'package:he_music_flutter/shared/widgets/app_back_button.dart';
import 'package:he_music_flutter/features/settings/presentation/pages/settings_page.dart';
import 'package:he_music_flutter/features/settings/presentation/pages/skin_selection_page.dart';
import 'package:he_music_flutter/features/settings/presentation/pages/settings_item_presentation_registry.dart';
import 'package:he_music_flutter/features/settings/presentation/widgets/settings_tiles.dart';
import 'package:he_music_flutter/shared/widgets/app_list_tile.dart';
import 'package:toastification/toastification.dart';

void main() {
  for (final localeCode in ['en', 'zh']) {
    for (final brightness in Brightness.values) {
      for (final (size, scale) in [
        (const Size(390, 844), 1.0),
        (const Size(320, 568), 1.6),
        (const Size(844, 390), 1.6),
      ]) {
        for (final (section, entry, choice) in [
          ('Appearance', 'Interface style', 'Cupertino'),
          ('Playback', 'Wi-Fi Audio Quality', 'flac'),
          ('Lyrics', 'Lyric Highlight Color', 'Emerald'),
          ('Lyrics', 'Lyric Size', 'Large'),
        ]) {
          testWidgets(
            'Cupertino $localeCode $entry selects and cancels at $size x$scale $brightness',
            (tester) async {
              tester.view.devicePixelRatio = 1;
              tester.view.physicalSize = size;
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(tester.view.reset);
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              String localized(String value) => localeCode == 'en'
                  ? value
                  : const {
                          'Appearance': '外观',
                          'Interface style': '界面风格',
                          'Playback': '播放',
                          'Wi-Fi Audio Quality': 'Wi-Fi 播放音质',
                          'Lyrics': '歌词',
                          'Lyric Highlight Color': '歌词颜色',
                          'Lyric Size': '歌词大小',
                          'Medium': '中',
                          'Large': '大',
                          'Emerald': '翠绿',
                          'Sky Blue': '天蓝',
                          'Follow system platform': '跟随系统平台',
                          'Auto': '自动',
                          'Close': '关闭',
                        }[value] ??
                        value;
              final container = _createContainer(
                authToken: null,
                localeCode: localeCode,
              );
              addTearDown(container.dispose);
              final skin = AppSkinRegistry.builtIn(
                AppThemeAccent.appleBlue,
              ).resolve(AppSkinRegistry.classicId);
              var theme = brightness == Brightness.light
                  ? AppTheme.light(
                      skin,
                      uiStyle: AppUiStyle.cupertino,
                      showContentBackground: true,
                    )
                  : AppTheme.dark(
                      skin,
                      uiStyle: AppUiStyle.cupertino,
                      showContentBackground: true,
                    );
              const capture = ValueKey('settings-interface-preview');
              const export = bool.fromEnvironment(
                'GENERATE_SETTINGS_INTERFACE_PREVIEWS',
              );
              if (export) {
                await tester.runAsync(() async {
                  for (final family in [
                    'Roboto',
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
                  if (localeCode == 'zh') {
                    const cjkFontPath = String.fromEnvironment(
                      'SETTINGS_PREVIEW_CJK_FONT',
                    );
                    if (cjkFontPath.isEmpty) {
                      throw StateError(
                        'Set SETTINGS_PREVIEW_CJK_FONT to a full Chinese font for previews.',
                      );
                    }
                    await (FontLoader('SettingsPreviewCjk')..addFont(
                          File(
                            cjkFontPath,
                          ).readAsBytes().then(ByteData.sublistView),
                        ))
                        .load();
                  }
                  await (FontLoader('MaterialIcons')..addFont(
                        rootBundle.load('fonts/MaterialIcons-Regular.otf'),
                      ))
                      .load();
                  await (FontLoader(
                        'packages/cupertino_icons/CupertinoIcons',
                      )..addFont(
                        rootBundle.load(
                          'packages/cupertino_icons/assets/CupertinoIcons.ttf',
                        ),
                      ))
                      .load();
                });
                final previewText = theme.textTheme.apply(
                  fontFamily: 'Roboto',
                  fontFamilyFallback: const ['SettingsPreviewCjk'],
                );
                theme = theme.copyWith(
                  textTheme: previewText,
                  cupertinoOverrideTheme: theme.cupertinoOverrideTheme!
                      .copyWith(
                        textTheme: CupertinoTextThemeData(
                          primaryColor: theme.colorScheme.primary,
                          textStyle: previewText.bodyMedium,
                          navTitleTextStyle: previewText.titleMedium,
                          actionTextStyle: previewText.labelLarge,
                          navActionTextStyle: previewText.labelLarge,
                        ),
                      ),
                );
              }
              await tester.pumpWidget(
                RepaintBoundary(
                  key: capture,
                  child: _buildSettingsApp(
                    container: container,
                    theme: theme,
                    locale: Locale(localeCode),
                  ),
                ),
              );
              await tester.pumpAndSettle();
              await tester.ensureVisible(find.text(localized(section)));
              await tester.tap(find.text(localized(section)));
              await tester.pumpAndSettle();
              await tester.ensureVisible(find.text(localized(entry)));
              if (entry == 'Interface style' && scale == 1) {
                final heading = find.text(
                  localeCode == 'zh' ? '主题与配色' : 'Theme & Color',
                );
                final style = DefaultTextStyle.of(
                  tester.element(heading),
                ).style;
                expect(style.fontSize, 13);
                expect(style.fontWeight, FontWeight.w400);
              }
              if (entry == 'Lyric Size' && scale == 1) {
                final titleRect = tester.getRect(find.text(localized(entry)));
                final valueRect = tester.getRect(
                  find.text(localized('Medium')),
                );
                expect(
                  (titleRect.center.dy - valueRect.center.dy).abs(),
                  lessThan(4),
                );
                expect(valueRect.left, greaterThan(titleRect.right));
              }
              await tester.tap(find.text(localized(entry)));
              await tester.pumpAndSettle();
              expect(find.byType(CupertinoActionSheet), findsNothing);
              if (entry == 'Interface style' && scale == 1) {
                final sheet = find.byType(BottomSheet);
                final heading = find.descendant(
                  of: sheet,
                  matching: find.text(localized(entry)),
                );
                if (localeCode == 'zh') {
                  expect(
                    tester.getCenter(heading).dx,
                    closeTo(tester.getCenter(sheet).dx, 1),
                  );
                }
                final rows = find.descendant(
                  of: sheet,
                  matching: find.byType(CupertinoListTile),
                );
                expect(rows, findsNWidgets(3));
                for (final row in rows.evaluate()) {
                  final tile = row.widget as CupertinoListTile;
                  expect(tile.leading, isNull);
                  expect(tile.subtitle, isNull);
                  expect(
                    tester.getSize(find.byWidget(tile)).height,
                    lessThan(60),
                  );
                }
              }
              final selectedLabel = switch (entry) {
                'Interface style' => 'Follow system platform',
                'Wi-Fi Audio Quality' => 'Auto',
                'Lyric Highlight Color' => 'Sky Blue',
                _ => 'Medium',
              };
              await tester.scrollUntilVisible(
                find.descendant(
                  of: find.byType(BottomSheet),
                  matching: find.text(localized(selectedLabel)),
                ),
                80,
                scrollable: find
                    .descendant(
                      of: find.byType(BottomSheet),
                      matching: find.byType(Scrollable),
                    )
                    .last,
              );
              await tester.pumpAndSettle();
              expect(find.byIcon(CupertinoIcons.check_mark), findsOneWidget);
              await tester.tap(find.byTooltip(localized('Close')));
              await tester.pumpAndSettle();
              expect(find.byType(BottomSheet), findsNothing);
              await tester.tap(find.text(localized(entry)));
              await tester.pumpAndSettle();
              if (entry.startsWith('Lyric')) {
                expect(
                  find.byKey(const ValueKey('settings-lyric-preview')),
                  findsNothing,
                );
              }
              if (export && scale == 1) {
                final boundary = tester.renderObject<RenderRepaintBoundary>(
                  find.byKey(capture),
                );
                await tester.runAsync(() async {
                  final image = await boundary.toImage();
                  try {
                    final bytes = await image.toByteData(
                      format: ui.ImageByteFormat.png,
                    );
                    final file = File(
                      'build/ui-previews/cupertino-$localeCode-${brightness.name}-${entry.toLowerCase().replaceAll(' ', '-')}.png',
                    );
                    await file.parent.create(recursive: true);
                    await file.writeAsBytes(bytes!.buffer.asUint8List());
                  } finally {
                    image.dispose();
                  }
                });
              }
              final target = find.descendant(
                of: find.byType(BottomSheet),
                matching: find.text(localized(choice)),
              );
              await tester.scrollUntilVisible(
                target,
                80,
                scrollable: find
                    .descendant(
                      of: find.byType(BottomSheet),
                      matching: find.byType(Scrollable),
                    )
                    .last,
              );
              await tester.pumpAndSettle();
              await tester.tap(target);
              await tester.pumpAndSettle();
              final config = container.read(appConfigProvider);
              switch (entry) {
                case 'Interface style':
                  expect(
                    config.uiStylePreference,
                    AppUiStylePreference.cupertino,
                  );
                case 'Wi-Fi Audio Quality':
                  expect(
                    config.wifiOnlineAudioQualityPreference,
                    AppOnlineAudioQuality.flac,
                  );
                case 'Lyric Highlight Color':
                  expect(
                    config.lyricHighlightPreset,
                    AppLyricHighlightColor.emerald,
                  );
                case 'Lyric Size':
                  expect(config.lyricFontPreset, AppLyricFontPreset.large);
              }
              expect(find.byType(BottomSheet), findsNothing);
              if (entry == 'Interface style' &&
                  localeCode == 'zh' &&
                  scale == 1) {
                await tester.tap(find.text(localized(entry)));
                await tester.pumpAndSettle();
                final surface = tester.getRect(find.byType(BottomSheet));
                await tester.dragFrom(
                  Offset(surface.center.dx, surface.top + 12),
                  const Offset(0, 400),
                );
                await tester.pumpAndSettle();
                expect(find.byType(BottomSheet), findsNothing);
                expect(
                  container.read(appConfigProvider).uiStylePreference,
                  config.uiStylePreference,
                );
              }
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  }
  testWidgets('settings reserves navigation space and opens sections', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_buildSettingsApp());
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);
    final appBar = find.byType(AppNavigationBar);
    final search = find.byKey(const ValueKey<String>('settings-search-field'));
    expect(
      tester.getTopLeft(search).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(appBar).dy + 16),
    );
    expect(search.hitTestable(), findsOneWidget);
    await tester.tap(find.text('歌词'));
    await tester.pumpAndSettle();
    expect(find.text('歌词大小'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('歌词大小')).dy,
      greaterThan(tester.getBottomLeft(find.byType(AppNavigationBar)).dy),
    );
    expect(tester.takeException(), isNull);
  });

  test('setting option labels and descriptions support English', () {
    final config = AppConfigState.initial.copyWith(localeCode: 'en');

    expect(
      AppThemeAccent.values
          .map((item) => settingsThemeAccentLabel(item, config))
          .toList(),
      <String>[
        'Apple blue',
        'Forest',
        'Ocean',
        'Cobalt',
        'Sunset',
        'Rose',
        'Violet',
        'Amber',
        'Midnight',
        'Mint',
        'Cherry',
        'Graphite',
      ],
    );
    expect(
      AppLyricHighlightColor.values
          .map((item) => settingsLyricHighlightColorLabel(item, config))
          .toList(),
      <String>[
        'Sky Blue',
        'Emerald',
        'Amber',
        'Coral',
        'Violet',
        'Moon White',
        'Cyan',
        'Lime',
        'Orange',
        'Pink',
      ],
    );
    expect(
      AppLyricFontPreset.values
          .map((item) => settingsLyricFontPresetLabel(item, config))
          .toList(),
      <String>['Small', 'Medium', 'Large'],
    );
    expect(
      AppOnlineAudioQuality.values
          .map((item) => settingsOnlineAudioQualityLabel(item, config))
          .toList(),
      <String>[
        'Auto',
        '128mp3',
        '192mp3',
        '320mp3',
        'flac',
        'hires',
        'dolby',
        'galaxy',
        'master',
      ],
    );
    expect(
      settingsOnlineAudioQualityDescription(AppOnlineAudioQuality.auto, config),
      'Select automatically by priority: 320mp3 > hires > flac > 128mp3',
    );
    expect(
      settingsOnlineAudioQualityDescription(
        AppOnlineAudioQuality.mp3128,
        config,
      ),
      'Standard quality, 128 kbps',
    );
    expect(
      settingsOnlineAudioQualityDescription(
        AppOnlineAudioQuality.auto,
        config.copyWith(lastSelectedOnlineAudioQualityName: 'hires'),
      ),
      'Prefer the last manual selection, hires; otherwise use '
      '320mp3 > hires > flac > 128mp3',
    );
    expect(
      settingsItemSubtitle(SettingsItemIds.contentBackground, config),
      'Show translucent backgrounds for cards and list items',
    );
  });

  testWidgets('lyric setting choices follow English locale', (tester) async {
    final container = _createContainer(authToken: null, localeCode: 'en');
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();

    await tester.tap(find.text('Lyrics'));
    await tester.pumpAndSettle();

    expect(find.text('Sky Blue'), findsOneWidget);
    expect(find.text('Medium'), findsOneWidget);
    expect(find.text('天蓝'), findsNothing);
    expect(find.text('中'), findsNothing);

    await tester.tap(find.text('Lyric Size'));
    await tester.pumpAndSettle();

    expect(find.text('Small'), findsOneWidget);
    expect(find.text('Medium'), findsNWidgets(2));
    expect(find.text('Large'), findsOneWidget);
    expect(find.text('小'), findsNothing);
    expect(find.text('大'), findsNothing);
  });

  testWidgets('mobile settings home shows search and four sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('settings-search-field')),
      findsOne,
    );
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('播放'), findsOneWidget);
    expect(find.text('歌词'), findsOneWidget);
    expect(find.text('通用'), findsOneWidget);
  });

  testWidgets('城市声场设置搜索图标与歌曲搜索样式一致', (tester) async {
    final skin = AppSkinRegistry.builtIn(
      AppThemeAccent.graphite,
    ).resolve(AppSkinRegistry.citySoundCreatorId);

    await tester.pumpWidget(_buildSettingsApp(theme: AppTheme.light(skin)));
    await tester.pump();

    final searchIcon = tester.widget<AppSkinIcon>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('settings-search-field')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppSkinIcon && widget.role == AppSkinIconRole.search,
        ),
      ),
    );
    expect(searchIcon.size, 18);
    expect(searchIcon.color, skin.light.colorScheme.primary);
  });

  testWidgets('mobile settings opens the lyric display controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pump();

    await tester.tap(find.text('歌词'));
    await tester.pumpAndSettle();

    expect(find.text('歌词颜色'), findsOneWidget);
    expect(find.text('歌词大小'), findsOneWidget);
    expect(find.text('逐字歌词'), findsOneWidget);
  });

  for (final localeCode in ['en', 'zh']) {
    testWidgets('settings search opens the regrouped settings ($localeCode)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 760);
      addTearDown(tester.view.reset);
      final container = _createContainer(
        authToken: null,
        localeCode: localeCode,
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(_buildSettingsApp(container: container));
      await tester.pumpAndSettle();

      final isEnglish = localeCode == 'en';
      final lyrics = isEnglish ? 'Lyrics' : '歌词';
      final management = isEnglish ? 'Lyrics Management' : '歌词管理';
      for (final (section, group, title, itemId) in [
        (
          lyrics,
          management,
          isEnglish ? 'Automatic lyric cache' : '自动歌词缓存',
          SettingsItemIds.automaticLyricCache,
        ),
        (
          lyrics,
          management,
          isEnglish ? 'Saved lyric choices' : '已手动选择的歌词',
          SettingsItemIds.manualLyrics,
        ),
        (
          lyrics,
          isEnglish ? 'Behavior' : '行为',
          isEnglish ? 'Reset all lyric offsets' : '重置所有歌词偏移',
          SettingsItemIds.resetLyricOffsets,
        ),
        (
          isEnglish ? 'General' : '通用',
          isEnglish ? 'Download' : '下载',
          isEnglish
              ? 'Write ReplayGain Tags on Download'
              : '下载时写入 ReplayGain 标签',
          SettingsItemIds.writeDownloadReplayGainTags,
        ),
      ]) {
        await tester.enterText(
          find.byKey(const ValueKey<String>('settings-search-field')),
          title,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('$section / $title'));
        await tester.pumpAndSettle();

        final page = tester.widget<SettingsPage>(find.byType(SettingsPage));
        expect(page.highlightedItemId, itemId);
        final item = find.byKey(ValueKey<String>('settings-item-$itemId'));
        final itemGroup = find.ancestor(
          of: item,
          matching: find.byType(AppListSection),
        );
        expect(item.hitTestable(), findsOneWidget);
        expect(
          find.descendant(of: itemGroup, matching: find.text(group)),
          findsOneWidget,
        );
        if (itemId == SettingsItemIds.writeDownloadReplayGainTags) {
          final tile = tester.widget<SettingsSwitchTile>(
            find.descendant(
              of: item,
              matching: find.byType(SettingsSwitchTile),
            ),
          );
          expect(tile.highlighted, isTrue);
        }

        await tester.tap(find.byType(AppBackButton));
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets(
    'song playback options explain their behavior only in the sheet',
    (tester) async {
      final container = _createContainer(authToken: null, localeCode: 'en');
      addTearDown(container.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(_buildSettingsApp(container: container));
      await tester.pump();

      await tester.tap(find.text('Playback'));
      await tester.pumpAndSettle();
      final defaultDescription = find.textContaining(
        'In albums, playlists, charts',
      );
      final keepQueueDescription = find.textContaining(
        'without replacing the queue',
      );
      expect(find.text('By list (default)'), findsOneWidget);
      expect(defaultDescription, findsNothing);
      expect(keepQueueDescription, findsNothing);

      await tester.tap(find.text('When choosing a song'));
      await tester.pumpAndSettle();
      expect(defaultDescription, findsOneWidget);
      expect(keepQueueDescription, findsOneWidget);
      await tester.tap(find.text('Play, keep queue'));
      await tester.pumpAndSettle();
      expect(container.read(appConfigProvider).keepQueueOnListSongTap, isTrue);
      expect(find.text('Play, keep queue'), findsOneWidget);
      expect(keepQueueDescription, findsNothing);
    },
  );

  for (final (platform, style) in [
    (TargetPlatform.android, AppUiStyle.material),
    (TargetPlatform.iOS, AppUiStyle.cupertino),
    (TargetPlatform.macOS, AppUiStyle.cupertino),
  ]) {
    testWidgets('$platform shows the audio mixing switch only on mobile', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final container = _createContainer(authToken: null, localeCode: 'en');
      addTearDown(container.dispose);
      final skin = AppSkinRegistry.withCustom(
        AppThemeAccent.appleBlue,
        null,
      ).resolve(null);
      await tester.pumpWidget(
        _buildSettingsApp(
          container: container,
          theme: AppTheme.light(skin, uiStyle: style),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Playback'));
      await tester.pumpAndSettle();

      final title = find.text('Play alongside other apps');
      if (platform == TargetPlatform.macOS) {
        expect(title, findsNothing);
        return;
      }
      final toggle = find.ancestor(
        of: title,
        matching: find.byType(SettingsSwitchTile),
      );
      expect(tester.widget<SettingsSwitchTile>(toggle).value, isFalse);
      final switchControl = find.descendant(
        of: toggle,
        matching: find.byType(
          style == AppUiStyle.material ? Switch : CupertinoSwitch,
        ),
      );
      await tester.ensureVisible(switchControl);
      await tester.pumpAndSettle();
      await tester.tap(switchControl);
      await tester.pumpAndSettle();
      expect(tester.widget<SettingsSwitchTile>(toggle).value, isTrue);
      expect(container.read(appConfigProvider).mixWithOtherApps, isTrue);
    }, variant: TargetPlatformVariant({platform}));
  }

  testWidgets(
    'engine can defer restart, revert, and restart after saving the choice',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final store = _EngineChoiceStore();
      const channel = MethodChannel('com.hemusic/app_restart');
      final messenger = tester.binding.defaultBinaryMessenger;
      var restartCalls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'restart');
        expect(store.savedEngine, AppPlaybackEngine.mpv);
        restartCalls++;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final container = _createContainer(
        authToken: null,
        localeCode: 'en',
        configStore: store,
      );
      addTearDown(container.dispose);
      tester.view.physicalSize = const Size(1170, 2532);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(_buildSettingsApp(container: container));
      await tester.pump();

      await tester.tap(find.text('Playback'));
      await tester.pumpAndSettle();
      final engineTile = find.text('Playback Engine');
      final pending = find.text(
        'Currently using Native. Fully quit and reopen the app to switch.',
      );
      final restartDialog = find.text('Restart to switch playback engines');
      await tester.scrollUntilVisible(engineTile, 250);
      await tester.pumpAndSettle();
      expect(pending, findsNothing);
      Future<void> select(String engine) async {
        await tester.tap(engineTile);
        await tester.pumpAndSettle();
        await tester.tap(find.text(engine).last);
        await tester.pumpAndSettle();
      }

      await select('MPV');
      expect(restartDialog, findsOneWidget);
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(restartCalls, 0);

      expect(
        container.read(appConfigProvider).playbackEngine,
        AppPlaybackEngine.mpv,
      );
      expect(
        container.read(activePlaybackEngineProvider),
        AppPlaybackEngine.native,
      );
      expect(pending, findsOneWidget);

      await select('Native');

      expect(
        container.read(appConfigProvider).playbackEngine,
        AppPlaybackEngine.native,
      );
      expect(pending, findsNothing);
      expect(restartDialog, findsNothing);

      await select('MPV');
      await tester.tap(find.text('Restart now'));
      await tester.pumpAndSettle();
      expect(restartCalls, 1);
    },
  );

  testWidgets('iOS engine change explains how to restart manually', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final container = _createContainer(
      authToken: null,
      localeCode: 'en',
      configStore: _EngineChoiceStore(),
    );
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();

    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();
    final engineTile = find.text('Playback Engine');
    await tester.scrollUntilVisible(engineTile, 250);
    await tester.pumpAndSettle();
    await tester.tap(engineTile);
    await tester.pumpAndSettle();
    await tester.tap(find.text('MPV'));
    await tester.pumpAndSettle();

    expect(
      find.text('Fully quit and reopen the app to apply the change.'),
      findsOneWidget,
    );
    expect(find.text('Restart now'), findsNothing);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(
      container.read(activePlaybackEngineProvider),
      AppPlaybackEngine.native,
    );
  });

  testWidgets('playback settings keep separate Wi-Fi and cellular qualities', (
    tester,
  ) async {
    final container = _createContainer(authToken: null, localeCode: 'en');
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();

    await tester.tap(find.text('Playback'));
    await tester.pumpAndSettle();
    expect(find.text('Wi-Fi Audio Quality'), findsOneWidget);
    expect(find.text('Cellular Audio Quality'), findsOneWidget);

    await tester.tap(find.text('Wi-Fi Audio Quality'));
    await tester.pumpAndSettle();
    final flacOption = find.text('flac').last;
    await tester.ensureVisible(flacOption);
    await tester.pump();
    await tester.tap(flacOption);
    await tester.pumpAndSettle();
    var config = container.read(appConfigProvider);
    expect(config.wifiOnlineAudioQualityPreference, AppOnlineAudioQuality.flac);
    expect(
      config.cellularOnlineAudioQualityPreference,
      AppOnlineAudioQuality.mp3320,
    );

    await tester.tap(find.text('Cellular Audio Quality'));
    await tester.pumpAndSettle();
    final mp3128Option = find.text('128mp3').last;
    await tester.ensureVisible(mp3128Option);
    await tester.pump();
    await tester.tap(mp3128Option);
    await tester.pumpAndSettle();
    config = container.read(appConfigProvider);
    expect(config.wifiOnlineAudioQualityPreference, AppOnlineAudioQuality.flac);
    expect(
      config.cellularOnlineAudioQualityPreference,
      AppOnlineAudioQuality.mp3128,
    );
  });

  testWidgets(
    'interface style can be changed without leaving appearance settings',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      tester.view.physicalSize = const Size(1170, 2532);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(_buildSettingsApp(container: container));
      await tester.pumpAndSettle();
      await tester.tap(find.text('外观'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('界面风格'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cupertino'));
      await tester.pumpAndSettle();
      expect(container.read(appConfigProvider).uiStyle, AppUiStyle.cupertino);
      expect(find.text('主题与配色'), findsOneWidget);
      await tester.tap(find.text('主题色'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apple 蓝'));
      await tester.pumpAndSettle();
      expect(
        container.read(appConfigProvider).themeAccent,
        AppThemeAccent.appleBlue,
      );
      await tester.tap(find.text('界面风格'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Material').last);
      await tester.pumpAndSettle();
      expect(container.read(appConfigProvider).uiStyle, AppUiStyle.material);
      expect(
        container.read(appConfigProvider).themeAccent,
        AppThemeAccent.appleBlue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('mobile appearance section shows grouped settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pump();

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    expect(find.text('主题与配色'), findsOneWidget);
    expect(find.text('显示效果'), findsOneWidget);
    expect(find.text('主题'), findsOneWidget);
    expect(find.text('主题色'), findsOneWidget);
    expect(find.text('皮肤'), findsOneWidget);
    expect(find.text('皮肤动画'), findsOneWidget);
    expect(find.text('显示内容背景'), findsOneWidget);
    expect(find.text('黑白模式'), findsOneWidget);
    expect(find.text('播放器背景样式'), findsNothing);
  });

  testWidgets('content background switch defaults off and updates config', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    expect(container.read(appConfigProvider).showContentBackground, isFalse);
    await tester.tap(find.text('显示内容背景'));
    await tester.pump();
    expect(container.read(appConfigProvider).showContentBackground, isTrue);
  });

  testWidgets('content background setting is searchable', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey<String>('settings-search-field')),
      '卡片背景',
    );
    await tester.pump();

    expect(find.text('外观 / 显示内容背景'), findsOneWidget);
  });

  testWidgets('settings search updates results without rebuilding scaffold', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pump();
    final initialScaffold = tester.widget<Scaffold>(find.byType(Scaffold));

    await tester.enterText(
      find.byKey(const ValueKey<String>('settings-search-field')),
      '卡片背景',
    );
    await tester.pump();

    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)),
      same(initialScaffold),
    );
    expect(find.text('外观 / 显示内容背景'), findsOneWidget);
  });

  for (final (platform, style) in [
    (TargetPlatform.android, AppUiStyle.material),
    (TargetPlatform.iOS, AppUiStyle.cupertino),
  ]) {
    testWidgets('$platform opens About and Updates from General on a phone', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final skin = AppSkinRegistry.withCustom(
        AppThemeAccent.appleBlue,
        null,
      ).resolve(null);

      await tester.pumpWidget(
        _buildSettingsApp(theme: AppTheme.light(skin, uiStyle: style)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('通用'));
      await tester.pumpAndSettle();

      expect(find.byType(AboutPage), findsNothing);
      expect(find.text('自动检查更新'), findsNothing);
      await tester.tap(find.text('关于与更新'));
      await tester.pumpAndSettle();

      final version = tester.getRect(find.text('当前版本'));
      final check = tester.getRect(find.text('检查更新'));
      final autoCheck = tester.getRect(find.text('自动检查更新'));
      final acceleration = tester.getRect(find.text('安装包下载加速'));
      final history = tester.getRect(find.text('版本更新记录'));
      expect(version.bottom, lessThan(check.top));
      expect(check.bottom, lessThan(autoCheck.top));
      expect(autoCheck.bottom, lessThan(acceleration.top));
      expect(acceleration.bottom, lessThan(history.top));
      expect(find.text('选择加速服务并管理服务列表'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-sidebar')), findsNothing);

      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      expect(find.byType(AboutPage), findsNothing);
      expect(find.text('关于与更新'), findsOneWidget);
    }, variant: TargetPlatformVariant({platform}));
  }

  testWidgets('search opens About and scrolls to the auto-update switch', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 420);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('settings-search-field')),
      '自动检查更新',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('通用 / 自动检查更新'));
    await tester.pumpAndSettle();

    expect(find.byType(AboutPage), findsOneWidget);
    expect(find.text('自动检查更新').hitTestable(), findsOneWidget);
  });

  testWidgets('immersive skin disables manual accent and shows skin state', (
    tester,
  ) async {
    final container = _createContainer(
      authToken: null,
      skinId: AppSkinRegistry.citySoundCreatorId,
    );
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();
    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    expect(find.text('跟随皮肤'), findsWidgets);
    expect(find.text('城市声场创作者'), findsOneWidget);
    final accentTile = tester.widget<ListTile>(
      find.ancestor(of: find.text('主题色'), matching: find.byType(ListTile)),
    );
    expect(accentTile.onTap, isNull);
    expect(accentTile.enabled, isFalse);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('settings-item-theme-accent')),
        matching: find.byIcon(Icons.chevron_right_rounded),
      ),
      findsNothing,
    );
  });

  testWidgets('iPad settings keep separate sidebar and detail back buttons', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 768);
    addTearDown(tester.view.reset);
    final skin = AppSkinRegistry.withCustom(
      AppThemeAccent.appleBlue,
      null,
    ).resolve(null);
    final theme = AppTheme.light(
      skin,
      uiStyle: AppUiStyle.cupertino,
    ).copyWith(platform: TargetPlatform.iOS);
    await tester.pumpWidget(_buildSettingsApp(theme: theme));
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(SettingsPage)));
    router.go(AppRoutes.home);
    await tester.pumpAndSettle();
    final settingsRoute = router.push<void>(AppRoutes.settings);
    await tester.pumpAndSettle();

    final sidebarBack = find.descendant(
      of: find.byKey(const ValueKey('settings-sidebar-surface')),
      matching: find.byType(AppBackButton),
    );
    final detailBack = find.descendant(
      of: find.byKey(const ValueKey('settings-detail-pane')),
      matching: find.byType(AppBackButton),
    );
    await tester.tap(find.text('通用'));
    await tester.pumpAndSettle();
    final about = find.text('关于与更新');
    await tester.tap(about);
    await tester.pumpAndSettle();

    expect(sidebarBack, findsOneWidget);
    expect(detailBack, findsOneWidget);
    await tester.tap(detailBack);
    await tester.pumpAndSettle();
    expect(find.byType(AboutPage), findsNothing);
    expect(about, findsOneWidget);

    await tester.tap(about);
    await tester.pumpAndSettle();
    await tester.tap(sidebarBack);
    await tester.pumpAndSettle();
    expect(find.text('home-page'), findsOneWidget);
    expect(find.byType(SettingsPage), findsNothing);
    await settingsRoute;
  });

  for (final (platform, style) in [
    (TargetPlatform.iOS, AppUiStyle.cupertino),
    (TargetPlatform.android, AppUiStyle.material),
    (TargetPlatform.macOS, AppUiStyle.cupertino),
  ]) {
    testWidgets(
      '$platform wide settings open About in a constrained detail pane and keep detail on resize',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1376, 1032);
        addTearDown(tester.view.reset);
        final theme = AppTheme.light(
          AppSkinRegistry.withCustom(
            AppThemeAccent.appleBlue,
            null,
          ).resolve(null),
          uiStyle: style,
        ).copyWith(platform: platform);
        await tester.pumpWidget(_buildSettingsApp(theme: theme));
        await tester.pumpAndSettle();

        final sidebar = find.byKey(const ValueKey('settings-sidebar'));
        final detail = find.byKey(const ValueKey('settings-detail-pane'));
        Finder category(String title) =>
            find.descendant(of: sidebar, matching: find.text(title));
        expect(tester.getSize(find.byType(Scaffold)).width, 1376);
        expect(
          tester.getRect(sidebar).right,
          lessThan(tester.getRect(detail).left),
        );
        await tester.tap(category('歌词'));
        await tester.pumpAndSettle();
        expect(find.text('逐字歌词'), findsOneWidget);
        expect(category('关于'), findsNothing);
        await tester.tap(category('通用'));
        await tester.pumpAndSettle();
        final about = find.descendant(
          of: detail,
          matching: find.byType(AboutPage),
        );
        expect(about, findsNothing);
        await tester.tap(find.text('关于与更新'));
        await tester.pumpAndSettle();
        expect(about, findsOneWidget);
        expect(category('通用'), findsOneWidget);
        final aboutList = find.descendant(
          of: about,
          matching: find.byType(ListView),
        );
        expect(tester.getSize(aboutList).width, 600);
        expect(tester.getCenter(aboutList).dx, tester.getCenter(detail).dx);
        expect(
          tester.getTopLeft(find.text('检查更新')).dy,
          lessThan(tester.getTopLeft(find.text('自动检查更新')).dy),
        );

        final aboutState = tester.state(about);
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(sidebar, findsNothing);
        expect(tester.state(about), same(aboutState));
        await tester.tap(find.byType(AppBackButton));
        await tester.pumpAndSettle();
        expect(about, findsNothing);
        expect(find.text('关于与更新'), findsOneWidget);

        tester.view.physicalSize = const Size(1376, 1032);
        await tester.pumpAndSettle();

        // Skin selection is the same kind of nested setting as a profile form.
        final settingsState = tester.state(find.byType(SettingsPage));
        await tester.tap(category('外观'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('settings-item-skin')));
        await tester.pumpAndSettle();
        final skin = find.descendant(
          of: detail,
          matching: find.byType(SkinSelectionPage),
        );
        expect(skin, findsOneWidget);
        final skinState = tester.state(skin);
        expect(tester.state(find.byType(SettingsPage)), same(settingsState));
        expect(category('外观'), findsOneWidget);

        tester.view.physicalSize = const Size(620, 900);
        await tester.pumpAndSettle();
        expect(sidebar, findsNothing);
        expect(tester.state(skin), same(skinState));
        await tester.tap(find.byType(AppBackButton));
        await tester.pumpAndSettle();
        expect(skin, findsNothing);
        expect(find.text('外观'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('settings-item-skin')),
          findsOneWidget,
        );
      },
    );
  }
  testWidgets('desktop search jumps to lyric font preset item', (tester) async {
    tester.view.physicalSize = const Size(2700, 2700);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey<String>('settings-search-field')),
      '歌词大小',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('歌词 / 歌词大小'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('settings-item-lyric-font-preset')),
      findsOneWidget,
    );
    expect(find.text('逐字歌词'), findsOneWidget);
  });

  testWidgets('word by word lyric switch updates config state', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();

    await tester.tap(find.text('歌词'));
    await tester.pumpAndSettle();

    expect(container.read(appConfigProvider).enableWordByWordLyric, isTrue);

    await tester.tap(find.text('逐字歌词'));
    await tester.pump();

    expect(container.read(appConfigProvider).enableWordByWordLyric, isFalse);
  });

  testWidgets('signed out account section only shows sign in entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pump();

    await tester.tap(find.text('帐号'));
    await tester.pumpAndSettle();

    expect(find.text('登录帐号'), findsOneWidget);
    expect(find.text('个人资料'), findsNothing);
    expect(find.text('修改密码'), findsNothing);
    expect(find.text('设备管理'), findsNothing);
    expect(find.text('退出帐号'), findsNothing);
    expect(find.text('重置推荐标识'), findsNothing);
  });

  testWidgets('signed in account section shows all management entries', (
    tester,
  ) async {
    final container = _createContainer(authToken: 'token');
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();
    await tester.tap(find.text('帐号'));
    await tester.pumpAndSettle();

    expect(find.text('个人资料'), findsOneWidget);
    expect(find.text('修改密码'), findsOneWidget);
    expect(find.text('设备管理'), findsOneWidget);
    expect(find.text('退出帐号'), findsOneWidget);
    expect(find.text('重置推荐标识'), findsOneWidget);
    expect(find.text('登录帐号'), findsNothing);

    final logoutText = tester.widget<Text>(find.text('退出帐号'));
    expect(
      logoutText.style?.color,
      Theme.of(tester.element(find.text('退出帐号'))).colorScheme.error,
    );
  });

  testWidgets('signed out search does not expose protected account entries', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp());
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey<String>('settings-search-field')),
      '个人资料',
    );
    await tester.pump();

    expect(find.text('帐号 / 登录帐号'), findsOneWidget);
    expect(find.text('帐号 / 个人资料'), findsNothing);
  });

  testWidgets('logout requires confirmation and cancel keeps session', (
    tester,
  ) async {
    final container = _createContainer(authToken: 'token');
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();
    await tester.tap(find.text('帐号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出帐号'));
    await tester.pumpAndSettle();

    expect(find.text('退出帐号？'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    final controller =
        container.read(onlineControllerProvider.notifier)
            as _TestOnlineController;
    expect(controller.logoutCalls, 0);
    expect(container.read(appConfigProvider).authToken, 'token');
  });

  testWidgets('confirmed logout clears session and returns home', (
    tester,
  ) async {
    final container = _createContainer(authToken: 'token');
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();
    await tester.tap(find.text('帐号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出帐号'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '退出帐号'));
    await tester.pumpAndSettle();

    final controller =
        container.read(onlineControllerProvider.notifier)
            as _TestOnlineController;
    expect(controller.logoutCalls, 1);
    expect(container.read(appConfigProvider).authToken, isNull);
    expect(find.text('home-page'), findsOneWidget);
    toastification.dismissAll(delayForAnimation: false);
    await tester.pump(const Duration(milliseconds: 700));
  });

  testWidgets('lyric highlight color shows auto summary when mode is auto', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(appConfigProvider.notifier)
        .setLyricHighlightMode(AppLyricHighlightMode.auto);

    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();

    await tester.tap(find.text('歌词'));
    await tester.pumpAndSettle();

    expect(find.text('自动'), findsOneWidget);
  });

  testWidgets('settings does not expose player appearance controls', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    expect(find.text('播放器背景样式'), findsNothing);
    expect(find.text('播放器样式'), findsNothing);
  });

  for (final style in AppUiStyle.values) {
    for (final themeChoice in [true, false]) {
      testWidgets(
        '$style ${themeChoice ? 'theme' : 'language'} choice preserves selection and cancel',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 844);
          addTearDown(tester.view.reset);
          final container = _createContainer(authToken: null);
          addTearDown(container.dispose);
          final before = container.read(appConfigProvider);
          await tester.pumpWidget(
            _buildSettingsApp(
              container: container,
              theme: ThemeData(
                platform: TargetPlatform.android,
                extensions: [AppUiTheme(style: style)],
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(themeChoice ? '外观' : '通用'));
          await tester.pumpAndSettle();
          final entry = themeChoice ? '主题' : '语言';
          await tester.tap(find.text(entry));
          await tester.pumpAndSettle();
          if (style == AppUiStyle.cupertino) {
            final sheet = find.byType(CupertinoActionSheet);
            expect(sheet, findsOneWidget);
            expect(find.byType(BottomSheet), findsNothing);
            expect(
              find.descendant(
                of: sheet,
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Semantics && widget.properties.selected == true,
                ),
              ),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: sheet,
                matching: find.byIcon(CupertinoIcons.check_mark),
              ),
              findsOneWidget,
            );
            await tester.tap(find.text('Cancel'));
          } else {
            expect(find.byType(BottomSheet), findsOneWidget);
            await tester.binding.handlePopRoute();
          }
          await tester.pumpAndSettle();
          expect(container.read(appConfigProvider).themeMode, before.themeMode);
          expect(
            container.read(appConfigProvider).localeCode,
            before.localeCode,
          );
          await tester.tap(find.text(entry));
          await tester.pumpAndSettle();
          await tester.tap(find.text(themeChoice ? '深色' : 'English'));
          await tester.pumpAndSettle();
          if (themeChoice) {
            expect(
              container.read(appConfigProvider).themeMode,
              AppThemeMode.dark,
            );
          } else {
            expect(container.read(appConfigProvider).localeCode, 'en');
          }
          expect(find.byType(CupertinoActionSheet), findsNothing);
          expect(find.byType(BottomSheet), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('language sheet can select system locale', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildSettingsApp(container: container));
    await tester.pump();

    await tester.tap(find.text('通用'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('语言'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跟随系统'));
    await tester.pumpAndSettle();

    expect(container.read(appConfigProvider).localeCode, 'system');
  });
}

Widget _buildSettingsApp({
  ProviderContainer? container,
  ThemeData? theme,
  Locale? locale,
}) {
  final scopeChild = _SettingsTestApp(
    theme: theme ?? ThemeData(platform: TargetPlatform.android),
    locale: locale,
  );
  if (container == null) {
    return ProviderScope(child: scopeChild);
  }
  return UncontrolledProviderScope(container: container, child: scopeChild);
}

class _SettingsTestApp extends StatefulWidget {
  const _SettingsTestApp({required this.theme, this.locale});

  final ThemeData theme;
  final Locale? locale;

  @override
  State<_SettingsTestApp> createState() => _SettingsTestAppState();
}

class _SettingsTestAppState extends State<_SettingsTestApp> {
  late final GoRouter _router = GoRouter(
    initialLocation: AppRoutes.settings,
    routes: <GoRoute>[
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const Scaffold(body: Text('home-page')),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsPage(),
      ),
      GoRoute(
        path: AppRoutes.settingsSection,
        builder: (context, state) => SettingsPage(
          sectionId: state.pathParameters['sectionId'],
          highlightedItemId: state.uri.queryParameters['highlight'],
        ),
      ),
      for (final destination in settingsNavigationDestinations.values)
        GoRoute(
          path: destination.mobileRoute,
          builder: (context, state) => SettingsPage(
            initialDestinationId: destination.itemId,
            highlightedItemId: state.uri.queryParameters['highlight'],
          ),
        ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: widget.theme,
      locale: widget.locale,
      supportedLocales: const [Locale('en'), Locale('zh')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
    );
  }
}

ProviderContainer _createContainer({
  required String? authToken,
  String skinId = AppSkinRegistry.classicId,
  String localeCode = 'zh',
  AppConfigDataSource? configStore,
}) {
  return ProviderContainer(
    overrides: [
      if (configStore != null)
        appConfigDataSourceProvider.overrideWithValue(configStore),
      appConfigProvider.overrideWith(
        () => _TestAppConfigController(
          authToken: authToken,
          skinId: skinId,
          localeCode: localeCode,
        ),
      ),
      onlineControllerProvider.overrideWith(_TestOnlineController.new),
    ],
  );
}

class _EngineChoiceStore extends AppConfigDataSource {
  AppPlaybackEngine? savedEngine;

  @override
  Future<void> savePlaybackEnginePreference(AppPlaybackEngine engine) async {
    savedEngine = engine;
  }
}

class _TestAppConfigController extends AppConfigController {
  _TestAppConfigController({
    required this.authToken,
    required this.skinId,
    required this.localeCode,
  });

  final String? authToken;
  final String skinId;
  final String localeCode;

  @override
  AppConfigState build() {
    return AppConfigState.initial.copyWith(
      authToken: authToken,
      skinId: skinId,
      localeCode: localeCode,
      clearToken: authToken == null,
    );
  }
}

class _TestOnlineController extends OnlineController {
  int logoutCalls = 0;

  @override
  OnlineFeatureState build() => OnlineFeatureState.initial;

  @override
  Future<void> logout() async {
    logoutCalls++;
    ref.read(appConfigProvider.notifier).clearAuthToken();
    state = OnlineFeatureState.initial;
  }
}
