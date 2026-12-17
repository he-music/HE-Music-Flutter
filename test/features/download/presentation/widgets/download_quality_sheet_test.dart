import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_models.dart';
import 'package:he_music_flutter/app/theme/player/app_player_style_theme.dart';
import 'package:he_music_flutter/features/download/presentation/widgets/download_quality_sheet.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_quality_option.dart';
import 'package:he_music_flutter/shared/constants/layout_tokens.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';

void main() {
  for (final playerContext in [false, true]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'Cupertino download choices select and close with player=$playerContext brightness=$brightness',
        (tester) async {
          PlayerQualityOption? selected;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [appConfigProvider.overrideWith(_Config.new)],
              child: MaterialApp(
                theme: ThemeData(
                  brightness: brightness,
                  extensions: [
                    const AppUiTheme(style: AppUiStyle.cupertino),
                    if (playerContext)
                      AppPlayerStyleTheme(
                        systemOverlayStyle: SystemUiOverlayStyle.light,
                        sheetBrightness: brightness,
                      ),
                  ],
                ),
                home: Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      child: const Text('Open'),
                      onPressed: () async {
                        selected = await showDownloadQualitySheet(
                          context: context,
                          selectedQualityName: 'HQ',
                          qualities: const [
                            PlayerQualityOption(
                              name: 'HQ',
                              quality: 320,
                              format: 'mp3',
                              url: '',
                              description: 'High quality',
                            ),
                            PlayerQualityOption(
                              name: 'FLAC',
                              quality: 999,
                              format: 'flac',
                              url: '',
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          expect(find.byType(CupertinoListSection), findsOneWidget);
          expect(find.byIcon(CupertinoIcons.check_mark), findsOneWidget);
          expect(find.byIcon(Icons.graphic_eq_rounded), findsNothing);
          expect(
            Theme.of(
              tester.element(find.byType(CupertinoListSection)),
            ).brightness,
            brightness,
          );
          await tester.tap(find.byTooltip('Close'));
          await tester.pumpAndSettle();
          expect(selected, isNull);
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('FLAC'));
          await tester.pumpAndSettle();
          expect(selected?.name, 'FLAC');
          expect(find.byType(CupertinoListSection), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  test(
    'build download quality options reverses quality choices and deduplicates',
    () {
      final qualities = buildDownloadQualityOptions(
        links: const <LinkInfo>[
          LinkInfo(
            quality: 999,
            format: 'flac',
            size: '123456789',
            url: 'https://example.com/song.flac',
            name: 'FLAC',
          ),
          LinkInfo(
            quality: 320,
            format: 'mp3',
            size: '12345678',
            url: 'https://example.com/song.mp3',
            name: '320MP3',
          ),
          LinkInfo(
            quality: 320,
            format: 'mp3',
            size: '12345678',
            url: 'https://example.com/song-dup.mp3',
            name: '320MP3',
          ),
          LinkInfo(
            quality: 128,
            format: 'mp3',
            size: '0',
            url: '',
            name: '128MP3',
          ),
        ],
        qualityDescriptions: const <String, String>{
          'FLAC': '无损音质',
          '320MP3': '高码率',
        },
      );

      expect(qualities, hasLength(3));
      expect(qualities.first.name, '128MP3');
      expect(qualities.first.url, isEmpty);
      expect(qualities[1].name, '320MP3');
      expect(qualities.last.name, 'FLAC');
      expect(qualities.last.description, '无损音质');
    },
  );

  testWidgets(
    'download quality sheet renders qualities and returns selection',
    (tester) async {
      PlayerQualityOption? selected;
      const qualities = <PlayerQualityOption>[
        PlayerQualityOption(
          name: 'FLAC',
          quality: 999,
          format: 'flac',
          url: 'https://example.com/song.flac',
          description: '无损音质',
          sizeBytes: 123456789,
        ),
        PlayerQualityOption(
          name: '320MP3',
          quality: 320,
          format: 'mp3',
          url: 'https://example.com/song.mp3',
          sizeBytes: 12345678,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: FilledButton(
                  onPressed: () async {
                    selected = await showDownloadQualitySheet(
                      context: context,
                      qualities: qualities,
                      selectedQualityName: 'FLAC',
                    );
                  },
                  child: const Text('Open'),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Download Quality'), findsOneWidget);
      expect(find.text('FLAC · 无损音质'), findsOneWidget);
      expect(find.text('320MP3'), findsOneWidget);
      expect(find.text('flac · 118 MB'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      await tester.tap(find.text('320MP3'));
      await tester.pumpAndSettle();

      expect(selected?.name, '320MP3');
    },
  );

  testWidgets('download quality sheet uses root navigator', (tester) async {
    final rootObserver = _BottomSheetRouteObserver();
    final branchObserver = _BottomSheetRouteObserver();

    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: <NavigatorObserver>[rootObserver],
        home: Navigator(
          observers: <NavigatorObserver>[branchObserver],
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => showDownloadQualitySheet(
                  context: context,
                  qualities: const <PlayerQualityOption>[
                    PlayerQualityOption(
                      name: 'FLAC',
                      quality: 999,
                      format: 'flac',
                      url: 'https://example.com/song.flac',
                    ),
                  ],
                ),
                child: const Text('Open nested'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open nested'));
    await tester.pumpAndSettle();

    expect(rootObserver.bottomSheetPushCount, 1);
    expect(branchObserver.bottomSheetPushCount, 0);
  });

  testWidgets('download quality sheet uses action sheet height cap', (
    tester,
  ) async {
    const surfaceSize = Size(375, 520);
    await tester.binding.setSurfaceSize(surfaceSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final qualities = List<PlayerQualityOption>.generate(
      14,
      (index) => PlayerQualityOption(
        name: 'Q$index',
        quality: index,
        format: 'mp3',
        url: 'https://example.com/q$index.mp3',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => showDownloadQualitySheet(
                context: context,
                qualities: qualities,
              ),
              child: const Text('Open tall'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open tall'));
    await tester.pumpAndSettle();

    final listFinder = find.byKey(
      const ValueKey<String>('download-quality-sheet-list'),
    );
    final mediaHeight = MediaQuery.sizeOf(tester.element(listFinder)).height;
    expect(
      tester.getSize(find.byType(BottomSheet)).height,
      closeTo(mediaHeight * LayoutTokens.actionSheetMaxHeightFactor, 0.1),
    );
    expect(
      tester.getSize(listFinder).height,
      lessThan(mediaHeight * LayoutTokens.actionSheetMaxHeightFactor),
    );
    await tester.scrollUntilVisible(
      find.text('Q13'),
      160,
      scrollable: find.descendant(
        of: listFinder,
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Q13').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('download quality sheet follows player sheet brightness', (
    tester,
  ) async {
    final cases = <({Brightness brightness, AppPlayerSheetStyle sheet})>[
      (brightness: Brightness.light, sheet: AppPlayerSheetStyle.light),
      (brightness: Brightness.dark, sheet: AppPlayerSheetStyle.dark),
    ];
    const qualities = <PlayerQualityOption>[
      PlayerQualityOption(
        name: 'FLAC',
        quality: 999,
        format: 'flac',
        url: 'https://example.com/song.flac',
        description: '无损音质',
        sizeBytes: 123456789,
      ),
    ];

    for (final testCase in cases) {
      PlayerQualityOption? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppPlayerStyleTheme(
            appPlayerForegroundColors,
            appPlayerSystemOverlayStyle,
            sheetBrightness: testCase.brightness,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () async {
                  selected = await showDownloadQualitySheet(
                    context: context,
                    qualities: qualities,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(
        _renderedTextColor(tester, 'Download Quality'),
        testCase.sheet.foregroundColor,
      );
      expect(
        _renderedTextColor(tester, 'FLAC · 无损音质'),
        testCase.sheet.foregroundColor,
      );

      await tester.tap(find.text('FLAC'));
      await tester.pumpAndSettle();
      expect(selected, qualities.single);
    }
  });
}

Color? _renderedTextColor(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  return paragraph.text.style?.color;
}

class _Config extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial;
}

class _BottomSheetRouteObserver extends NavigatorObserver {
  int bottomSheetPushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (route is ModalBottomSheetRoute<dynamic>) {
      bottomSheetPushCount += 1;
    }
  }
}
