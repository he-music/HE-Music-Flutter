import 'package:he_music_flutter/features/lyrics/presentation/widgets/full_lyric_controls.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:he_music_flutter/app/router/app_routes.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_route_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_playback_engine.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_color.dart';
import 'package:he_music_flutter/app/config/app_player_wide_view.dart';
import 'package:he_music_flutter/app/config/app_player_appearance.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:he_music_flutter/shared/widgets/app_slider.dart';
import 'package:he_music_flutter/shared/widgets/app_button.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_mode.dart';
import 'package:he_music_flutter/app/router/app_route_observers.dart';
import 'package:he_music_flutter/app/theme/player/app_player_scene_palette.dart';
import 'package:he_music_flutter/app/theme/app_theme.dart';
import 'package:he_music_flutter/app/config/app_theme_accent.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_registry.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_theme.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_bottom_sheet_surface.dart';
import 'package:he_music_flutter/app/theme/player/app_player_sheet_material.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_bottom_sheet.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_registry.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_boundary.dart';
import 'package:he_music_flutter/core/audio/audio_spectrum_frame.dart';
import 'package:he_music_flutter/core/audio/audio_spectrum_port.dart';
import 'package:he_music_flutter/core/audio/audio_sleep_timer.dart';
import 'package:he_music_flutter/core/device/screen_wake_lock.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_line.dart';
import 'package:he_music_flutter/features/lyrics/presentation/helpers/cadenza_lyric_layout.dart';
import 'package:he_music_flutter/features/lyrics/presentation/helpers/monet_lyric_layout.dart';
import 'package:he_music_flutter/features/lyrics/presentation/providers/lyrics_providers.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/cadenza_lyric_painter.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/fifty_two_hz_lyric_rail.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/cadenza_lyric_rail.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/monet_lyric_painter.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/monet_lyric_rail.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/partita_lyric_painter.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/partita_lyric_rail.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/tilt_lyric_painter.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/tilt_lyric_rail.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/pendolo_lyric_rail.dart';
import 'package:he_music_flutter/features/lyrics/presentation/widgets/claddagh_lyric_rail.dart';
import 'package:he_music_flutter/features/my/presentation/providers/favorite_song_status_providers.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_platform.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_play_mode.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_quality_option.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/realtime_spectrum_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_audio_provider.dart';
import 'package:he_music_flutter/features/player/presentation/pages/player_page.dart';
import 'package:he_music_flutter/features/player/presentation/providers/artist_photo_provider.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_sleep_timer_provider.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_sheet_section.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_more_sheet_widgets.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/features/player/presentation/styles/player_style_stage.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/cadenza_lyric_page.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_lyric_page.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/monet_lyric_page.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/partita_lyric_page.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/tilt_lyric_page.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/pendolo_lyric_page.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/claddagh_lyric_page.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_queue_sheet.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/player_style_live_preview.dart';
import 'package:he_music_flutter/shared/constants/layout_tokens.dart';
import 'package:he_music_flutter/shared/image/image_color_extractor.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';

import 'package:he_music_flutter/core/audio/cache/audio_cache_provider.dart';
import '../../../../core/audio/cache/cache_surface_test_support.dart';

final _playerTestLyricPositionProvider =
    NotifierProvider<_PlayerTestLyricPositionController, Duration>(
      _PlayerTestLyricPositionController.new,
    );

const _monetFixturePosition = Duration(minutes: 1, seconds: 24);

const _monetFixtureDocument = LyricDocument(
  lines: <LyricLine>[
    LyricLine(
      start: Duration(minutes: 1, seconds: 8),
      end: Duration(minutes: 1, seconds: 14),
      text: '城市回声',
    ),
    LyricLine(
      start: Duration(minutes: 1, seconds: 14),
      end: Duration(minutes: 1, seconds: 20),
      text: '玻璃天台',
    ),
    LyricLine(
      start: Duration(minutes: 1, seconds: 20),
      end: Duration(minutes: 1, seconds: 29),
      text: '低频大厅',
      translation: 'Low Frequency Hall',
      tokens: <LyricToken>[
        LyricToken(
          text: '低频',
          startOffset: Duration.zero,
          duration: Duration(seconds: 2),
        ),
        LyricToken(
          text: '大厅',
          startOffset: Duration(seconds: 2),
          duration: Duration(seconds: 4),
        ),
      ],
    ),
    LyricLine(
      start: Duration(minutes: 1, seconds: 29),
      end: Duration(minutes: 1, seconds: 35),
      text: '信号房间',
    ),
    LyricLine(
      start: Duration(minutes: 1, seconds: 35),
      end: Duration(minutes: 1, seconds: 42),
      text: '现在想听什么',
    ),
  ],
);

void main() {
  for (final brightness in Brightness.values) {
    for (final accent in [Colors.deepOrange, Colors.teal]) {
      testWidgets('Material playback menus retain $accent in $brightness', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        final theme = ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: accent,
            brightness: brightness,
          ),
        );
        await tester.pumpWidget(
          _buildPlayerTestApp(
            controllerFactory: _OnlineTrackPlayerController.new,
            theme: theme,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('player-more-button')));
        await tester.pumpAndSettle();
        final list = find.byKey(const ValueKey('song-actions-sheet-list'));
        for (final glyph in [
          Icons.speed_rounded,
          Icons.volume_up_rounded,
          Icons.bedtime_rounded,
          Icons.palette_outlined,
          Icons.high_quality_rounded,
        ]) {
          final icon = find.descendant(of: list, matching: find.byIcon(glyph));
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
            theme.colorScheme.primary,
          );
        }
        final navigator = Navigator.of(
          tester.element(find.byType(PlayerPage)),
          rootNavigator: true,
        );
        navigator.pop();
        await tester.pumpAndSettle();
        for (final (action, glyphs) in [
          (
            'Sleep Timer',
            [
              Icons.timer_outlined,
              Icons.not_interested_rounded,
              Icons.tune_rounded,
              Icons.check_rounded,
            ],
          ),
          ('Quality', [Icons.graphic_eq_rounded, Icons.check_rounded]),
          ('Download', [Icons.graphic_eq_rounded, Icons.check_rounded]),
        ]) {
          await tester.tap(
            action == 'Download'
                ? find.byIcon(Icons.more_horiz_rounded)
                : find.byKey(const ValueKey('player-more-button')),
          );
          await tester.pumpAndSettle();
          await _scrollPlayerMoreSheetTo(tester, action);
          await tester.tap(find.text(action));
          await tester.pumpAndSettle();
          for (final glyph in glyphs) {
            final icons = find.descendant(
              of: find.byType(BottomSheet),
              matching: find.byIcon(glyph),
            );
            expect(icons, findsWidgets);
            for (final element in icons.evaluate()) {
              expect(
                (element.widget as Icon).color ?? IconTheme.of(element).color,
                theme.colorScheme.primary,
                reason: '$action $glyph must retain the app action accent',
              );
            }
          }
          navigator.pop();
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final style in AppUiStyle.values) {
    testWidgets('empty player retains playback controls in more for $style', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        AppUiStyleScope(
          style: style,
          child: _buildPlayerTestApp(
            controllerFactory: _EmptyTrackPlayerController.new,
            activeEngine: AppPlaybackEngine.mpv,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('player-more-button')));
      await tester.pumpAndSettle();
      expect(find.text('Speed'), findsOneWidget);
      expect(find.text('Volume'), findsOneWidget);
      expect(find.text('Equalizer'), findsOneWidget);
      await tester.tap(find.text('Speed'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(AppSlider),
        ),
        findsOneWidget,
      );
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('player-more-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Equalizer'));
      await tester.pumpAndSettle();
      expect(find.text('Enable equalizer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final style in AppUiStyle.values) {
    testWidgets(
      'native engine shows disabled EQ before MPV restart in $style',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          AppUiStyleScope(
            style: style,
            child: _buildPlayerTestApp(
              controllerFactory: _EmptyTrackPlayerController.new,
              activeEngine: AppPlaybackEngine.native,
              config: AppConfigState.initial.copyWith(
                localeCode: 'en',
                playbackEnginePreference: AppPlaybackEngine.mpv,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('player-more-button')));
        await tester.pumpAndSettle();
        final equalizer = find.widgetWithText(
          PlayerSheetActionTile,
          'Equalizer',
        );
        expect(equalizer, findsOneWidget);
        expect(
          tester.widget<PlayerSheetActionTile>(equalizer).enabled,
          isFalse,
        );
        expect(find.text('Requires MPV'), findsOneWidget);
        await tester.ensureVisible(equalizer);
        await tester.tap(equalizer);
        await tester.pumpAndSettle();
        expect(equalizer, findsOneWidget);
        expect(find.text('Enable equalizer'), findsNothing);
      },
    );
  }
  for (final style in AppUiStyle.values) {
    for (final action in ['Speed', 'Volume']) {
      for (final size in [const Size(390, 844), const Size(844, 390)]) {
        testWidgets('$action sheet fits content at $size with $style', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 844);
          tester.view.padding = const FakeViewPadding(bottom: 34);
          addTearDown(tester.view.reset);
          late _SheetControlsPlayerController controller;
          await tester.pumpWidget(
            AppUiStyleScope(
              style: style,
              child: _buildPlayerTestApp(
                controllerFactory: () =>
                    controller = _SheetControlsPlayerController(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('player-more-button')));
          await tester.pumpAndSettle();
          await _scrollPlayerMoreSheetTo(tester, action);
          await tester.tap(find.text(action));
          await tester.pumpAndSettle();
          final surface = find.byType(BottomSheet);
          final rect = tester.getRect(surface);
          // Cupertino reserves a full touch target for the new close control.
          expect(
            rect.height,
            lessThan(844 * .3 + (style == AppUiStyle.cupertino ? 48 : 0)),
          );
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();
          if (style == AppUiStyle.cupertino) {
            expect(
              find.byIcon(CupertinoIcons.xmark_circle_fill).hitTestable(),
              findsOneWidget,
            );
          }
          final slider = find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(AppSlider),
          );
          expect(
            find.descendant(
              of: surface,
              matching: find.byType(
                style == AppUiStyle.cupertino ? CupertinoSlider : Slider,
              ),
            ),
            findsOneWidget,
          );
          if (style == AppUiStyle.cupertino) {
            // Cupertino sliders begin a drag at the thumb.
            final control = tester.widget<AppSlider>(slider);
            final rect = tester.getRect(
              find.descendant(
                of: slider,
                matching: find.byType(CupertinoSlider),
              ),
            );
            final fraction =
                (control.value - control.min) / (control.max - control.min);
            await tester.dragFrom(
              Offset(
                rect.left + 24 + (rect.width - 48) * fraction,
                rect.center.dy,
              ),
              const Offset(-50, 0),
            );
          } else {
            await tester.drag(slider, const Offset(50, 0));
          }
          await tester.pumpAndSettle();
          expect(
            action == 'Speed' ? controller.lastSpeed : controller.lastVolume,
            isNotNull,
          );
          // Changing accessibility text size while open must keep reset reachable.
          tester.platformDispatcher.textScaleFactorTestValue = 1.6;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpAndSettle();
          final reset = find.text(
            action == 'Speed'
                ? 'Reset to Default (1.0x)'
                : 'Reset to Default (100%)',
          );
          await tester.ensureVisible(reset);
          await tester.pumpAndSettle();
          expect(reset.hitTestable(), findsOneWidget);
          await tester.tap(reset);
          await tester.pumpAndSettle();
          expect(
            action == 'Speed' ? controller.lastSpeed : controller.lastVolume,
            1,
          );
          expect(reset, findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
  for (final style in AppUiStyle.values) {
    testWidgets(
      'sleep timer controls remain reachable after resizing with $style',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          AppUiStyleScope(
            style: style,
            child: _buildPlayerTestApp(
              controllerFactory: _OnlineTrackPlayerController.new,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('player-more-button')));
        await tester.pumpAndSettle();
        await _scrollPlayerMoreSheetTo(tester, 'Sleep Timer');
        await tester.tap(find.text('Sleep Timer'));
        await tester.pumpAndSettle();
        final fill = find.byType(BottomSheet);
        final presetRect = tester.getRect(fill);
        final list = find.byKey(
          const ValueKey('player-sleep-timer-sheet-list'),
        );
        expect(presetRect.bottom - tester.getBottomLeft(list).dy, lessThan(24));
        expect(
          presetRect.bottom - tester.getBottomLeft(find.text('Custom')).dy,
          lessThan(48),
        );
        await _scrollSleepTimerSheetTo(tester, 'Custom');
        await tester.tap(find.text('Custom'));
        await tester.pumpAndSettle();
        final customRect = tester.getRect(find.byType(BottomSheet).last);
        final confirm = find.ancestor(
          of: find.text('Confirm'),
          matching: find.byType(AppButton),
        );
        expect(
          customRect.bottom - tester.getBottomLeft(confirm).dy,
          lessThan(24),
        );
        expect(
          find.byType(CupertinoPicker),
          style == AppUiStyle.cupertino ? findsNWidgets(2) : findsNothing,
        );
        expect(
          find.byType(DropdownButtonFormField<int>),
          style == AppUiStyle.material ? findsNWidgets(2) : findsNothing,
        );
        tester.view.physicalSize = const Size(844, 390);
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Confirm'));
        await tester.pumpAndSettle();
        expect(find.text('Confirm').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final (label, detailPath) in <(String, String)>[
    ('View Album', AppRoutes.albumDetail),
    ('View Artist', AppRoutes.artistDetail),
    ('View Detail', AppRoutes.songDetail),
    ('Watch MV', AppRoutes.videoDetail),
  ]) {
    testWidgets('$label returns to an interactive player twice', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 1200);
      addTearDown(tester.view.reset);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final router = GoRouter(
        initialLocation: AppRoutes.home,
        routes: [
          GoRoute(
            path: AppRoutes.home,
            builder: (_, _) => const Scaffold(body: Text('source page')),
          ),
          GoRoute(
            path: AppRoutes.player,
            pageBuilder: (_, state) => PlayerRoutePage(
              key: state.pageKey,
              child: const AppPlayerStyleBoundary(child: PlayerPage()),
            ),
          ),
          GoRoute(
            path: detailPath,
            builder: (_, _) => const Scaffold(body: Text('detail page')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _NavigationTrackPlayerController.new,
          router: router,
        ),
      );
      unawaited(router.push<void>(AppRoutes.player));
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byIcon(Icons.more_horiz_rounded));
        await tester.pumpAndSettle();
        await _scrollPlayerMoreSheetTo(tester, label);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text('detail page'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        final route = ModalRoute.of(tester.element(find.byType(PlayerPage)))!;
        expect(route.isActive && route.isCurrent, isTrue);
      }
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(find.text('source page'), findsOneWidget);
      expect(find.byType(PlayerPage, skipOffstage: false), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'pending close cannot pop home while player reverse transition is still mounted',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      final cleanup = Completer<void>();
      var blockCleanup = false;
      var calls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (blockCleanup &&
                call.method == 'SystemChrome.setPreferredOrientations') {
              calls++;
              await cleanup.future;
            }
            return null;
          });
      addTearDown(() {
        if (!cleanup.isCompleted) cleanup.complete();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
        debugDefaultTargetPlatformOverride = null;
        tester.view.reset();
      });
      final router = GoRouter(
        initialLocation: AppRoutes.home,
        routes: [
          GoRoute(
            path: AppRoutes.home,
            builder: (_, _) => const Scaffold(body: Text('home remains')),
          ),
          GoRoute(
            path: AppRoutes.player,
            builder: (_, _) =>
                const AppPlayerStyleBoundary(child: PlayerPage()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          router: router,
        ),
      );
      unawaited(router.push<void>(AppRoutes.player));
      await tester.pumpAndSettle();
      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.keyboard_arrow_down_rounded),
      );
      final playerElement = tester.element(find.byType(PlayerPage));
      blockCleanup = true;
      button.onPressed!();
      button.onPressed!();
      await tester.pump();
      expect(calls, 1);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(playerElement.mounted, isTrue);
      expect(ModalRoute.of(playerElement)!.isCurrent, isFalse);
      cleanup.complete();
      await tester.pumpAndSettle();
      expect(find.text('home remains'), findsOneWidget);
      expect(router.canPop(), isFalse);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  for (final drag in [false, true]) {
    for (final systemBack in [false, true]) {
      testWidgets(
        'player exit is single-use during platform cleanup drag=$drag systemBack=$systemBack',
        (tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.android;
          tester.view.physicalSize = const Size(430, 932);
          tester.view.devicePixelRatio = 1;
          final cleanup = Completer<void>();
          var blockCleanup = false;
          var cleanupCalls = 0;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, (call) async {
                if (blockCleanup &&
                    call.method == 'SystemChrome.setPreferredOrientations' &&
                    (call.arguments as List).isEmpty) {
                  cleanupCalls++;
                  await cleanup.future;
                }
                return null;
              });
          addTearDown(() {
            if (!cleanup.isCompleted) cleanup.complete();
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null);
            debugDefaultTargetPlatformOverride = null;
            tester.view.reset();
          });
          final router = GoRouter(
            initialLocation: AppRoutes.home,
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (_, _) => const Scaffold(body: Text('home remains')),
              ),
              GoRoute(
                path: AppRoutes.player,
                pageBuilder: (_, state) => PlayerRoutePage(
                  key: state.pageKey,
                  child: const AppPlayerStyleBoundary(child: PlayerPage()),
                ),
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            _buildPlayerTestApp(
              controllerFactory: _OnlineTrackPlayerController.new,
              router: router,
            ),
          );
          unawaited(router.push<void>(AppRoutes.player));
          await tester.pumpAndSettle();
          final closeButton = tester.widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.keyboard_arrow_down_rounded),
          );
          blockCleanup = true;
          if (drag) {
            await tester.fling(
              find.byType(PlayerDismissRegion),
              const Offset(0, 160),
              1400,
            );
          } else {
            await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
          }
          await tester.pumpAndSettle();
          expect(cleanupCalls, 1);
          // A duplicate click during cleanup must not invoke another close.
          closeButton.onPressed!();
          await tester.pumpAndSettle();
          expect(cleanupCalls, 1);
          if (systemBack) {
            await tester.binding.handlePopRoute();
            // Release cleanup while the popped player is still mounted.
            await tester.pump();
            expect(
              router.routeInformationProvider.value.uri.path,
              AppRoutes.home,
            );
          }
          cleanup.complete();
          await tester.pumpAndSettle();
          expect(find.text('home remains'), findsOneWidget);
          expect(find.byType(PlayerPage), findsNothing);
          expect(router.canPop(), isFalse);
          expect(tester.takeException(), isNull);
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
  }

  testWidgets(
    'player opened as only route returns home instead of popping last page',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: AppRoutes.player,
        routes: [
          GoRoute(
            path: AppRoutes.home,
            builder: (_, _) => const Scaffold(body: Text('home remains')),
          ),
          GoRoute(
            path: AppRoutes.player,
            pageBuilder: (_, state) => PlayerRoutePage(
              key: state.pageKey,
              child: const AppPlayerStyleBoundary(child: PlayerPage()),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          router: router,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
      await tester.pumpAndSettle();
      expect(find.text('home remains'), findsOneWidget);
      expect(router.canPop(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('published cache adds no full player or queue badge', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cache = CacheSurfaceFixture();
    addTearDown(cache.store.dispose);
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        cache: cache,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('在线歌曲'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('player-quality-badge')),
      findsOneWidget,
    );
    final before = visibleCacheSurface(tester);
    cache.publish();
    await tester.pumpAndSettle();
    expect(cache.runtime.snapshot.entryCount, 2);
    expect(visibleCacheSurface(tester), before);
    expect(
      find.textContaining(RegExp('cache|缓存', caseSensitive: false)),
      findsNothing,
    );
    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerQueueSheet), findsOneWidget);
    expect(find.text('在线歌曲'), findsWidgets);
    expect(
      find.textContaining(RegExp('cache|缓存', caseSensitive: false)),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
  test(
    'resolvePlayerLyricHighlightColor should fallback to sky on auto failure',
    () {
      final color = resolvePlayerLyricHighlightColor(
        AppConfigState.initial.copyWith(
          lyricHighlightMode: AppLyricHighlightMode.auto,
        ),
      );

      expect(color, AppLyricHighlightColor.sky.color);
    },
  );

  for (final platform in <TargetPlatform>[
    TargetPlatform.android,
    TargetPlatform.iOS,
  ]) {
    testWidgets('$platform 前台播放器活动会话启用常亮', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final wakeLock = _RecordingScreenWakeLockPort();

      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _WakeLockPlayerController.new,
          screenWakeLockPort: wakeLock,
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(wakeLock.calls, <bool>[true]);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets(
    'mobile player pager spans full width while content keeps gutter',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
        ),
      );
      await tester.pump();
      await tester.pump();

      final pagerRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-mobile-pager')),
      );
      final contentRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-mobile-primary-pane')),
      );

      expect(pagerRect.left, 0);
      expect(pagerRect.right, 430);
      expect(contentRect.left, 20);
      expect(contentRect.right, 410);
    },
  );

  testWidgets('播放器分页和 PopupRoute 不释放常亮', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final wakeLock = _RecordingScreenWakeLockPort();

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _WakeLockPlayerController.new,
        screenWakeLockPort: wakeLock,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey<String>('player-mobile-pager')),
    );
    pager.controller!.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(find.byType(PlayerLyricPage), findsOneWidget);
    expect(find.byType(FullLyricControls), findsOneWidget);
    expect(wakeLock.calls, <bool>[true]);

    final playerContext = tester.element(find.byType(PlayerPage));
    showModalBottomSheet<void>(
      context: playerContext,
      builder: (context) => const SizedBox(
        key: ValueKey<String>('wake-lock-test-sheet'),
        height: 100,
      ),
    );
    await tester.pumpAndSettle();
    expect(wakeLock.calls, <bool>[true]);
    debugDefaultTargetPlatformOverride = null;
    Navigator.of(
      tester.element(
        find.byKey(const ValueKey<String>('wake-lock-test-sheet')),
      ),
    ).pop();
    await tester.pumpAndSettle();

    showDialog<void>(
      context: playerContext,
      builder: (context) =>
          const AlertDialog(key: ValueKey<String>('wake-lock-test-dialog')),
    );
    await tester.pumpAndSettle();
    expect(wakeLock.calls, <bool>[true]);
  });

  testWidgets('生命周期离开 resumed 时释放，恢复后重新启用', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final wakeLock = _RecordingScreenWakeLockPort();

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _WakeLockPlayerController.new,
        screenWakeLockPort: wakeLock,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    for (final state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
      expect(wakeLock.calls.last, isFalse, reason: '$state');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(wakeLock.calls.last, isTrue, reason: '$state -> resumed');
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('完整 PageRoute 覆盖时先释放，返回后恢复且销毁不重复释放', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final ownershipEvents = <String>[];
    final wakeLock = _RecordingScreenWakeLockPort(
      onCall: (enabled) {
        ownershipEvents.add('music:$enabled');
      },
    );

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _WakeLockPlayerController.new,
        screenWakeLockPort: wakeLock,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    final navigator = Navigator.of(tester.element(find.byType(PlayerPage)));
    navigator.push<void>(
      MaterialPageRoute<void>(
        builder: (context) => _WakeOwnershipProbe(events: ownershipEvents),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(ownershipEvents, <String>[
      'music:true',
      'music:false',
      'video:true',
    ]);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(ownershipEvents.last, 'music:true');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(ownershipEvents.last, 'music:false');
    expect(ownershipEvents.where((event) => event == 'music:false').length, 2);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('会话暂停和恢复分别释放与重新启用常亮', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final wakeLock = _RecordingScreenWakeLockPort();
    late _WakeLockPlayerController controller;

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () {
          controller = _WakeLockPlayerController();
          return controller;
        },
        screenWakeLockPort: wakeLock,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    controller.setPlaybackSessionActive(false);
    await tester.pump();
    controller.setPlaybackSessionActive(true);
    await tester.pump();

    expect(wakeLock.calls, <bool>[true, false, true]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Android 原生引擎不捕获已保存舞台的频谱', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final spectrum = _RecordingRealtimeSpectrumController();
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _SpectrumPlayerController.new,
        activeEngine: AppPlaybackEngine.native,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playbackEnginePreference: AppPlaybackEngine.mpv,
          playerStageId: AppPlayerStageRegistry.radialSpectrumId,
        ),
        spectrumController: spectrum,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(spectrum.visibility, isEmpty);
  });

  testWidgets('环形频谱按竖屏歌词页、横屏和生命周期启停捕获', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final spectrum = _RecordingRealtimeSpectrumController();

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _SpectrumPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.radialSpectrumId,
        ),
        spectrumController: spectrum,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(spectrum.visibility, <bool>[true]);

    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey<String>('player-mobile-pager')),
    );
    pager.controller!.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(spectrum.visibility, <bool>[true, false]);

    await tester.binding.setSurfaceSize(const Size(932, 430));
    await tester.pump();
    await tester.pump();
    expect(spectrum.visibility, <bool>[true, false, true]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(spectrum.visibility, <bool>[true, false, true, false]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(spectrum.visibility, <bool>[true, false, true, false, true]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('macOS 播放器失焦时保持频谱，窗口隐藏后停止', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final spectrum = _RecordingRealtimeSpectrumController();

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _SpectrumPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.radialSpectrumId,
        ),
        spectrumController: spectrum,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(spectrum.visibility, <bool>[true]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(spectrum.visibility, <bool>[true]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(spectrum.visibility, <bool>[true, false]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(spectrum.visibility, <bool>[true, false, true]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('环形频谱在 PopupRoute 保持捕获，PageRoute 覆盖时停止并在返回后恢复', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final spectrum = _RecordingRealtimeSpectrumController();

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _SpectrumPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.radialSpectrumId,
        ),
        spectrumController: spectrum,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(spectrum.visibility, <bool>[true]);

    final playerContext = tester.element(find.byType(PlayerPage));
    showDialog<void>(
      context: playerContext,
      builder: (context) =>
          const AlertDialog(key: ValueKey<String>('spectrum-test-dialog')),
    );
    await tester.pumpAndSettle();
    expect(spectrum.visibility, <bool>[true]);

    Navigator.of(
      tester.element(
        find.byKey(const ValueKey<String>('spectrum-test-dialog')),
      ),
    ).pop();
    await tester.pumpAndSettle();

    final navigator = Navigator.of(tester.element(find.byType(PlayerPage)));
    navigator.push<void>(
      MaterialPageRoute<void>(
        builder: (context) =>
            const Scaffold(key: ValueKey<String>('spectrum-covering-page')),
      ),
    );
    await tester.pumpAndSettle();
    expect(spectrum.visibility, <bool>[true, false]);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(spectrum.visibility, <bool>[true, false, true]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(spectrum.visibility, <bool>[true, false, true, false]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('GoRouter 详情页覆盖正在运行的频谱时停止捕获，返回后恢复', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      observers: [appPageRouteObserver],
      routes: [
        GoRoute(path: '/', builder: (_, _) => const PlayerPage()),
        GoRoute(path: '/detail', builder: (_, _) => const Scaffold()),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _SpectrumPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.radialSpectrumId,
        ),
        activeEngine: AppPlaybackEngine.mpv,
        router: router,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PlayerPage)),
    );
    RealtimeSpectrumStatus status() =>
        container.read(realtimeSpectrumControllerProvider).status;
    expect(status(), RealtimeSpectrumStatus.running);

    unawaited(router.push<void>('/detail'));
    await tester.pumpAndSettle();
    expect(status(), RealtimeSpectrumStatus.idle);

    router.pop();
    await tester.pumpAndSettle();
    expect(status(), RealtimeSpectrumStatus.running);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('从环形频谱切回普通样式时停止捕获', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final spectrum = _RecordingRealtimeSpectrumController();

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _SpectrumPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.radialSpectrumId,
        ),
        spectrumController: spectrum,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(spectrum.visibility, <bool>[true]);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PlayerPage)),
    );
    container
        .read(appConfigProvider.notifier)
        .setPlayerStageId(AppPlayerStageRegistry.classicId);
    await tester.pump();
    await tester.pump();

    expect(spectrum.visibility, <bool>[true, false]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('快速会话变化按顺序调用并收敛到最后目标', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final firstCall = Completer<void>();
    final secondCall = Completer<void>();
    final wakeLock = _RecordingScreenWakeLockPort(nextCompletion: firstCall);
    late _WakeLockPlayerController controller;

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () {
          controller = _WakeLockPlayerController();
          return controller;
        },
        screenWakeLockPort: wakeLock,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(wakeLock.calls, <bool>[true]);

    controller.setPlaybackSessionActive(false);
    wakeLock.nextCompletion = secondCall;
    firstCall.complete();
    await tester.pump();
    expect(wakeLock.calls, <bool>[true, false]);

    controller.setPlaybackSessionActive(true);
    secondCall.complete();
    await tester.pump();
    expect(wakeLock.calls, <bool>[true, false, true]);

    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('无活动会话时不申请常亮', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final wakeLock = _RecordingScreenWakeLockPort();

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        screenWakeLockPort: wakeLock,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(wakeLock.calls, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('非移动平台不调用常亮端口', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final wakeLock = _RecordingScreenWakeLockPort();

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _WakeLockPlayerController.new,
        screenWakeLockPort: wakeLock,
      ),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(wakeLock.calls, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('常亮端口失败不影响页面且后续状态可重试', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final wakeLock = _RecordingScreenWakeLockPort(failuresRemaining: 1);
    late _WakeLockPlayerController controller;

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () {
          controller = _WakeLockPlayerController();
          return controller;
        },
        screenWakeLockPort: wakeLock,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.takeException(), isNull);

    controller.setPlaybackSessionActive(false);
    await tester.pump();
    controller.setPlaybackSessionActive(true);
    await tester.pump();

    expect(wakeLock.calls, <bool>[true, true]);
    expect(find.byType(PlayerPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('player more sheet shows add to playlist for online track', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();

    await _scrollPlayerMoreSheetTo(tester, 'Add to Playlist');
    expect(find.text('Add to Playlist'), findsOneWidget);
    await _scrollPlayerMoreSheetTo(tester, 'Download');
    expect(find.text('Download'), findsOneWidget);
  });

  testWidgets('player more sheet uses action sheet height cap', (tester) async {
    const surfaceSize = Size(430, 1200);
    await tester.binding.setSurfaceSize(surfaceSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();

    final listFinder = find.byKey(
      const ValueKey<String>('song-actions-sheet-list'),
    );
    final mediaHeight = MediaQuery.sizeOf(tester.element(listFinder)).height;
    expect(
      tester.getSize(find.byType(BottomSheet)).height,
      closeTo(mediaHeight * LayoutTokens.playerActionSheetHeightFactor, 0.1),
    );
    expect(
      tester.getSize(listFinder).height,
      lessThan(mediaHeight * LayoutTokens.playerActionSheetHeightFactor),
    );
  });

  testWidgets('player more sheet hides add to playlist for local track', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _LocalTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Add to Playlist'), findsNothing);
  });

  testWidgets('sleep timer ticks update only the more sheet summary', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final times = StreamController<DateTime>.broadcast();
    final states = StreamController<SleepTimerState>.broadcast();
    addTearDown(times.close);
    addTearDown(states.close);
    final now = DateTime.now();
    final active = SleepTimerState(
      deadline: now.add(const Duration(minutes: 30)),
      stopAfterCurrent: false,
      waitingForTrackEnd: false,
    );
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        sleepTimerStates: states.stream,
        sleepTimerTimes: times.stream,
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();
    await _scrollPlayerMoreSheetTo(tester, 'Sleep Timer');
    states.add(active);
    times.add(now);
    await tester.pump();
    await tester.pump();

    final listFinder = find.byKey(const ValueKey('song-actions-sheet-list'));
    final initialList = tester.widget<ListView>(listFinder);
    final styleFinder = find.byWidgetPredicate(
      (widget) =>
          widget is PlayerSheetActionTile &&
          widget.icon == Icons.palette_outlined,
    );
    final initialStyle = tester.widget<PlayerSheetActionTile>(styleFinder);
    final timerFinder = find.byWidgetPredicate(
      (widget) =>
          widget is PlayerSheetActionTile &&
          widget.icon == Icons.bedtime_rounded,
    );
    final initialTimer = tester.widget<PlayerSheetActionTile>(timerFinder);
    expect(initialTimer.subtitle, 'In 30 min');
    for (var second = 1; second <= 5; second++) {
      times.add(now.add(Duration(seconds: second)));
      await tester.pump();
      await tester.pump();
      expect(tester.widget<ListView>(listFinder), same(initialList));
      expect(
        tester.widget<PlayerSheetActionTile>(styleFinder),
        same(initialStyle),
      );
      expect(
        tester.widget<PlayerSheetActionTile>(timerFinder),
        same(initialTimer),
      );
    }
    times.add(now.add(const Duration(minutes: 1)));
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<PlayerSheetActionTile>(timerFinder).subtitle,
      'In 29 min',
    );
    expect(tester.widget<ListView>(listFinder), same(initialList));
    expect(
      tester.widget<PlayerSheetActionTile>(styleFinder),
      same(initialStyle),
    );

    times.add(active.deadline!);
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<PlayerSheetActionTile>(timerFinder).subtitle,
      'Stopping soon',
    );
    expect(tester.widget<ListView>(listFinder), same(initialList));

    states.add(
      SleepTimerState(
        deadline: active.deadline,
        stopAfterCurrent: true,
        waitingForTrackEnd: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    final waitingSummary = tester
        .widget<PlayerSheetActionTile>(timerFinder)
        .subtitle;
    expect(waitingSummary, 'Stops after this song');
    states.add(SleepTimerState.inactive);
    await tester.pump();
    await tester.pump();
    expect(tester.widget<PlayerSheetActionTile>(timerFinder).subtitle, 'Off');
    expect(tester.widget<ListView>(listFinder), same(initialList));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('custom sleep timer picker loops hour and minute columns', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      AppUiStyleScope(
        style: AppUiStyle.cupertino,
        child: _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();
    await _scrollPlayerMoreSheetTo(tester, 'Sleep Timer');
    await tester.tap(find.text('Sleep Timer'));
    await tester.pumpAndSettle();

    await _scrollSleepTimerSheetTo(tester, 'Custom');
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();

    final pickers = tester
        .widgetList<CupertinoPicker>(find.byType(CupertinoPicker))
        .toList();
    expect(pickers, hasLength(2));
    expect(pickers[0].childDelegate, isA<ListWheelChildLoopingListDelegate>());
    expect(pickers[1].childDelegate, isA<ListWheelChildLoopingListDelegate>());
  });

  testWidgets('player style selection uses previews and preserves playback', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 844);
    addTearDown(tester.view.reset);
    late _OnlineTrackPlayerController playerController;

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () {
          playerController = _OnlineTrackPlayerController();
          return playerController;
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    final before = playerController.snapshot;

    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();

    expect(find.text('Speed'), findsOneWidget);
    expect(find.text('Volume'), findsOneWidget);
    final styleAction = find.text('Player Style');
    expect(styleAction, findsOneWidget);

    await tester.ensureVisible(styleAction);
    await tester.pumpAndSettle();
    await tester.tap(styleAction);
    await tester.pumpAndSettle();

    expect(find.byType(PlayerStyleLivePreview), findsOneWidget);

    // 通过封面缩略图选择黑胶舞台，播放状态不重置。
    await tester.tap(
      find.byKey(const ValueKey<String>('player-style-option-vinyl')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final after = playerController.snapshot;
    expect(after.currentTrack, same(before.currentTrack));
    expect(after.isPlaying, before.isPlaying);
    expect(after.position, before.position);
    expect(after.queue, same(before.queue));
    expect(after.playMode, before.playMode);
  });

  testWidgets('player page hides desktop lyric actions in utility row', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          enableDesktopLyric: true,
          enableDesktopLyricLock: true,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byIcon(Icons.lyrics), findsNothing);
    expect(find.byIcon(Icons.lock), findsNothing);
    expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
  });

  testWidgets('player download action opens quality sheet for online track', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await _scrollPlayerMoreSheetTo(tester, 'Download');
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();

    expect(find.text('Download Quality'), findsOneWidget);
    expect(find.text('SQ'), findsWidgets);
    expect(find.text('HQ'), findsWidgets);
  });

  testWidgets('local player shows read-only audio quality', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _LocalTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();
    await _scrollPlayerMoreSheetTo(tester, 'Quality');

    expect(find.text('Quality'), findsOneWidget);
    expect(find.text('MP3 · 320 kbps'), findsWidgets);

    await tester.tap(find.text('Quality'));
    await tester.pumpAndSettle();
    expect(find.text('Download Quality'), findsNothing);
  });

  testWidgets('player more sheet shows detail entry for online track', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await _scrollPlayerMoreSheetTo(tester, 'View Detail');

    expect(find.text('View Detail'), findsOneWidget);
  });

  testWidgets('player artist is tappable when its detail page is available', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-artist-action')),
      findsOneWidget,
    );
  });

  for (final style in AppUiStyle.values) {
    for (final count in [1, 2, 6, 7]) {
      testWidgets(
        'player artist choice uses $style presentation for $count artists and returns to player',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 844);
          addTearDown(tester.view.reset);
          final router = GoRouter(
            initialLocation: AppRoutes.player,
            routes: [
              GoRoute(
                path: AppRoutes.player,
                builder: (_, _) =>
                    const AppPlayerStyleBoundary(child: PlayerPage()),
              ),
              GoRoute(
                path: AppRoutes.artistDetail,
                builder: (_, state) => Scaffold(
                  body: Text('Detail ${state.uri.queryParameters['id']}'),
                ),
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            AppUiStyleScope(
              style: style,
              child: _buildPlayerTestApp(
                controllerFactory: () => _MultiArtistPlayerController(count),
                router: router,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final entry = find.byKey(
            const ValueKey<String>('player-artist-action'),
          );
          await tester.tap(entry);
          await tester.pumpAndSettle();
          if (count > 1) {
            final actionSheet = style == AppUiStyle.cupertino && count <= 6;
            expect(
              find.byType(CupertinoActionSheet),
              actionSheet ? findsOneWidget : findsNothing,
            );
            expect(
              find.byType(BottomSheet),
              actionSheet ? findsNothing : findsOneWidget,
            );
            if (actionSheet) {
              await tester.tap(find.text('Cancel'));
            } else {
              await tester.binding.handlePopRoute();
            }
            await tester.pumpAndSettle();
            expect(
              router.routeInformationProvider.value.uri.path,
              AppRoutes.player,
            );
            await tester.tap(entry);
            await tester.pumpAndSettle();
            final lastArtist = find.text('Artist ${count - 1}');
            await tester.scrollUntilVisible(
              lastArtist,
              100,
              scrollable: find
                  .descendant(
                    of: actionSheet
                        ? find.byType(CupertinoActionSheet)
                        : find.byKey(
                            const ValueKey<String>(
                              'player-artist-selection-sheet-list',
                            ),
                          ),
                    matching: find.byType(Scrollable),
                  )
                  .last,
            );
            await tester.tap(lastArtist);
            await tester.pumpAndSettle();
          }
          expect(find.text('Detail artist-${count - 1}'), findsOneWidget);
          expect(find.byType(CupertinoActionSheet), findsNothing);
          expect(find.byType(BottomSheet), findsNothing);
          router.pop();
          await tester.pumpAndSettle();
          expect(entry.hitTestable(), findsOneWidget);
          final route = ModalRoute.of(tester.element(find.byType(PlayerPage)))!;
          expect(route.isActive && route.isCurrent, isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('local player artist opens as an available action', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _LocalTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-artist-action')),
      findsOneWidget,
    );
  });

  testWidgets(
    'player more sheet hides detail album artist comments when platform flags are unsupported',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          featureSupportFlag: BigInt.zero,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('player-artist-action')),
        findsNothing,
      );

      await tester.tap(find.byIcon(Icons.more_horiz_rounded));
      await tester.pumpAndSettle();
      await _scrollPlayerMoreSheetTo(tester, 'Copy Song ID');
      expect(find.text('Watch MV'), findsNothing);

      expect(find.text('View Detail'), findsNothing);
      expect(find.text('View Album'), findsNothing);
      expect(find.text('View Artist'), findsNothing);
      expect(find.text('View Comments'), findsNothing);
    },
  );

  for (final style in AppUiStyle.values) {
    testWidgets(
      'player offers playback and song actions from one more button for $style',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        late _OnlineTrackPlayerController controller;
        await tester.pumpWidget(
          AppUiStyleScope(
            style: style,
            child: _buildPlayerTestApp(
              controllerFactory: () =>
                  controller = _OnlineTrackPlayerController(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final before = controller.snapshot;
        await tester.tap(find.byIcon(Icons.more_horiz_rounded));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('player-playback-settings-button')),
          findsNothing,
        );
        expect(find.text('Speed'), findsOneWidget);
        expect(find.text('Volume'), findsOneWidget);
        expect(find.text('Player Style'), findsOneWidget);
        expect(find.text('More Song Actions'), findsNothing);
        if (style == AppUiStyle.cupertino) {
          expect(find.byType(CupertinoActionSheet), findsNothing);
          expect(find.byType(CupertinoListSection), findsWidgets);
        }
        expect(find.text('Play Next'), findsNothing);
        await _scrollPlayerMoreSheetTo(tester, 'Download');
        expect(find.text('Download'), findsOneWidget);
        await _scrollPlayerMoreSheetTo(tester, 'View Detail');
        expect(find.text('View Detail'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('song-actions-close')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('song-actions-sheet-list')),
          findsNothing,
        );
        expect(controller.snapshot.queue, same(before.queue));
        expect(controller.snapshot.position, before.position);
        expect(controller.snapshot.isPlaying, before.isPlaying);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'actual player panels share close controls and native choices for $style',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.padding = const FakeViewPadding(bottom: 34);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          AppUiStyleScope(
            style: style,
            child: _buildPlayerTestApp(
              controllerFactory: _OnlineTrackPlayerController.new,
              activeEngine: AppPlaybackEngine.mpv,
              config: AppConfigState.initial.copyWith(
                localeCode: 'en',
                uiStyle: style,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('player-playback-mpv')));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.text('Playback info'), findsOneWidget);
        expect(find.text('Playback Engine'), findsOneWidget);
        expect(find.text('Bitrate'), findsNothing);
        if (style == AppUiStyle.cupertino) {
          expect(find.byIcon(CupertinoIcons.xmark_circle_fill), findsOneWidget);
          expect(find.byType(CupertinoActionSheet), findsNothing);
        }
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        await tester.tap(find.byKey(const ValueKey('player-more-button')));
        await tester.pumpAndSettle();
        if (style == AppUiStyle.cupertino) {
          expect(find.byType(CupertinoActionSheet), findsNothing);
          expect(find.byType(CupertinoListSection), findsWidgets);
          expect(find.text('Playback'), findsOneWidget);
          final panel = tester.element(find.byType(PlayerSheetSection));
          final container = ProviderScope.containerOf(panel);
          final scrollable = tester.state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('song-actions-sheet-list')),
              matching: find.byType(Scrollable),
            ),
          );
          for (final enabled in [false, true, false]) {
            container
                .read(appConfigProvider.notifier)
                .setShowContentBackground(enabled);
            await tester.pumpAndSettle();
            expect(
              tester.element(find.byType(PlayerSheetSection)),
              same(panel),
            );
            expect(scrollable.position.pixels, 0);
            for (final section in tester.widgetList<CupertinoListSection>(
              find.byType(CupertinoListSection),
            )) {
              expect(section.decoration!.color!.a, enabled ? 1 : 0);
            }
            final surface = tester.widget<ColoredBox>(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('player-sheet-surface')),
                    matching: find.byType(ColoredBox),
                  )
                  .first,
            );
            expect(surface.color.a, 1);
          }
        }
        final chevron = style == AppUiStyle.cupertino
            ? find.byType(CupertinoListTileChevron)
            : find.byIcon(Icons.chevron_right_rounded);
        Finder option(String title) => find.ancestor(
          of: find.text(title),
          matching: find.byType(PlayerSheetActionTile),
        );
        for (final (title, summary) in [
          ('Player Style', 'Classic'),
          ('Colors & Motion', 'Vivid'),
        ]) {
          await _scrollPlayerMoreSheetTo(tester, title);
          expect(
            find.descendant(of: option(title), matching: find.text(summary)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: option(title), matching: chevron),
            findsOneWidget,
          );
        }
        await _scrollPlayerMoreSheetTo(tester, 'Landscape Mode');
        expect(option('Landscape Mode'), findsOneWidget);
        expect(
          find.descendant(of: option('Landscape Mode'), matching: chevron),
          findsNothing,
        );
        await _scrollPlayerMoreSheetTo(tester, 'Quality');
        await tester.tap(find.text('Quality'));
        await tester.pumpAndSettle();
        expect(find.text('Playback Quality'), findsOneWidget);
        expect(find.byTooltip('Close'), findsOneWidget);
        if (style == AppUiStyle.cupertino) {
          expect(find.byIcon(CupertinoIcons.check_mark), findsOneWidget);
          expect(find.byIcon(Icons.graphic_eq_rounded), findsNothing);
          expect(find.byType(CupertinoListTile), findsNWidgets(2));
        }
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('player-quality-sheet-list')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('player-more-button')));
        await tester.pumpAndSettle();
        await _scrollPlayerMoreSheetTo(tester, 'Player Style');
        await tester.tap(find.text('Player Style'));
        await tester.pumpAndSettle();
        final card = find.byKey(const ValueKey('player-style-option-classic'));
        if (style == AppUiStyle.cupertino) {
          expect(tester.widget(card), isA<CupertinoButton>());
        }
        expect(find.byTooltip('Close'), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('player-style-selection-layout')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('player-more-button')));
        await tester.pumpAndSettle();
        await tester.dragFrom(
          tester.getCenter(
            find.byKey(const ValueKey('player-sheet-drag-handle')),
          ),
          const Offset(0, 600),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('song-actions-sheet-list')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('player switch quality sheet shows quality description', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();
    await _scrollPlayerMoreSheetTo(tester, 'Quality');
    await tester.tap(find.text('Quality'));
    await tester.pumpAndSettle();

    expect(find.text('HQ'), findsWidgets);
    expect(find.textContaining('High Quality'), findsOneWidget);
  });

  for (final skinId in [
    AppSkinRegistry.forestSanctuaryId,
    AppSkinRegistry.tidalSanctuaryId,
    AppSkinRegistry.starlitMelodyId,
    AppSkinRegistry.citySoundCreatorId,
  ]) {
    testWidgets('$skinId player sheets follow skin across backdrop changes', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final skin = AppSkinRegistry.builtIn(
        AppThemeAccent.forest,
      ).resolve(skinId);
      final artwork = await tester.runAsync(
        () => File('test/assets/player/artist_photo.png').readAsBytes(),
      );
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: () => _WidePreviewPlayerController(artwork!),
          theme: AppTheme.light(skin),
          config: AppConfigState.initial.copyWith(
            localeCode: 'en',
            playerStageId: AppPlayerStageRegistry.classicId,
            playerBackdropId: AppPlayerBackdropRegistry.coverGradientId,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final playerContext = tester.element(find.byType(PlayerPage));
      final container = ProviderScope.containerOf(playerContext, listen: false);
      for (final backdrop in [
        AppPlayerBackdropRegistry.coverGradientId,
        AppPlayerBackdropRegistry.albumCoverId,
      ]) {
        container
            .read(appConfigProvider.notifier)
            .setPlayerBackdropId(backdrop);
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.more_horiz_rounded));
        await tester.pumpAndSettle();
        final surface = tester.widget<PlayerSheetSurface>(
          find.byType(PlayerSheetSurface),
        );
        expect(
          surface.style.backgroundColor,
          skin.light.colors.bottomSheetBackground.withValues(alpha: 1),
        );
        expect(surface.style.foregroundColor, skin.light.colorScheme.onSurface);
        final materialContext = tester.element(
          find.byType(PlayerSheetMaterial),
        );
        expect(
          Theme.of(
            materialContext,
          ).extension<AppSkinTheme>()!.config.sheetMotif,
          skin.light.sheetMotif,
        );
        expect(find.byType(AppSkinBottomSheetSurface), findsNothing);
        Navigator.of(playerContext, rootNavigator: true).pop();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('export player interface style previews', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    final artwork = await tester.runAsync(() async {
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
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(
            rootBundle.load(
              'packages/cupertino_icons/assets/CupertinoIcons.ttf',
            ),
          ))
          .load();
      final bytes = await File(
        'test/assets/player/artist_photo.png',
      ).readAsBytes();
      final colors = await colorsFromImageProvider(
        MemoryImage(bytes),
        prioritizeSaturation: false,
      );
      expect(colors, isNotEmpty);
      return bytes;
    });
    const capture = ValueKey('player-interface-preview');
    final skin = AppSkinRegistry.builtIn(
      AppThemeAccent.forest,
    ).resolve(AppSkinRegistry.forestSanctuaryId);
    for (final style in AppUiStyle.values) {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: capture,
            child: AppUiStyleScope(
              style: style,
              child: _buildPlayerTestApp(
                controllerFactory: () => _WidePreviewPlayerController(artwork!),
                platformName: 'QQ Music',
                config: AppConfigState.initial.copyWith(
                  localeCode: 'en',
                  uiStyle: style,
                  playerStageId: AppPlayerStageRegistry.classicId,
                ),
                theme:
                    (brightness == Brightness.light
                            ? AppTheme.light(skin, uiStyle: style)
                            : AppTheme.dark(skin, uiStyle: style))
                        .copyWith(
                          textTheme: ThemeData(
                            brightness: brightness,
                          ).textTheme.apply(fontFamily: 'Roboto'),
                        ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await precacheImage(
            MemoryImage(artwork!),
            tester.element(find.byType(PlayerPage)),
          );
        });
        await tester.pumpAndSettle();
        await _saveInterfacePreview(
          tester,
          capture,
          '${style.name}-${brightness.name}-player',
        );
        final navigator = Navigator.of(
          tester.element(find.byType(PlayerPage)),
          rootNavigator: true,
        );
        await tester.tap(find.byIcon(Icons.more_horiz_rounded));
        await tester.pumpAndSettle();
        final moreSurface = tester.widget<PlayerSheetSurface>(
          find.byType(PlayerSheetSurface),
        );
        final config = brightness == Brightness.light ? skin.light : skin.dark;
        expect(
          moreSurface.style.backgroundColor,
          config.colors.bottomSheetBackground.withValues(alpha: 1),
        );
        expect(find.byType(PlayerSheetMaterial), findsOneWidget);
        expect(find.byType(AppSkinBottomSheetSurface), findsNothing);
        await _saveInterfacePreview(
          tester,
          capture,
          '${style.name}-${brightness.name}-more',
        );
        await _scrollPlayerMoreSheetTo(tester, 'Copy Song ID');
        await _saveInterfacePreview(
          tester,
          capture,
          '${style.name}-${brightness.name}-more-scrolled',
        );
        navigator.pop();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('player-more-button')));
        await tester.pumpAndSettle();
        await _saveInterfacePreview(
          tester,
          capture,
          '${style.name}-${brightness.name}-settings',
        );
        navigator.pop();
        await tester.pumpAndSettle();
        for (final (action, name) in [
          ('Speed', 'speed'),
          ('Sleep Timer', 'sleep'),
          ('Player Style', 'style'),
          ('Quality', 'quality'),
          ('Download', 'download'),
        ]) {
          await tester.tap(
            action == 'Download'
                ? find.byIcon(Icons.more_horiz_rounded)
                : find.byKey(const ValueKey('player-more-button')),
          );
          await tester.pumpAndSettle();
          await _scrollPlayerMoreSheetTo(tester, action);
          await tester.tap(find.text(action));
          await tester.pumpAndSettle();
          if (name != 'style') {
            final surface = tester.widget<PlayerSheetSurface>(
              find.byType(PlayerSheetSurface),
            );
            expect(
              surface.style.backgroundColor,
              config.colors.bottomSheetBackground.withValues(alpha: 1),
            );
          }
          await _saveInterfacePreview(
            tester,
            capture,
            '${style.name}-${brightness.name}-$name',
          );
          navigator.pop();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byIcon(Icons.queue_music_rounded));
        await tester.pumpAndSettle();
        await _saveInterfacePreview(
          tester,
          capture,
          '${style.name}-${brightness.name}-queue',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    }
  }, skip: !const bool.fromEnvironment('GENERATE_PLAYER_INTERFACE_PREVIEWS'));

  testWidgets('export wide player view previews', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    final artwork = await tester.runAsync(() async {
      await (FontLoader('WidePreview')..addFont(
            File(
              'test/assets/fonts/Roboto-Regular.ttf',
            ).readAsBytes().then(ByteData.sublistView),
          ))
          .load();
      await (FontLoader('WidePreviewCjk')..addFont(
            File(
              'test/assets/fonts/DroidSansFallback-PreviewSubset.ttf',
            ).readAsBytes().then(ByteData.sublistView),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      return File('test/assets/player/artist_photo.png').readAsBytes();
    });
    for (final view in AppPlayerWideView.values) {
      const capture = ValueKey('wide-player-preview');
      await tester.pumpWidget(
        RepaintBoundary(
          key: capture,
          child: _buildPlayerTestApp(
            controllerFactory: () => _WidePreviewPlayerController(artwork!),
            lyricDocument: _monetFixtureDocument,
            config: AppConfigState.initial.copyWith(
              localeCode: 'en',
              playerWideView: view,
            ),
            theme: ThemeData.dark().copyWith(
              textTheme: ThemeData.dark().textTheme.apply(
                fontFamily: 'WidePreview',
                fontFamilyFallback: ['WidePreviewCjk'],
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          MemoryImage(artwork!),
          tester.element(find.byType(PlayerPage)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(capture),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('/tmp/he-wide-player-previews/${view.name}.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  }, skip: !const bool.fromEnvironment('GENERATE_WIDE_PLAYER_PREVIEWS'));

  for (final size in const [
    Size(1000, 480),
    Size(1024, 768),
    Size(1366, 1024),
    Size(1440, 960),
    Size(2560, 1080),
  ]) {
    testWidgets(
      'wide player shares stable controls across three views at $size',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          _buildPlayerTestApp(
            controllerFactory: _OnlineTrackPlayerController.new,
            activeEngine: AppPlaybackEngine.mpv,
          ),
        );
        await tester.pumpAndSettle();
        final footer = find.byKey(const ValueKey('player-wide-control-bar'));
        final footerRect = tester.getRect(footer);
        final playRect = tester.getRect(find.byIcon(Icons.play_arrow_rounded));
        expect(footerRect.width, size.width);
        expect(find.byType(PageView), findsNothing);
        expect(find.byKey(const ValueKey('player-wide-stage')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('player-wide-lyrics')),
          findsOneWidget,
        );
        for (final label in ['Cover', 'Lyrics', 'Split']) {
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
          expect(tester.getRect(footer), footerRect);
          expect(
            tester.getRect(find.byIcon(Icons.play_arrow_rounded)),
            playRect,
          );
          expect(
            find.byKey(const ValueKey('player-wide-stage')),
            label == 'Lyrics' ? findsNothing : findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('player-wide-lyrics')),
            label == 'Cover' ? findsNothing : findsOneWidget,
          );
          expect(
            find.byType(FullLyricControls),
            label == 'Cover' ? findsNothing : findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('lyric-play-control')),
            findsNothing,
          );
          expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
          final metadata = find.byKey(const ValueKey('player-track-header'));
          expect(
            find.byKey(const ValueKey('player-playback-status')),
            label == 'Lyrics' ? findsNothing : findsOneWidget,
          );
          if (label == 'Lyrics') {
            expect(
              find.descendant(of: footer, matching: metadata),
              findsOneWidget,
            );
          } else {
            final artworkRect = tester.getRect(
              find.byKey(const ValueKey('player-stage-classic')),
            );
            final metadataRect = tester.getRect(metadata);
            expect(
              metadataRect.left,
              closeTo(
                tester
                    .getRect(find.byKey(const ValueKey('classic-album-cover')))
                    .left,
                .1,
              ),
            );
            expect(metadataRect.top - artworkRect.bottom, closeTo(20, .1));
            expect(
              find.descendant(of: footer, matching: metadata),
              findsNothing,
            );
          }
          expect(
            tester
                .getSize(find.byKey(const ValueKey('player-wide-volume')))
                .width,
            lessThanOrEqualTo(180),
          );
          expect(tester.takeException(), isNull, reason: '$size $label');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets('wide lyrics view suspends spectrum until stage returns', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final spectrum = _RecordingRealtimeSpectrumController();
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _SpectrumPlayerController.new,
        spectrumController: spectrum,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.radialSpectrumId,
        ),
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 300));
    expect(spectrum.visibility, [true]);
    await tester.tap(find.text('Lyrics'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(spectrum.visibility, [true, false]);
    await tester.tap(find.text('Cover'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(spectrum.visibility, [true, false, true]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('wide playback ticks only update progress and volume consumers', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late _WidePlaybackTestController controller;
    var pageBuilds = 0;
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () => controller = _WidePlaybackTestController(),
        onPlayerPageBuild: () => pageBuilds++,
      ),
    );
    await tester.pumpAndSettle();
    final buildsBefore = pageBuilds;
    controller.advance(const Duration(seconds: 42));
    await tester.pump();
    expect(pageBuilds, buildsBefore);
    expect(
      tester
          .widget<Slider>(find.byKey(const ValueKey('player-progress-slider')))
          .value,
      42000,
    );
    final volume = tester.widget<AppSlider>(
      find.byKey(const ValueKey('player-wide-volume')),
    );
    volume.onChanged!(.4);
    await tester.pump();
    expect(
      tester
          .widget<AppSlider>(find.byKey(const ValueKey('player-wide-volume')))
          .value,
      .4,
    );
    expect(pageBuilds, buildsBefore);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide controls fit enlarged system text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-wide-layout')), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('wide view choice and narrow lyric page survive resizing', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(768, 1024));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-wide-layout')), findsNothing);
    tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lyric-play-control')), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-wide-layout')), findsOneWidget);
    await tester.tap(find.text('Cover'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-wide-lyrics')), findsNothing);

    await tester.binding.setSurfaceSize(const Size(768, 1024));
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 1);
    expect(find.byKey(const ValueKey('lyric-play-control')), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('player-wide-lyrics')), findsNothing);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('52Hz reaches the lyrics-only viewport but not the cover pane', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        lyricDocument: _monetFixtureDocument,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerLyricsId: AppPlayerLyricsRegistry.fiftyTwoHzId,
          playerWideView: AppPlayerWideView.lyrics,
        ),
      ),
    );
    await tester.pumpAndSettle();
    tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(1);
    await tester.pumpAndSettle();

    final rail = find.byType(FiftyTwoHzLyricRail);
    final controls = find.byType(FullLyricControls);
    expect(tester.getTopLeft(rail).dx, 0);
    expect(tester.getSize(rail).width, 390);
    expect(tester.getTopLeft(controls).dx, 20);
    expect(tester.widget<FiftyTwoHzLyricRail>(rail).horizontalInset, 20);

    await tester.binding.setSurfaceSize(const Size(1360, 820));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(rail).dx, 0);
    expect(tester.getSize(rail).width, 1360);
    expect(tester.widget<FiftyTwoHzLyricRail>(rail).maxContentWidth, 960);

    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();
    final stage = find.byKey(const ValueKey('player-wide-stage'));
    expect(tester.getRect(rail).left, greaterThan(tester.getRect(stage).right));
    expect(tester.takeException(), isNull);
  });

  testWidgets('player page uses classic color backdrop by default', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-backdrop-cover-gradient')),
      findsOneWidget,
    );
    final stage = find.byKey(const ValueKey<String>('classic-player-stage'));
    final palette = PlayerScenePalette.maybeOf(tester.element(stage));
    expect(palette, isNotNull);
    final sliderTheme = tester.widget<SliderTheme>(
      find.ancestor(
        of: find.byKey(const ValueKey<String>('player-progress-slider')),
        matching: find.byType(SliderTheme),
      ),
    );
    expect(sliderTheme.data.activeTrackColor, palette!.accent);
    final pageIndicators = tester
        .widgetList<AnimatedContainer>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('player-page-indicator')),
            matching: find.byType(AnimatedContainer),
          ),
        )
        .toList();
    expect(pageIndicators, hasLength(2));
    expect(
      (pageIndicators.first.decoration as BoxDecoration).color,
      Colors.white,
    );
    expect(
      (pageIndicators.last.decoration as BoxDecoration).color,
      Colors.white.withValues(alpha: 0.32),
    );
  });

  testWidgets('Monet style uses its lyric host and keeps classic stage', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        lyricDocument: _monetFixtureDocument,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerLyricsId: AppPlayerLyricsRegistry.monetId,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('classic-player-stage')),
      findsOneWidget,
    );

    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey<String>('player-mobile-pager')),
    );
    pager.controller!.jumpToPage(1);
    await tester.pumpAndSettle();

    expect(find.byType(MonetLyricPage), findsOneWidget);
    expect(find.byType(PlayerLyricPage), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('monet-lyric-page')),
      findsOneWidget,
    );
    final monetHost = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey<String>('monet-lyric-page')),
    );
    expect((monetHost.decoration as BoxDecoration).color, isNull);
    expect(
      tester.widget<MonetLyricPage>(find.byType(MonetLyricPage)).palette,
      isNotNull,
    );
    expect(find.byType(MonetLyricRail), findsOneWidget);
    final initialPainter =
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey<String>('monet-lyric-painter')),
                )
                .painter!
            as MonetLyricPainter;
    final initialRenderData = initialPainter.data;
    final activeLine = initialRenderData.lines.singleWhere(
      (line) => line.positioned.entry.status == MonetLyricLineStatus.active,
    );
    expect(activeLine.positioned.entry.line.text, '低频大厅');
    expect(activeLine.translationPainter, isNotNull);
    expect(activeLine.accentPainter, isNotNull);
    final playerPageWidget = tester.widget<PlayerPage>(find.byType(PlayerPage));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PlayerPage)),
    );
    container
        .read(_playerTestLyricPositionProvider.notifier)
        .update(const Duration(minutes: 1, seconds: 25));
    await tester.pump();
    final sameLinePainter =
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey<String>('monet-lyric-painter')),
                )
                .painter!
            as MonetLyricPainter;
    expect(sameLinePainter.data, same(initialRenderData));
    expect(
      tester.widget<PlayerPage>(find.byType(PlayerPage)),
      same(playerPageWidget),
    );

    container
        .read(_playerTestLyricPositionProvider.notifier)
        .update(const Duration(minutes: 1, seconds: 30));
    await tester.pump();
    final crossedPainter =
        tester
                .widget<CustomPaint>(
                  find.byKey(const ValueKey<String>('monet-lyric-painter')),
                )
                .painter!
            as MonetLyricPainter;
    expect(crossedPainter.data, isNot(same(initialRenderData)));
    expect(
      crossedPainter.data.lines
          .singleWhere(
            (line) =>
                line.positioned.entry.status == MonetLyricLineStatus.active,
          )
          .positioned
          .entry
          .line
          .text,
      '信号房间',
    );
    expect(
      tester.widget<PlayerPage>(find.byType(PlayerPage)),
      same(playerPageWidget),
    );
    await tester.pump(const Duration(milliseconds: 400));

    container
        .read(appConfigProvider.notifier)
        .setPlayerLyricsId(AppPlayerLyricsRegistry.legacyId);
    await tester.pump();

    expect(find.byType(MonetLyricPage), findsNothing);
    expect(find.byType(PlayerLyricPage), findsOneWidget);
  });

  testWidgets('Partita style uses active-line chunks with the classic scene', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var playerPageBuilds = 0;
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        lyricDocument: _monetFixtureDocument,
        onPlayerPageBuild: () => playerPageBuilds += 1,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerLyricsId: AppPlayerLyricsRegistry.partitaId,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('classic-player-stage')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-compact-lyric-tap')),
      findsOneWidget,
    );
    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey<String>('player-mobile-pager')),
    );
    pager.controller!.jumpToPage(1);
    await tester.pumpAndSettle();

    expect(find.byType(PartitaLyricPage), findsOneWidget);
    expect(find.byType(PartitaLyricRail), findsOneWidget);
    expect(find.byType(MonetLyricPage), findsNothing);
    expect(find.byType(PlayerLyricPage), findsNothing);
    final host = tester.widget(
      find.byKey(const ValueKey<String>('partita-lyric-page')),
    );
    expect(host, isNot(isA<DecoratedBox>()));
    expect(
      tester.widget<PartitaLyricPage>(find.byType(PartitaLyricPage)).palette,
      isNotNull,
    );

    final initialPainter = _partitaPainter(tester);
    final initialData = initialPainter.data;
    final layout = initialData.layout!;
    expect(layout.sourceLine.text, '低频大厅');
    expect(layout.columns, hasLength(1));
    expect(layout.chunks.length, greaterThan(1));
    expect(
      layout.chunks
          .expand((chunk) => chunk.units)
          .map((unit) => unit.text)
          .join(),
      layout.sourceLine.text,
    );
    expect(
      layout.chunks.map((chunk) => chunk.guide.side.name).toSet(),
      containsAll(<String>{'left', 'right'}),
    );
    expect(initialData.fineTimingEnabled, isTrue);
    expect(initialData.auxiliaryPainter, isNotNull);

    final playerPageWidget = tester.widget<PlayerPage>(find.byType(PlayerPage));
    final initialPlayerPageBuilds = playerPageBuilds;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PlayerPage)),
    );
    container
        .read(_playerTestLyricPositionProvider.notifier)
        .update(const Duration(minutes: 1, seconds: 25));
    await tester.pump();
    final sameLinePainter = _partitaPainter(tester);
    expect(sameLinePainter.data, same(initialData));
    expect(
      tester.widget<PlayerPage>(find.byType(PlayerPage)),
      same(playerPageWidget),
    );
    expect(playerPageBuilds, initialPlayerPageBuilds);
    final playerController =
        container.read(playerControllerProvider.notifier)
            as _OnlineTrackPlayerController;
    playerController.setPlaybackActivity(isPlaying: true, isLoading: false);
    await tester.pump();
    expect(
      tester.widget<PlayerPage>(find.byType(PlayerPage)),
      same(playerPageWidget),
    );
    expect(playerPageBuilds, initialPlayerPageBuilds);
    await tester.pump(const Duration(milliseconds: 1750));
    expect(_partitaPainter(tester).breathing.value, greaterThan(0));

    playerController.setPlaybackActivity(isPlaying: true, isLoading: true);
    await tester.pump();
    expect(
      tester.widget<PlayerPage>(find.byType(PlayerPage)),
      same(playerPageWidget),
    );
    expect(playerPageBuilds, initialPlayerPageBuilds);
    expect(_partitaPainter(tester).breathing.value, 0);

    container
        .read(appConfigProvider.notifier)
        .setPlayerLyricsId(AppPlayerLyricsRegistry.legacyId);
    await tester.pump();
    expect(find.byType(PartitaLyricPage), findsNothing);
    expect(find.byType(PlayerLyricPage), findsOneWidget);
  });

  testWidgets('Cadenza style uses one measured mindscape with classic scene', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var playerPageBuilds = 0;
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        lyricDocument: _monetFixtureDocument,
        onPlayerPageBuild: () => playerPageBuilds += 1,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerLyricsId: AppPlayerLyricsRegistry.cadenzaId,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('classic-player-stage')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-compact-lyric-tap')),
      findsOneWidget,
    );
    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey<String>('player-mobile-pager')),
    );
    pager.controller!.jumpToPage(1);
    await tester.pumpAndSettle();

    expect(find.byType(CadenzaLyricPage), findsOneWidget);
    expect(find.byType(CadenzaLyricRail), findsOneWidget);
    expect(find.byType(PartitaLyricPage), findsNothing);
    expect(find.byType(MonetLyricPage), findsNothing);
    expect(find.byType(PlayerLyricPage), findsNothing);
    expect(
      tester.widget<CadenzaLyricPage>(find.byType(CadenzaLyricPage)).palette,
      isNotNull,
    );

    final initialPainter = _cadenzaPainter(tester);
    final initialData = initialPainter.data;
    final layout = initialData.layout!;
    expect(layout.sourceLine.text, '低频大厅');
    expect(layout.fragments, hasLength(greaterThan(1)));
    expect(layout.heroWordIndex, isNotNull);
    expect(
      layout.fragments.where(
        (fragment) => fragment.wordIndex == layout.heroWordIndex,
      ),
      everyElement(
        isA<CadenzaWordFragment>()
            .having(
              (fragment) => fragment.isSplitAcrossLines,
              'isSplitAcrossLines',
              isFalse,
            )
            .having(
              (fragment) => fragment.isPrimaryFragment,
              'isPrimaryFragment',
              isTrue,
            ),
      ),
    );

    final playerPageWidget = tester.widget<PlayerPage>(find.byType(PlayerPage));
    final initialPlayerPageBuilds = playerPageBuilds;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PlayerPage)),
    );
    container
        .read(_playerTestLyricPositionProvider.notifier)
        .update(const Duration(minutes: 1, seconds: 25));
    await tester.pump();

    expect(_cadenzaPainter(tester).data, same(initialData));
    expect(
      tester.widget<PlayerPage>(find.byType(PlayerPage)),
      same(playerPageWidget),
    );
    expect(playerPageBuilds, initialPlayerPageBuilds);

    container
        .read(_playerTestLyricPositionProvider.notifier)
        .update(const Duration(minutes: 1, seconds: 30));
    await tester.pump();
    expect(_cadenzaPainter(tester).data.layout!.sourceLine.text, '信号房间');
    expect(
      tester.widget<PlayerPage>(find.byType(PlayerPage)),
      same(playerPageWidget),
    );
    expect(playerPageBuilds, initialPlayerPageBuilds);
  });

  testWidgets('Tilt style isolates progress repaint from the player page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var playerPageBuilds = 0;
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        lyricDocument: _monetFixtureDocument,
        onPlayerPageBuild: () => playerPageBuilds += 1,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerLyricsId: AppPlayerLyricsRegistry.tiltId,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey<String>('player-mobile-pager')),
    );
    pager.controller!.jumpToPage(1);
    await tester.pumpAndSettle();

    expect(find.byType(TiltLyricPage), findsOneWidget);
    expect(find.byType(TiltLyricRail), findsOneWidget);
    final initialData = _tiltPainter(tester).data;
    expect(initialData.layout?.sourceLine.text, '低频大厅');
    final initialPlayerPageBuilds = playerPageBuilds;
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PlayerPage)),
    );

    container
        .read(_playerTestLyricPositionProvider.notifier)
        .update(const Duration(minutes: 1, seconds: 25));
    await tester.pump();

    expect(_tiltPainter(tester).data, same(initialData));
    expect(playerPageBuilds, initialPlayerPageBuilds);

    container
        .read(_playerTestLyricPositionProvider.notifier)
        .update(const Duration(minutes: 1, seconds: 30));
    await tester.pump();

    expect(_tiltPainter(tester).data, isNot(same(initialData)));
    expect(_tiltPainter(tester).data.layout?.sourceLine.text, '信号房间');
    expect(playerPageBuilds, initialPlayerPageBuilds);
  });

  testWidgets(
    'Pendolo selection mounts the native wheel without page progress rebuilds',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var builds = 0;
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          lyricDocument: _monetFixtureDocument,
          onPlayerPageBuild: () => builds++,
          config: AppConfigState.initial.copyWith(
            localeCode: 'en',
            playerLyricsId: AppPlayerLyricsRegistry.pendoloId,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      tester
          .widget<PageView>(
            find.byKey(const ValueKey<String>('player-mobile-pager')),
          )
          .controller!
          .jumpToPage(1);
      await tester.pumpAndSettle();
      expect(find.byType(PendoloLyricPage), findsOneWidget);
      expect(find.byType(PendoloLyricRail), findsOneWidget);
      final initialBuilds = builds;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PlayerPage)),
      );
      container
          .read(_playerTestLyricPositionProvider.notifier)
          .update(const Duration(minutes: 1, seconds: 25));
      await tester.pump();
      expect(builds, initialBuilds);
      container
          .read(_playerTestLyricPositionProvider.notifier)
          .update(const Duration(minutes: 1, seconds: 30));
      await tester.pump();
      expect(builds, initialBuilds);
    },
  );
  testWidgets(
    'Claddagh selection mounts the native orbit without page progress rebuilds',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var builds = 0;
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          lyricDocument: _monetFixtureDocument,
          onPlayerPageBuild: () => builds++,
          config: AppConfigState.initial.copyWith(
            localeCode: 'en',
            playerLyricsId: AppPlayerLyricsRegistry.claddaghId,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      tester
          .widget<PageView>(
            find.byKey(const ValueKey<String>('player-mobile-pager')),
          )
          .controller!
          .jumpToPage(1);
      await tester.pumpAndSettle();
      expect(find.byType(CladdaghLyricPage), findsOneWidget);
      expect(find.byType(CladdaghLyricRail), findsOneWidget);
      final initialBuilds = builds;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PlayerPage)),
      );
      container
          .read(_playerTestLyricPositionProvider.notifier)
          .update(const Duration(minutes: 1, seconds: 25));
      await tester.pump();
      expect(builds, initialBuilds);
      container
          .read(_playerTestLyricPositionProvider.notifier)
          .update(const Duration(minutes: 1, seconds: 30));
      await tester.pump();
      expect(builds, initialBuilds);
    },
  );

  testWidgets('favorite heart stays red across all player styles', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PlayerPage)),
    );
    container
        .read(favoriteSongStatusProvider.notifier)
        .addSong(songId: 'song-1', platform: 'qq');
    await tester.pump();

    for (final styleId in AppPlayerStageRegistry.builtInIds) {
      container.read(appConfigProvider.notifier).setPlayerStageId(styleId);
      await tester.pump();

      final heart = tester.widget<Icon>(find.byIcon(Icons.favorite_rounded));
      expect(heart.color, Colors.redAccent, reason: styleId);
    }
  });

  testWidgets('player page switches stage backdrop from config', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.vinylId,
          playerAppearance: const AppPlayerAppearance(accentColor: 0xffedc968),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-backdrop-cover-gradient')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('vinyl-player-stage')),
      findsOneWidget,
    );
    expect(
      PlayerScenePalette.maybeOf(
        tester.element(
          find.byKey(const ValueKey<String>('vinyl-player-stage')),
        ),
      )?.accent,
      const Color(0xffedc968),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(Duration.zero);
  });

  for (final size in [const Size(430, 900), const Size(1440, 900)]) {
    testWidgets('cassette with artist photo keeps track metadata at $size', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          config: AppConfigState.initial.copyWith(
            localeCode: 'en',
            playerStageId: AppPlayerStageRegistry.cassetteId,
            playerBackdropId: AppPlayerBackdropRegistry.artistPhotoId,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('player-track-header')),
        size.width >= 1000 ? findsOneWidget : findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('player-cassette-track-header')),
        findsOneWidget,
      );
      expect(find.text('在线歌曲'), findsWidgets);
      expect(find.text('测试歌手'), findsWidgets);
      expect(
        find.byKey(const ValueKey<String>('cassette-player-stage')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final (platform, size) in [
    (TargetPlatform.android, const Size(430, 900)),
    (TargetPlatform.android, const Size(844, 390)),
    (TargetPlatform.macOS, const Size(1440, 900)),
  ]) {
    for (final stageId in ['classic', 'none', 'vinyl', 'cassette']) {
      testWidgets('$stageId keeps its layout across backgrounds at $size', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        Rect? stageRect;
        Rect? metadataRect;
        for (final backdropId in ['cover_gradient', 'artist_photo']) {
          await tester.pumpWidget(
            _buildPlayerTestApp(
              controllerFactory: _OnlineTrackPlayerController.new,
              config: AppConfigState.initial.copyWith(
                localeCode: 'en',
                playerStageId: stageId,
                playerBackdropId: backdropId,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final stage = find.byKey(ValueKey('player-stage-$stageId'));
          expect(stage, findsOneWidget);
          final metadata = find.byKey(
            ValueKey(
              stageId == 'cassette' && size.width < 1000
                  ? 'player-cassette-track-header'
                  : 'player-track-header',
            ),
          );
          expect(metadata, findsOneWidget);
          if (stageRect != null) {
            expect(tester.getRect(stage), stageRect);
            expect(tester.getRect(metadata), metadataRect);
          }
          stageRect = tester.getRect(stage);
          metadataRect = tester.getRect(metadata);
          if (stageId == 'none') {
            expect(
              find.byKey(const ValueKey('classic-album-cover')),
              findsNothing,
            );
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets(
      'no cover preserves classic stage and metadata geometry at $size',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        Rect? stageRect;
        Rect? metadataRect;
        for (final stageId in ['classic', 'none']) {
          await tester.pumpWidget(
            _buildPlayerTestApp(
              controllerFactory: _OnlineTrackPlayerController.new,
              config: AppConfigState.initial.copyWith(
                localeCode: 'en',
                playerStageId: stageId,
                playerBackdropId: AppPlayerBackdropRegistry.artistPhotoId,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final currentStage = tester.getRect(
            find.byKey(ValueKey('player-stage-$stageId')),
          );
          final currentMetadata = tester.getRect(
            find.byKey(const ValueKey('player-track-header')),
          );
          if (stageRect != null) {
            expect(currentStage, stageRect);
            expect(currentMetadata, metadataRect);
            expect(
              find.byKey(const ValueKey('classic-album-cover')),
              findsNothing,
            );
          }
          stageRect = currentStage;
          metadataRect = currentMetadata;
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets('player page displays cassette stage from config', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.cassetteId,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-backdrop-cover-gradient')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('cassette-player-stage')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-cassette-track-header')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-track-header')),
      findsNothing,
    );
    expect(find.text('在线歌曲'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('player-cassette-artist')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-quality-badge')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-speed-badge')),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey<String>('player-cassette-track-header')),
        matching: find.byKey(
          const ValueKey<String>('cassette-stage-ignore-pointer'),
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('wide cassette retains its label and shared footer metadata', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.cassetteId,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-cassette-track-header')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('player-track-header')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile landscape cassette keeps compact metadata in the label', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(700, 420));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        config: AppConfigState.initial.copyWith(
          localeCode: 'en',
          playerStageId: AppPlayerStageRegistry.cassetteId,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-track-header')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('player-cassette-track-header')),
      findsOneWidget,
    );
    expect(find.text('在线歌曲'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('player-cassette-artist')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('cassette-label-cover')),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('cassette-label-cover')))
          .width,
      greaterThan(34),
    );
    expect(
      find.byKey(const ValueKey<String>('player-quality-badge')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('player-speed-badge')),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey<String>('player-cassette-artist')),
        matching: find.byKey(const ValueKey<String>('player-artist-action')),
      ),
      findsNothing,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('player-stage-cassette')))
          .aspectRatio,
      closeTo(1.60, 0.001),
    );
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;
  });

  test('player artist photo direction follows window orientation', () {
    expect(
      resolvePlayerArtistPhotoPortraitForTest(const Size(1440, 960)),
      isFalse,
    );
    expect(
      resolvePlayerArtistPhotoPortraitForTest(const Size(700, 420)),
      isFalse,
    );
    expect(
      resolvePlayerArtistPhotoPortraitForTest(const Size(430, 1200)),
      isTrue,
    );
  });

  test('player orientation controls only support Android and iOS apps', () {
    expect(
      supportsPlayerOrientationControlsForTest(
        platform: TargetPlatform.android,
        isWeb: false,
      ),
      isTrue,
    );
    expect(
      supportsPlayerOrientationControlsForTest(
        platform: TargetPlatform.iOS,
        isWeb: false,
      ),
      isTrue,
    );
    expect(
      supportsPlayerOrientationControlsForTest(
        platform: TargetPlatform.macOS,
        isWeb: false,
      ),
      isFalse,
    );
    expect(
      supportsPlayerOrientationControlsForTest(
        platform: TargetPlatform.android,
        isWeb: true,
      ),
      isFalse,
    );
  });

  testWidgets('player page opens queue bottom sheet on wide screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(PlayerQueueSheet), findsOneWidget);
  });

  testWidgets('player main page stays fixed across target mobile viewports', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const <Size>[
      Size(320, 568),
      Size(360, 640),
      Size(430, 932),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(PageView), findsOneWidget, reason: '$size');
      expect(
        find.byKey(const ValueKey<String>('player-main-fixed-layout')),
        findsOneWidget,
        reason: '$size',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('player-mobile-primary-pane')),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
        reason: '$size',
      );
      expect(
        find.byKey(const ValueKey<String>('player-compact-lyric-preview')),
        findsOneWidget,
        reason: '$size',
      );
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('mobile lyric preview grows at enlarged system text sizes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: _OnlineTrackPlayerController.new,
        activeEngine: AppPlaybackEngine.mpv,
        lyricDocument: const LyricDocument(
          lines: [LyricLine(start: Duration.zero, text: 'I got a ring 歌词')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final preview = find.byKey(const ValueKey('player-compact-lyric-preview'));
    final status = find.byKey(const ValueKey('player-playback-status'));
    final mpv = find.byKey(const ValueKey('player-playback-mpv'));
    final stage = find.byKey(const ValueKey('player-stage-classic'));
    final more = find.byIcon(Icons.more_horiz_rounded);
    expect(tester.getSize(preview).height, 40);
    final defaultStageHeight = tester.getSize(stage).height;

    tester.platformDispatcher.textScaleFactorTestValue = 3;
    await tester.pumpAndSettle();

    expect(tester.getSize(preview).height, greaterThan(40));
    expect(tester.getSize(stage).height, lessThan(defaultStageHeight));
    expect(mpv.hitTestable(), findsOneWidget);
    expect(
      tester.getBottomLeft(status).dy,
      lessThan(tester.getTopLeft(preview).dy),
    );
    expect(
      tester.getBottomLeft(preview).dy,
      lessThan(tester.getTopLeft(more).dy),
    );
    expect(more.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(mpv);
    await tester.pumpAndSettle();
    expect(find.text('Playback info'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(mpv.hitTestable(), findsOneWidget);

    // Let the narrow metadata marquee's pause timer finish after disposal.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'tall mobile layout keeps stage and info close with space before controls',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
        ),
      );
      await tester.pump();
      await tester.pump();

      final stageRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-stage-classic')),
      );
      final headerRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-track-header')),
      );
      final lyricRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-compact-lyric-preview')),
      );
      final moreRect = tester.getRect(find.byIcon(Icons.more_horiz_rounded));

      expect(headerRect.top - stageRect.bottom, lessThanOrEqualTo(16));
      expect(moreRect.top - lyricRect.bottom, greaterThan(48));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('mobile controls stay above the bottom system safe area', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    tester.view.physicalSize = Size(
      430 * tester.view.devicePixelRatio,
      932 * tester.view.devicePixelRatio,
    );
    tester.view.padding = FakeViewPadding(
      bottom: 34 * tester.view.devicePixelRatio,
    );
    tester.view.viewPadding = FakeViewPadding(
      bottom: 34 * tester.view.devicePixelRatio,
    );
    addTearDown(() {
      tester.binding.setSurfaceSize(null);
      tester.view.resetPhysicalSize();
      tester.view.resetPadding();
      tester.view.resetViewPadding();
    });

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    final playRect = tester.getRect(find.byIcon(Icons.play_arrow_rounded));
    final playerBottom = tester.getRect(find.byType(Scaffold).first).bottom;

    expect(playerBottom - playRect.bottom, greaterThanOrEqualTo(40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('all lyric styles retain bottom controls on ordinary desktop', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final option in AppPlayerLyricsRegistry.instance.options) {
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          config: AppConfigState.initial.copyWith(
            localeCode: 'en',
            playerLyricsId: option.metadata.id,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Lyrics'));
      await tester.pumpAndSettle();
      expect(
        find.byType(FullLyricControls),
        findsOneWidget,
        reason: option.metadata.id,
      );
      expect(find.byKey(const ValueKey('lyric-play-control')), findsNothing);
      expect(
        find.byKey(const ValueKey('lyric-options-control')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull, reason: option.metadata.id);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('player desktop target viewports stay overflow free', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const <Size>[Size(1024, 768), Size(1440, 960)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(PageView), findsNothing, reason: '$size');
      expect(
        find.byKey(const ValueKey<String>('player-wide-layout')),
        findsOneWidget,
        reason: '$size',
      );
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('player uses dedicated layout at target landscape viewports', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const <Size>[
      Size(932, 430),
      Size(844, 390),
      Size(700, 420),
      Size(1100, 500),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-layout')),
        findsOneWidget,
        reason: '$size',
      );
      expect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-stage')),
        findsOneWidget,
        reason: '$size',
      );
      expect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-details')),
        findsOneWidget,
        reason: '$size',
      );
      final exitRect = tester.getRect(
        find.byKey(
          const ValueKey<String>('player-mobile-landscape-exit-button'),
        ),
      );
      final stageRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-stage')),
      );
      expect(
        exitRect.right,
        lessThanOrEqualTo(stageRect.left),
        reason: '$size',
      );
      expect(
        find.byIcon(Icons.arrow_back_ios_new_rounded),
        findsOneWidget,
        reason: '$size',
      );
      expect(
        find.byIcon(Icons.keyboard_arrow_down_rounded),
        findsNothing,
        reason: '$size',
      );
      expect(
        find.byIcon(Icons.stay_current_portrait_rounded),
        findsNothing,
        reason: '$size',
      );
      expect(find.text('在线歌曲 - 测试歌手'), findsOneWidget, reason: '$size');
      expect(
        find.byKey(const ValueKey<String>('player-quality-badge')),
        findsNothing,
        reason: '$size',
      );
      expect(
        find.byKey(const ValueKey<String>('player-speed-badge')),
        findsNothing,
        reason: '$size',
      );
      expect(find.byIcon(Icons.repeat_rounded), findsNothing, reason: '$size');
      expect(
        find.byIcon(Icons.queue_music_rounded),
        findsNothing,
        reason: '$size',
      );
      expect(
        find.byIcon(Icons.more_horiz_rounded),
        findsNothing,
        reason: '$size',
      );
      expect(
        find.byIcon(Icons.favorite_border_rounded),
        findsOneWidget,
        reason: '$size',
      );
      expect(find.byType(PageView), findsNothing, reason: '$size');
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('all player styles stay overflow free in mobile landscape', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(700, 420));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final styleId in AppPlayerStageRegistry.builtInIds) {
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          config: AppConfigState.initial.copyWith(
            localeCode: 'en',
            playerStageId: styleId,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-layout')),
        findsOneWidget,
        reason: styleId,
      );
      expect(find.byType(FullLyricControls), findsNothing);
      expect(tester.takeException(), isNull, reason: styleId);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  testWidgets(
    'artist photo preserves the selected stage and lyrics columns while keeping progress on the left',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(844, 390));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
          config: AppConfigState.initial.copyWith(
            localeCode: 'en',
            playerBackdropId: AppPlayerBackdropRegistry.artistPhotoId,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final layoutRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-layout')),
      );
      final stageRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-stage-classic')),
      );
      final detailsRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-details')),
      );
      final progressRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-progress-slider')),
      );
      final controlsRect = tester.getRect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-controls')),
      );

      expect(stageRect.right, lessThan(detailsRect.left));
      expect(stageRect.width, greaterThan(100));
      expect(progressRect.center.dx, lessThan(layoutRect.center.dx));
      expect(controlsRect.center.dx, greaterThan(layoutRect.center.dx));
      expect(tester.takeException(), isNull);
    },
  );

  for (final backdropId in [
    AppPlayerBackdropRegistry.artistPhotoId,
    AppPlayerBackdropRegistry.albumCoverId,
  ]) {
    for (final (platform, size) in [
      (TargetPlatform.android, const Size(844, 390)),
      (TargetPlatform.iOS, const Size(1024, 768)),
      (TargetPlatform.macOS, const Size(1440, 900)),
    ]) {
      testWidgets(
        '$backdropId dimmer covers the full background on $platform',
        (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(() {
            debugDefaultTargetPlatformOverride = null;
            tester.view.reset();
          });
          await tester.pumpWidget(
            _buildPlayerTestApp(
              controllerFactory: _OnlineTrackPlayerController.new,
              config: AppConfigState.initial.copyWith(
                localeCode: 'en',
                playerBackdropId: backdropId,
                lyricPhotoBrightness: .4,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final dimmer = find.byKey(const ValueKey('lyric-photo-dimmer'));
          expect(dimmer, findsOneWidget);
          expect(tester.getRect(dimmer), Offset.zero & size);
          expect(tester.widget<ColoredBox>(dimmer).color.a, closeTo(.45, .005));

          if (platform == TargetPlatform.android) {
            tester.view.physicalSize = const Size(390, 844);
            await tester.pumpAndSettle();
            expect(tester.widget<ColoredBox>(dimmer).color.a, 0);
            final pager = tester.widget<PageView>(
              find.byKey(const ValueKey<String>('player-mobile-pager')),
            );
            pager.controller!.jumpToPage(1);
            await tester.pumpAndSettle();
            expect(
              tester.widget<ColoredBox>(dimmer).color.a,
              closeTo(.45, .005),
            );
            expect(tester.getRect(dimmer), Offset.zero & const Size(390, 844));

            tester.view.physicalSize = size;
            await tester.pumpAndSettle();
            expect(tester.getRect(dimmer), Offset.zero & size);
            expect(
              tester.widget<ColoredBox>(dimmer).color.a,
              closeTo(.45, .005),
            );

            tester.view.physicalSize = const Size(390, 844);
            await tester.pumpAndSettle();
            expect(
              tester.widget<ColoredBox>(dimmer).color.a,
              closeTo(.45, .005),
            );
            expect(
              tester
                  .widget<PageView>(
                    find.byKey(const ValueKey<String>('player-mobile-pager')),
                  )
                  .controller!
                  .page,
              1,
            );
            pager.controller!.jumpToPage(0);
            await tester.pumpAndSettle();
            expect(tester.widget<ColoredBox>(dimmer).color.a, 0);
          }
          expect(tester.takeException(), isNull);
          if (platform != TargetPlatform.android) {
            await tester.tap(find.text('Cover'));
            await tester.pumpAndSettle();
            expect(dimmer, findsNothing);
            await tester.tap(find.text('Lyrics'));
            await tester.pumpAndSettle();
            expect(tester.getRect(dimmer), Offset.zero & size);
            expect(
              tester.widget<ColoredBox>(dimmer).color.a,
              closeTo(.45, .005),
            );
          }
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
  }

  testWidgets('mobile landscape respects horizontal and bottom safe areas', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    tester.view.systemGestureInsets = FakeViewPadding(
      left: 44 * tester.view.devicePixelRatio,
      right: 24 * tester.view.devicePixelRatio,
      bottom: 20 * tester.view.devicePixelRatio,
    );
    addTearDown(() {
      tester.binding.setSurfaceSize(null);
      tester.view.resetSystemGestureInsets();
    });
    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    final layoutRect = tester.getRect(
      find.byKey(const ValueKey<String>('player-mobile-landscape-layout')),
    );
    final stageRect = tester.getRect(
      find.byKey(const ValueKey<String>('player-mobile-landscape-stage')),
    );
    final playRect = tester.getRect(find.byIcon(Icons.play_arrow_rounded));

    expect(layoutRect.left, 4);
    expect(stageRect.left, greaterThanOrEqualTo(44));
    expect(layoutRect.right, lessThanOrEqualTo(844 - 24));
    expect(playRect.bottom, lessThanOrEqualTo(390 - 20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('immersive landscape keeps gestures without hidden bar gaps', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    tester.view.viewPadding = FakeViewPadding(
      left: 36 * tester.view.devicePixelRatio,
      top: 44 * tester.view.devicePixelRatio,
    );
    tester.view.systemGestureInsets = FakeViewPadding(
      left: 16 * tester.view.devicePixelRatio,
      bottom: 20 * tester.view.devicePixelRatio,
    );
    addTearDown(() {
      tester.binding.setSurfaceSize(null);
      tester.view.resetViewPadding();
      tester.view.resetSystemGestureInsets();
    });
    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    final layoutRect = tester.getRect(
      find.byKey(const ValueKey<String>('player-mobile-landscape-layout')),
    );
    final playRect = tester.getRect(find.byIcon(Icons.play_arrow_rounded));

    expect(layoutRect.left, 4);
    expect(layoutRect.top, 0);
    expect(playRect.bottom, lessThanOrEqualTo(390 - 20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('landscape round trip preserves lyric page and playback state', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late _OnlineTrackPlayerController playerController;
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () {
          playerController = _OnlineTrackPlayerController();
          return playerController;
        },
      ),
    );
    await tester.pump();
    await tester.pump();

    final pager = tester.widget<PageView>(
      find.byKey(const ValueKey<String>('player-mobile-pager')),
    );
    pager.controller!.jumpToPage(1);
    await tester.pumpAndSettle();
    final lyricState = tester.state(find.byType(PlayerLyricPage));
    final playbackBefore = playerController.snapshot;

    await tester.binding.setSurfaceSize(const Size(932, 430));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('player-mobile-landscape-layout')),
      findsOneWidget,
    );
    expect(tester.state(find.byType(PlayerLyricPage)), same(lyricState));

    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pumpAndSettle();
    final restoredPager = tester.widget<PageView>(
      find.byKey(const ValueKey<String>('player-mobile-pager')),
    );
    expect(restoredPager.controller!.page, closeTo(1, 0.001));
    expect(tester.state(find.byType(PlayerLyricPage)), same(lyricState));
    expect(
      playerController.snapshot.currentTrack,
      same(playbackBefore.currentTrack),
    );
    expect(playerController.snapshot.isPlaying, playbackBefore.isPlaying);
    expect(playerController.snapshot.position, playbackBefore.position);
    expect(playerController.snapshot.queue, same(playbackBefore.queue));
  });

  testWidgets('mobile landscape actions request and release orientations', (
    tester,
  ) async {
    final orientationRequests = <List<String>>[];
    final systemUiRequests = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            orientationRequests.add(List<String>.from(call.arguments as List));
          }
          if (call.method == 'SystemChrome.setEnabledSystemUIMode' ||
              call.method == 'SystemChrome.setEnabledSystemUIOverlays') {
            systemUiRequests.add(call);
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      debugDefaultTargetPlatformOverride = null;
      tester.binding.setSurfaceSize(null);
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();
    expect(find.text('Landscape Mode'), findsOneWidget);
    await _scrollPlayerMoreSheetTo(tester, 'Landscape Mode');
    await tester.tap(find.text('Landscape Mode'));
    await tester.pumpAndSettle();
    expect(orientationRequests.last, <String>[
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);

    await tester.binding.setSurfaceSize(const Size(932, 430));
    await tester.pumpAndSettle();
    expect(systemUiRequests.last.method, 'SystemChrome.setEnabledSystemUIMode');
    expect(systemUiRequests.last.arguments, 'SystemUiMode.immersiveSticky');
    final systemUiRequestCountBeforeExit = systemUiRequests.length;
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pump();
    expect(orientationRequests.last, <String>[
      'DeviceOrientation.portraitUp',
      'DeviceOrientation.portraitDown',
    ]);
    expect(systemUiRequests, hasLength(systemUiRequestCountBeforeExit));

    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pumpAndSettle();
    expect(
      systemUiRequests.last.method,
      'SystemChrome.setEnabledSystemUIOverlays',
    );
    expect(systemUiRequests.last.arguments, <String>[
      'SystemUiOverlay.top',
      'SystemUiOverlay.bottom',
    ]);

    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();
    await _scrollPlayerMoreSheetTo(tester, 'Landscape Mode');
    await tester.tap(find.text('Landscape Mode'));
    await tester.pumpAndSettle();
    expect(orientationRequests.last, <String>[
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(orientationRequests.last, isEmpty);
    expect(
      systemUiRequests.last.method,
      'SystemChrome.setEnabledSystemUIOverlays',
    );
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('automatic rotation enters and leaves immersive system UI', (
    tester,
  ) async {
    final systemUiRequests = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode' ||
              call.method == 'SystemChrome.setEnabledSystemUIOverlays') {
            systemUiRequests.add(call);
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      debugDefaultTargetPlatformOverride = null;
      tester.binding.setSurfaceSize(null);
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();

    await tester.binding.setSurfaceSize(const Size(932, 430));
    await tester.pump();
    await tester.pump();
    expect(systemUiRequests.last.method, 'SystemChrome.setEnabledSystemUIMode');
    expect(systemUiRequests.last.arguments, 'SystemUiMode.immersiveSticky');

    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pump();
    await tester.pump();
    expect(
      systemUiRequests.last.method,
      'SystemChrome.setEnabledSystemUIOverlays',
    );
    expect(systemUiRequests.last.arguments, <String>[
      'SystemUiOverlay.top',
      'SystemUiOverlay.bottom',
    ]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('system back exits mobile landscape before closing player', (
    tester,
  ) async {
    final orientationRequests = <List<String>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            orientationRequests.add(List<String>.from(call.arguments as List));
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      debugDefaultTargetPlatformOverride = null;
      tester.binding.setSurfaceSize(null);
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.binding.setSurfaceSize(const Size(932, 430));
    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(find.byType(PlayerPage), findsOneWidget);
    expect(orientationRequests.last, <String>[
      'DeviceOrientation.portraitUp',
      'DeviceOrientation.portraitDown',
    ]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('desktop platform hides landscape mode action', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.binding.setSurfaceSize(null);
    });
    await tester.binding.setSurfaceSize(const Size(430, 932));
    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('player-more-button')));
    await tester.pumpAndSettle();

    expect(find.text('Landscape Mode'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  for (final platform in <TargetPlatform>[
    TargetPlatform.macOS,
    TargetPlatform.windows,
    TargetPlatform.linux,
  ]) {
    testWidgets('$platform never uses mobile landscape layout when resized', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.binding.setSurfaceSize(null);
      });
      await tester.binding.setSurfaceSize(const Size(430, 932));
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: _OnlineTrackPlayerController.new,
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.binding.setSurfaceSize(const Size(932, 430));
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('player-mobile-landscape-layout')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('player-mobile-primary-pane')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('player page opens queue bottom sheet on narrow screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('player-queue-desktop-panel')),
      findsNothing,
    );
  });

  testWidgets('player page hides queue entry in radio mode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _RadioTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byIcon(Icons.queue_music_rounded), findsNothing);
  });

  testWidgets('player page hides play mode toggle in radio mode', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _RadioTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byIcon(Icons.repeat_rounded), findsNothing);
  });

  testWidgets('player page shows radio icon in radio mode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _RadioTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byIcon(Icons.radio_rounded), findsOneWidget);
  });

  testWidgets('player page uses light status bar style while visible', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _buildPlayerTestApp(controllerFactory: _OnlineTrackPlayerController.new),
    );
    await tester.pump();
    await tester.pump();

    final overlayRegion = tester
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byWidgetPredicate(
            (widget) => widget is AnnotatedRegion<SystemUiOverlayStyle>,
          ),
        )
        .last;
    final overlayStyle = overlayRegion.value;

    expect(overlayStyle.statusBarIconBrightness, Brightness.light);
    expect(overlayStyle.statusBarBrightness, Brightness.dark);
    expect(overlayStyle.statusBarColor, Colors.transparent);
  });

  testWidgets('完整播放器快速三次下一曲立即显示 B C D 且正式索引保持 A', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late _TransitionPlayerController controller;

    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () {
          controller = _TransitionPlayerController();
          return controller;
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    final initialHeaderSize = tester.getSize(
      find.byKey(const ValueKey<String>('player-track-header')),
    );

    await tester.tap(find.byIcon(Icons.skip_next_rounded));
    await tester.pump();
    expect(_visiblePlayerTitle(tester), 'Track B');

    await tester.tap(find.byIcon(Icons.skip_next_rounded));
    await tester.pump();
    expect(_visiblePlayerTitle(tester), 'Track C');

    await tester.tap(find.byIcon(Icons.skip_next_rounded));
    await tester.pump();
    expect(_visiblePlayerTitle(tester), 'Track D');
    expect(controller.nextCalls, 3);
    expect(controller.snapshot.currentIndex, 0);
    expect(controller.snapshot.currentTrack?.id, 'track-a');
    expect(controller.snapshot.displayTrack?.id, 'track-d');
    expect(
      find.byKey(const ValueKey<String>('player-track-preparing-indicator')),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey<String>('player-track-header'))),
      initialHeaderSize,
    );

    controller.commitRequestedTrack();
    await tester.pump();
    expect(_visiblePlayerTitle(tester), 'Track D');
    expect(controller.snapshot.currentIndex, 3);
    expect(controller.snapshot.isTrackTransitioning, isFalse);
    expect(
      find.byKey(const ValueKey<String>('player-track-preparing-indicator')),
      findsNothing,
    );
  });

  testWidgets('过渡期仅上一下一和队列保持可用', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late _TransitionPlayerController controller;
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () {
          controller = _TransitionPlayerController();
          return controller;
        },
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.skip_next_rounded));
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('player-control-preparing-indicator')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Slider>(
            find.byKey(const ValueKey<String>('player-progress-slider')),
          )
          .onChanged,
      isNull,
    );
    expect(
      tester
          .widget<InkWell>(
            find.byKey(const ValueKey<String>('player-compact-lyric-tap')),
          )
          .onTap,
      isNull,
    );
    expect(_iconButton(tester, Icons.repeat_rounded).onPressed, isNull);
    expect(_iconButton(tester, Icons.queue_music_rounded).onPressed, isNotNull);
    expect(_iconButton(tester, Icons.skip_next_rounded).onPressed, isNotNull);
    expect(
      _iconButton(tester, Icons.skip_previous_rounded).onPressed,
      isNotNull,
    );
    expect(_inkResponse(tester, Icons.more_horiz_rounded).onTap, isNull);
    expect(_inkResponse(tester, Icons.favorite_border_rounded).onTap, isNull);
    expect(
      find.byKey(const ValueKey<String>('player-artist-action')),
      findsNothing,
    );

    await tester.tap(find.byIcon(Icons.skip_next_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.skip_previous_rounded));
    await tester.pump();
    expect(controller.nextCalls, 2);
    expect(controller.previousCalls, 1);
    expect(_visiblePlayerTitle(tester), 'Track B');
  });

  testWidgets('未知目标保留当前标题，准确目标到达后更新，失败时回退', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late _TransitionPlayerController controller;
    await tester.pumpWidget(
      _buildPlayerTestApp(
        controllerFactory: () {
          controller = _TransitionPlayerController();
          return controller;
        },
      ),
    );
    await tester.pump();
    await tester.pump();

    controller.showUnknownTarget();
    await tester.pump();
    expect(_visiblePlayerTitle(tester), 'Track A');
    expect(controller.snapshot.isTrackTransitioning, isTrue);

    controller.showTarget(2);
    await tester.pump();
    expect(_visiblePlayerTitle(tester), 'Track C');
    expect(
      tester.widget<PlayerStyleStage>(find.byType(PlayerStyleStage)).track?.id,
      'track-c',
    );

    controller.failRequestedTrack();
    await tester.pump();
    expect(_visiblePlayerTitle(tester), 'Track A');
    expect(
      tester.widget<PlayerStyleStage>(find.byType(PlayerStyleStage)).track?.id,
      'track-a',
    );
  });

  testWidgets('经典流体和磁带样式都立即接收目标歌曲', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final styleId in const <String>[
      AppPlayerStageRegistry.classicId,
      AppPlayerStageRegistry.cassetteId,
    ]) {
      late _TransitionPlayerController controller;
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: () {
            controller = _TransitionPlayerController();
            return controller;
          },
          config: AppConfigState.initial.copyWith(
            localeCode: 'en',
            playerStageId: styleId,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      controller.showTarget(2);
      await tester.pump();
      final stage = tester.widget<PlayerStyleStage>(
        find.byType(PlayerStyleStage),
      );
      expect(stage.track?.id, 'track-c', reason: styleId);
      if (styleId == AppPlayerStageRegistry.cassetteId) {
        expect(find.text('Track C'), findsWidgets);
      }
      expect(tester.takeException(), isNull, reason: styleId);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  testWidgets('过渡状态在手机和桌面布局均不溢出', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const <Size>[Size(320, 568), Size(1440, 960)]) {
      await tester.binding.setSurfaceSize(size);
      late _TransitionPlayerController controller;
      await tester.pumpWidget(
        _buildPlayerTestApp(
          controllerFactory: () {
            controller = _TransitionPlayerController();
            return controller;
          },
        ),
      );
      await tester.pump();
      await tester.pump();
      controller.showTarget(3);
      await tester.pump();

      expect(_visiblePlayerTitle(tester), 'Track D', reason: '$size');
      expect(
        find.byKey(
          const ValueKey<String>('player-control-preparing-indicator'),
        ),
        findsOneWidget,
        reason: '$size',
      );
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });
}

String _visiblePlayerTitle(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(const ValueKey<String>('player-track-title')))
      .data!;
}

IconButton _iconButton(WidgetTester tester, IconData icon) {
  return tester.widget<IconButton>(
    find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton)),
  );
}

InkResponse _inkResponse(WidgetTester tester, IconData icon) {
  return tester.widget<InkResponse>(
    find.ancestor(of: find.byIcon(icon), matching: find.byType(InkResponse)),
  );
}

PartitaLyricPainter _partitaPainter(WidgetTester tester) {
  return tester
          .widget<CustomPaint>(
            find.byKey(const ValueKey<String>('partita-lyric-painter')),
          )
          .painter!
      as PartitaLyricPainter;
}

CadenzaLyricPainter _cadenzaPainter(WidgetTester tester) {
  return tester
          .widget<CustomPaint>(
            find.byKey(const ValueKey<String>('cadenza-lyric-painter')),
          )
          .painter!
      as CadenzaLyricPainter;
}

TiltLyricPainter _tiltPainter(WidgetTester tester) {
  return tester
          .widget<CustomPaint>(
            find.byKey(const ValueKey<String>('tilt-lyric-painter')),
          )
          .painter!
      as TiltLyricPainter;
}

Future<void> _saveInterfacePreview(
  WidgetTester tester,
  Key capture,
  String name,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(capture),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('/tmp/he-player-interface-previews/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      expect(await file.length(), greaterThan(1024));
    } finally {
      image.dispose();
    }
  });
}

Widget _buildPlayerTestApp({
  required PlayerController Function() controllerFactory,
  String platformName = 'QQ 音乐',
  BigInt? featureSupportFlag,
  AppConfigState? config,
  ThemeData? theme,
  LyricDocument? lyricDocument,
  ScreenWakeLockPort? screenWakeLockPort,
  AudioSpectrumPort? spectrumPort,
  RealtimeSpectrumController? spectrumController,
  AppPlaybackEngine? activeEngine,
  VoidCallback? onPlayerPageBuild,
  Stream<SleepTimerState>? sleepTimerStates,
  Stream<DateTime>? sleepTimerTimes,
  CacheSurfaceFixture? cache,
  GoRouter? router,
}) {
  return ProviderScope(
    overrides: [
      if (cache != null)
        audioCacheRuntimeProvider.overrideWithValue(cache.runtime),
      appConfigProvider.overrideWith(
        () => _TestAppConfigController(
          config ?? AppConfigState.initial.copyWith(localeCode: 'en'),
        ),
      ),
      playerControllerProvider.overrideWith(controllerFactory),
      if (activeEngine != null || spectrumController != null)
        activePlaybackEngineProvider.overrideWithValue(
          activeEngine ?? AppPlaybackEngine.mpv,
        ),
      if (lyricDocument != null)
        currentLyricDocumentProvider.overrideWithValue(
          AsyncData<LyricDocument>(lyricDocument),
        ),
      if (lyricDocument != null)
        lyricPositionProvider.overrideWith(
          (ref) => ref.watch(_playerTestLyricPositionProvider),
        ),
      if (screenWakeLockPort != null)
        screenWakeLockPortProvider.overrideWithValue(screenWakeLockPort),
      audioSpectrumPortProvider.overrideWithValue(
        spectrumPort ?? const _NoopSpectrumPort(),
      ),
      sleepTimerAudioPortProvider.overrideWithValue(
        const _NoopSleepTimerAudioPort(),
      ),
      if (sleepTimerStates != null)
        sleepTimerStateProvider.overrideWith((ref) => sleepTimerStates),
      if (sleepTimerTimes != null)
        sleepTimerNowProvider.overrideWith((ref) => sleepTimerTimes),
      if (spectrumController != null)
        realtimeSpectrumControllerProvider.overrideWith(
          () => spectrumController,
        ),
      artistPhotoCacheProvider.overrideWith(_EmptyArtistPhotoCache.new),
      onlinePlatformsProvider.overrideWith(
        () => _TestOnlinePlatformsController(
          platformName: platformName,
          featureSupportFlag:
              featureSupportFlag ??
              (PlatformFeatureSupportFlag.getAlbumInfo |
                  PlatformFeatureSupportFlag.getSingerInfo |
                  PlatformFeatureSupportFlag.getCommentList |
                  PlatformFeatureSupportFlag.getSongDetail),
        ),
      ),
    ],
    child: router != null
        ? MaterialApp.router(routerConfig: router)
        : MaterialApp(
            debugShowCheckedModeBanner: theme == null,
            theme: theme,
            navigatorObservers: <NavigatorObserver>[appPageRouteObserver],
            home: AppPlayerStyleBoundary(
              child: theme == null
                  ? PlayerPage(debugOnBuild: onPlayerPageBuild)
                  : Builder(
                      builder: (context) => Theme(
                        data: Theme.of(
                          context,
                        ).copyWith(textTheme: theme.textTheme),
                        child: PlayerPage(debugOnBuild: onPlayerPageBuild),
                      ),
                    ),
            ),
          ),
  );
}

Future<void> _scrollPlayerMoreSheetTo(WidgetTester tester, String label) async {
  final parent = find.byKey(const ValueKey('song-actions-sheet-list'));
  await tester.scrollUntilVisible(
    find.text(label),
    120,
    scrollable: find
        .descendant(of: parent, matching: find.byType(Scrollable))
        .last,
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollSleepTimerSheetTo(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(
    find.text(label),
    120,
    scrollable: find.descendant(
      of: find.byKey(const ValueKey<String>('player-sleep-timer-sheet-list')),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
}

class _EmptyArtistPhotoCache extends ArtistPhotoCache {
  @override
  Future<List<String>> fetchPhotos({
    required String platform,
    List<String> ids = const <String>[],
    List<String> names = const <String>[],
    bool isPortrait = false,
  }) async {
    return const <String>[];
  }
}

class _TestAppConfigController extends AppConfigController {
  _TestAppConfigController(this.config);

  final AppConfigState config;

  @override
  AppConfigState build() {
    return config;
  }

  @override
  void setShowContentBackground(bool value) {
    state = state.copyWith(showContentBackground: value);
  }

  @override
  void setPlayerStageId(String stageId) {
    state = state.copyWith(
      playerStageId: AppPlayerStageRegistry.instance.normalizeId(stageId),
    );
  }

  @override
  void setPlayerBackdropId(String backdropId) {
    state = state.copyWith(
      playerBackdropId: AppPlayerBackdropRegistry.instance.normalizeId(
        backdropId,
      ),
    );
  }

  @override
  void setPlayerLyricsId(String lyricsId) {
    state = state.copyWith(
      playerLyricsId: AppPlayerLyricsRegistry.instance.normalizeId(lyricsId),
    );
  }
}

class _PlayerTestLyricPositionController extends Notifier<Duration> {
  @override
  Duration build() => _monetFixturePosition;

  void update(Duration position) {
    state = position;
  }
}

class _OnlineTrackPlayerController extends PlayerController {
  PlayerPlaybackState get snapshot => state;

  void setPlaybackActivity({required bool isPlaying, required bool isLoading}) {
    state = state.copyWith(isPlaying: isPlaying, isLoading: isLoading);
  }

  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(<PlayerTrack>[
      PlayerTrack(
        id: 'song-1',
        title: '在线歌曲',
        links: <LinkInfo>[
          LinkInfo(
            name: 'SQ',
            quality: 500,
            format: 'mp3',
            size: '3145728',
            url: 'https://example.com/sq.mp3',
          ),
          LinkInfo(
            name: 'HQ',
            quality: 800,
            format: 'flac',
            size: '10485760',
            url: 'https://example.com/hq.flac',
          ),
        ],
        artist: '测试歌手',
        album: '测试专辑',
        albumId: 'album-1',
        artists: <SongInfoArtistInfo>[
          SongInfoArtistInfo(id: 'artist-1', name: '测试歌手'),
        ],
        platform: 'qq',
      ),
    ]).copyWith(
      currentAvailableQualities: const <PlayerQualityOption>[
        PlayerQualityOption(
          name: 'HQ',
          quality: 800,
          format: 'flac',
          url: 'https://example.com/hq.flac',
        ),
        PlayerQualityOption(
          name: 'SQ',
          quality: 500,
          format: 'mp3',
          url: 'https://example.com/sq.mp3',
        ),
      ],
      currentSelectedQualityName: 'HQ',
    );
  }

  @override
  Future<void> initialize() async {}
}

class _MultiArtistPlayerController extends _OnlineTrackPlayerController {
  _MultiArtistPlayerController(this.count);

  final int count;

  @override
  PlayerPlaybackState build() {
    final initial = super.build();
    return initial.copyWith(
      queue: [
        initial.queue.first.copyWith(
          artists: [
            for (var i = 0; i < count; i++)
              SongInfoArtistInfo(id: 'artist-$i', name: 'Artist $i'),
          ],
        ),
      ],
    );
  }
}

class _WidePreviewPlayerController extends _OnlineTrackPlayerController {
  _WidePreviewPlayerController(this.artwork);

  final Uint8List artwork;

  @override
  PlayerPlaybackState build() {
    final initial = super.build();
    return initial.copyWith(
      queue: [
        initial.queue.first.copyWith(
          title: 'City Echoes',
          artist: 'HE Music',
          album: 'City Echoes',
          artworkBytes: artwork,
        ),
      ],
      position: _monetFixturePosition,
      duration: const Duration(minutes: 4, seconds: 10),
    );
  }
}

class _WidePlaybackTestController extends _OnlineTrackPlayerController {
  void advance(Duration position) {
    state = state.copyWith(
      position: position,
      duration: const Duration(minutes: 4),
    );
  }

  @override
  Future<void> setVolume(double value) async {
    state = state.copyWith(volume: value);
  }
}

class _EmptyTrackPlayerController extends _SheetControlsPlayerController {
  @override
  PlayerPlaybackState build() =>
      PlayerPlaybackState.initial(const <PlayerTrack>[]);
}

class _SheetControlsPlayerController extends _OnlineTrackPlayerController {
  double? lastSpeed;
  double? lastVolume;

  @override
  Future<void> setSpeed(double value) async => lastSpeed = value;

  @override
  Future<void> setVolume(double value) async => lastVolume = value;
}

class _NavigationTrackPlayerController extends _OnlineTrackPlayerController {
  @override
  PlayerPlaybackState build() {
    final initial = super.build();
    return initial.copyWith(
      queue: [for (final track in initial.queue) track.copyWith(mvId: 'mv-1')],
    );
  }
}

class _WakeLockPlayerController extends _OnlineTrackPlayerController {
  @override
  PlayerPlaybackState build() {
    return super.build().copyWith(isPlaybackSessionActive: true);
  }

  void setPlaybackSessionActive(bool active) {
    state = state.copyWith(isPlaybackSessionActive: active);
  }
}

class _SpectrumPlayerController extends _OnlineTrackPlayerController {
  @override
  PlayerPlaybackState build() {
    return super.build().copyWith(isPlaying: true);
  }
}

class _RecordingRealtimeSpectrumController extends RealtimeSpectrumController {
  final List<bool> visibility = <bool>[];
  bool? _lastVisible;

  @override
  RealtimeSpectrumState build() => RealtimeSpectrumState.initial();

  @override
  void setConsumerVisible(bool visible) {
    if (_lastVisible == visible) {
      return;
    }
    _lastVisible = visible;
    visibility.add(visible);
  }
}

class _NoopSpectrumPort implements AudioSpectrumPort {
  const _NoopSpectrumPort();

  @override
  Stream<AudioSpectrumFrame> get spectrumFrameStream =>
      const Stream<AudioSpectrumFrame>.empty();

  @override
  Future<void> startSpectrumCapture() async {}

  @override
  Future<void> stopSpectrumCapture() async {}
}

class _NoopSleepTimerAudioPort implements SleepTimerAudioPort {
  const _NoopSleepTimerAudioPort();

  @override
  SleepTimerState get currentSleepTimerState => SleepTimerState.inactive;

  @override
  Stream<SleepTimerState> get sleepTimerStateStream =>
      const Stream<SleepTimerState>.empty();

  @override
  Future<void> setSleepTimer(
    Duration duration, {
    required bool stopAfterCurrent,
  }) async {}

  @override
  Future<void> cancelSleepTimer() async {}
}

class _RecordingScreenWakeLockPort implements ScreenWakeLockPort {
  _RecordingScreenWakeLockPort({
    this.failuresRemaining = 0,
    this.onCall,
    this.nextCompletion,
  });

  final List<bool> calls = <bool>[];
  final void Function(bool enabled)? onCall;
  int failuresRemaining;
  Completer<void>? nextCompletion;

  @override
  Future<void> setEnabled(bool enabled) async {
    calls.add(enabled);
    onCall?.call(enabled);
    if (failuresRemaining > 0) {
      failuresRemaining -= 1;
      throw StateError('wake lock failed');
    }
    final completion = nextCompletion;
    nextCompletion = null;
    await completion?.future;
  }
}

class _WakeOwnershipProbe extends StatefulWidget {
  const _WakeOwnershipProbe({required this.events});

  final List<String> events;

  @override
  State<_WakeOwnershipProbe> createState() => _WakeOwnershipProbeState();
}

class _WakeOwnershipProbeState extends State<_WakeOwnershipProbe> {
  @override
  void initState() {
    super.initState();
    widget.events.add('video:true');
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: SizedBox.expand());
  }
}

class _LocalTrackPlayerController extends PlayerController {
  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(const <PlayerTrack>[
      PlayerTrack(
        id: 'local-song-1',
        title: '本地歌曲',
        artist: '本地歌手',
        album: '本地专辑',
        platform: 'local',
        format: 'MP3',
        bitrate: 320,
        sampleRate: 44100,
      ),
    ]);
  }

  @override
  Future<void> initialize() async {}
}

class _RadioTrackPlayerController extends PlayerController {
  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(const <PlayerTrack>[
      PlayerTrack(
        id: 'radio-song-1',
        title: '电台歌曲',
        artist: '电台歌手',
        album: '电台专辑',
        platform: 'qq',
      ),
    ]).copyWith(
      playMode: PlayerPlayMode.sequence,
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );
  }

  @override
  Future<void> initialize() async {}
}

class _TransitionPlayerController extends PlayerController {
  int nextCalls = 0;
  int previousCalls = 0;
  int _transitionId = 100;

  PlayerPlaybackState get snapshot => state;

  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(_transitionTracks);
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<void> playNext() async {
    nextCalls += 1;
    final sourceIndex = state.requestedTrackIndex ?? state.currentIndex;
    showTarget((sourceIndex + 1) % state.queue.length);
  }

  @override
  Future<void> playPrevious() async {
    previousCalls += 1;
    final sourceIndex = state.requestedTrackIndex ?? state.currentIndex;
    showTarget((sourceIndex - 1 + state.queue.length) % state.queue.length);
  }

  void showUnknownTarget() {
    state = state.copyWith(
      requestedTransitionId: ++_transitionId,
      clearRequestedTrackIndex: true,
    );
  }

  void showTarget(int index) {
    state = state.copyWith(
      requestedTrackIndex: index,
      requestedTransitionId: ++_transitionId,
    );
  }

  void commitRequestedTrack() {
    final targetIndex = state.requestedTrackIndex;
    if (targetIndex == null) return;
    state = state.copyWith(
      currentIndex: targetIndex,
      clearRequestedTrackIndex: true,
      clearRequestedTransitionId: true,
    );
  }

  void failRequestedTrack() {
    state = state.copyWith(
      clearRequestedTrackIndex: true,
      clearRequestedTransitionId: true,
    );
  }
}

const List<PlayerTrack> _transitionTracks = <PlayerTrack>[
  PlayerTrack(
    id: 'track-a',
    title: 'Track A',
    artist: 'Artist A',
    platform: 'qq',
  ),
  PlayerTrack(
    id: 'track-b',
    title: 'Track B',
    artist: 'Artist B',
    platform: 'qq',
  ),
  PlayerTrack(
    id: 'track-c',
    title: 'Track C',
    artist: 'Artist C',
    platform: 'qq',
  ),
  PlayerTrack(
    id: 'track-d',
    title: 'Track D',
    artist: 'Artist D',
    platform: 'qq',
  ),
];

class _TestOnlinePlatformsController extends OnlinePlatformsController {
  _TestOnlinePlatformsController({
    required this.featureSupportFlag,
    this.platformName = 'QQ 音乐',
  });

  final BigInt featureSupportFlag;
  final String platformName;

  @override
  Future<List<OnlinePlatform>> build() async {
    return <OnlinePlatform>[
      OnlinePlatform(
        id: 'qq',
        name: platformName,
        shortName: 'QQ',
        status: 1,
        featureSupportFlag: featureSupportFlag,
        qualities: const <String, String>{
          'SQ': 'Standard Quality',
          'HQ': 'High Quality',
        },
      ),
    ];
  }
}
