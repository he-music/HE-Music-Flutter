import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/router/app_router.dart';
import 'package:he_music_flutter/app/router/app_routes.dart';
import 'package:he_music_flutter/app/theme/app_theme.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_registry.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_background.dart';
import 'package:he_music_flutter/features/my/domain/entities/my_favorite_item.dart';
import 'package:he_music_flutter/features/my/domain/entities/my_favorite_type.dart';
import 'package:he_music_flutter/features/my/presentation/pages/library_page.dart';
import 'package:he_music_flutter/features/my/presentation/providers/my_playlist_shelf_providers.dart';
import 'package:he_music_flutter/features/my/presentation/pages/my_page.dart';
import 'package:he_music_flutter/features/my/presentation/controllers/my_overview_controller.dart';
import 'package:he_music_flutter/features/my/presentation/providers/my_overview_providers.dart';
import 'package:he_music_flutter/features/my/domain/entities/my_overview_state.dart';
import 'package:he_music_flutter/features/my/domain/entities/my_overview.dart';
import 'package:he_music_flutter/features/my/domain/entities/my_profile.dart';
import 'package:he_music_flutter/features/my/domain/entities/my_summary.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/features/player/presentation/widgets/mini_player_bar.dart';
import 'package:he_music_flutter/shared/widgets/app_bottom_navigation_bar.dart';

import '../../helpers/artwork_http_client.dart';

// Explicit artifact export; no binary goldens are read or updated.
const _previewDirectory = String.fromEnvironment('NAVIGATION_PREVIEW_DIR');
const _previewSkinId = String.fromEnvironment(
  'NAVIGATION_PREVIEW_SKIN',
  defaultValue: AppSkinRegistry.classicId,
);
const _previewCover = 'https://artwork.test/library-preview.png';
Uint8List? _previewArtwork;

void main() {
  setUpAll(() async {
    if (_previewDirectory.isEmpty) return;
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
          rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
        ))
        .load();
    _previewArtwork = await File(
      'test/assets/player/artist_photo.png',
    ).readAsBytes();
  });

  for (final style in AppUiStyle.values) {
    for (final brightness in Brightness.values) {
      for (final page in [AppRoutes.collection, AppRoutes.my]) {
        testWidgets('$style $brightness $page navigation preview', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
          tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
          addTearDown(tester.view.reset);
          if (_previewDirectory.isNotEmpty) {
            final client = ArtworkHttpClient((_) => _previewArtwork!);
            debugNetworkImageHttpClientProvider = () => client;
            addTearDown(() => debugNetworkImageHttpClientProvider = null);
          }
          final router = createAppRouter(page);
          addTearDown(router.dispose);
          final capture = GlobalKey();
          final skin = AppSkinRegistry.builtIn(
            AppConfigState.initial.themeAccent,
          ).resolve(_previewSkinId);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appConfigProvider.overrideWith(() => _Config(style)),
                playerControllerProvider.overrideWith(_Player.new),
                myOverviewControllerProvider.overrideWith(_Overview.new),
                myCreatedPlaylistsProvider.overrideWith(
                  (_) async => const [_playlist],
                ),
                myFavoritePlaylistsProvider.overrideWith(
                  (_) => const AsyncData([]),
                ),
              ],
              child: RepaintBoundary(
                key: capture,
                child: MaterialApp.router(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.light(
                    skin,
                    uiStyle: style,
                    showContentBackground:
                        _previewSkinId != AppSkinRegistry.classicId,
                  ),
                  darkTheme: AppTheme.dark(
                    skin,
                    uiStyle: style,
                    showContentBackground:
                        _previewSkinId != AppSkinRegistry.classicId,
                  ),
                  themeMode: brightness == Brightness.dark
                      ? ThemeMode.dark
                      : ThemeMode.light,
                  routerConfig: router,
                  builder: (context, child) => Stack(
                    fit: StackFit.expand,
                    children: [
                      AppSkinBackgroundLayer(
                        skin: skin,
                        enableAnimation: false,
                      ),
                      child!,
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byType(page == AppRoutes.collection ? LibraryPage : MyPage),
            findsOneWidget,
          );
          expect(find.byType(AppBottomNavigationBar), findsOneWidget);
          expect(find.byType(MiniPlayerBar), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (_previewDirectory.isNotEmpty) {
            await tester.runAsync(
              () => precacheImage(
                const NetworkImage(_previewCover),
                tester.element(
                  find.byType(
                    page == AppRoutes.collection ? LibraryPage : MyPage,
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            if (_previewSkinId != AppSkinRegistry.classicId) {
              await _waitForWallpaper(tester);
            }
            final boundary = tester.renderObject<RenderRepaintBoundary>(
              find.byKey(capture),
            );
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 2);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                '$_previewDirectory/${page == AppRoutes.collection ? 'library' : 'my'}_${style.name}_${brightness.name}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
              expect(await file.length(), greaterThan(0));
            });
          }
          await tester.pumpWidget(const SizedBox.shrink());
          debugNetworkImageHttpClientProvider = null;
        });
      }
    }
  }
}

class _Config extends AppConfigController {
  _Config(this.style);
  final AppUiStyle style;

  @override
  AppConfigState build() => AppConfigState.initial.copyWith(
    localeCode: 'en',
    authToken: 'preview-token',
    uiStyle: style,
    skinId: _previewSkinId,
    showContentBackground: _previewSkinId != AppSkinRegistry.classicId,
  );
}

class _Player extends PlayerController {
  @override
  PlayerPlaybackState build() => PlayerPlaybackState.initial(const [
    PlayerTrack(
      id: 'preview-track',
      title: 'Weekend listening',
      artist: 'HE Music',
    ),
  ]);

  @override
  Future<void> initialize() async {}
}

class _Overview extends MyOverviewController {
  @override
  MyOverviewState build() => const MyOverviewState(
    loading: false,
    overview: MyOverview(
      profile: MyProfile(
        id: 'preview-user',
        username: 'listener',
        nickname: 'Music lover',
        email: '',
        status: 1,
        avatarUrl: '',
      ),
      summary: MySummary(
        favoriteSongCount: 0,
        favoritePlaylistCount: 0,
        favoriteArtistCount: 0,
        favoriteAlbumCount: 0,
        createdPlaylistCount: 1,
      ),
    ),
  );
}

const _playlist = MyFavoriteItem(
  id: 'preview-playlist',
  platform: 'he',
  type: MyFavoriteType.playlists,
  title: 'Weekend mix',
  subtitle: 'My playlist',
  coverUrl: _previewDirectory == '' ? '' : _previewCover,
);

Future<void> _waitForWallpaper(WidgetTester tester) async {
  final wallpaper = find.byKey(const ValueKey('app-skin-wallpaper'));
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final images = find.descendant(
      of: wallpaper,
      matching: find.byType(RawImage),
    );
    if (images.evaluate().isNotEmpty &&
        tester.widget<RawImage>(images).image != null) {
      return;
    }
  }
  throw TestFailure('Wallpaper did not decode before the navigation capture.');
}
