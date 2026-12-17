import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_platform.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/features/playlist/domain/entities/playlist_category_group.dart';
import 'package:he_music_flutter/features/playlist/domain/entities/playlist_plaza_page_result.dart';
import 'package:he_music_flutter/features/playlist/presentation/pages/playlist_plaza_page.dart';
import 'package:he_music_flutter/features/playlist/presentation/providers/playlist_plaza_providers.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';
import 'package:he_music_flutter/shared/widgets/plaza_loading_skeleton.dart';

void main() {
  const allCategoriesLabels = <String>['全部分类', 'All Categories'];

  testWidgets(
    'playlist plaza shows loading skeleton before first platform load',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWith(_TestAppConfigController.new),
            playerControllerProvider.overrideWith(_TestPlayerController.new),
            onlinePlatformsProvider.overrideWith(
              _DelayedOnlinePlatformsController.new,
            ),
            playlistPlazaApiClientProvider.overrideWithValue(
              _FakePlaylistPlazaApiClient(),
            ),
          ],
          child: const MaterialApp(home: PlaylistPlazaPage()),
        ),
      );

      expect(find.byType(PlazaPlatformTabsSkeleton), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 140));
      await tester.pump();

      expect(find.text('QQ'), findsWidgets);
      expect(find.text('流行'), findsOneWidget);
      expect(find.text('今日推荐'), findsOneWidget);

      final theme = Theme.of(tester.element(find.text('摇滚')));
      final unselectedChip = tester.widget<ChoiceChip>(
        find.ancestor(of: find.text('摇滚'), matching: find.byType(ChoiceChip)),
      );
      expect(
        unselectedChip.backgroundColor,
        theme.colorScheme.surface.withValues(alpha: 0.18),
      );

      final allCategoriesButton = tester.widget<Container>(
        find.byKey(
          const ValueKey<String>(
            'playlist-plaza-all-categories-button-surface',
          ),
        ),
      );
      final buttonDecoration = allCategoriesButton.decoration! as BoxDecoration;
      expect(
        buttonDecoration.color,
        theme.colorScheme.surface.withValues(alpha: 0.18),
      );
    },
  );

  testWidgets(
    'playlist plaza shows bottom sheet for all categories on wide screen',
    (tester) async {
      tester.view.physicalSize = const Size(4320, 2880);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWith(_TestAppConfigController.new),
            playerControllerProvider.overrideWith(_TestPlayerController.new),
            onlinePlatformsProvider.overrideWith(
              _DelayedOnlinePlatformsController.new,
            ),
            playlistPlazaApiClientProvider.overrideWithValue(
              _FakePlaylistPlazaApiClient(),
            ),
          ],
          child: const MaterialApp(home: PlaylistPlazaPage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.apps_rounded));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
        allCategoriesLabels
            .map((label) => find.text(label))
            .where((finder) => finder.evaluate().isNotEmpty)
            .length,
        1,
      );
      expect(find.text('流行'), findsWidgets);
      expect(find.text('摇滚'), findsWidgets);
      expect(find.text('民谣'), findsWidgets);

      final sheet = find.byType(BottomSheet);
      final sheetRockLabel = find.descendant(
        of: sheet,
        matching: find.text('摇滚'),
      );
      final theme = Theme.of(tester.element(sheetRockLabel));
      final unselectedSheetChip = tester.widget<ChoiceChip>(
        find.ancestor(of: sheetRockLabel, matching: find.byType(ChoiceChip)),
      );
      expect(
        unselectedSheetChip.backgroundColor,
        theme.colorScheme.surface.withValues(alpha: 0.18),
      );
    },
  );

  testWidgets(
    'selecting a category dismisses the root sheet and keeps the plaza open',
    (tester) async {
      final router = GoRouter(
        routes: [
          ShellRoute(
            builder: (context, state, child) => child,
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const Scaffold(body: Text('Home')),
              ),
              GoRoute(
                path: '/playlists',
                builder: (context, state) => const PlaylistPlazaPage(),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWith(_TestAppConfigController.new),
            playerControllerProvider.overrideWith(_TestPlayerController.new),
            onlinePlatformsProvider.overrideWith(
              _DelayedOnlinePlatformsController.new,
            ),
            playlistPlazaApiClientProvider.overrideWithValue(
              _FakePlaylistPlazaApiClient(),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      router.push<void>('/playlists');
      await tester.pumpAndSettle();
      expect(find.text('今日推荐'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.apps_rounded));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(sheet, findsOneWidget);
      await tester.tap(find.descendant(of: sheet, matching: find.text('摇滚')));
      await tester.pumpAndSettle();

      expect(sheet, findsNothing);
      expect(find.byType(PlaylistPlazaPage), findsOneWidget);
      expect(find.text('摇滚歌单'), findsOneWidget);
    },
  );
}

class _TestAppConfigController extends AppConfigController {
  @override
  AppConfigState build() {
    return AppConfigState.initial;
  }
}

class _TestPlayerController extends PlayerController {
  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(const <PlayerTrack>[]);
  }

  @override
  Future<void> initialize() async {}
}

class _DelayedOnlinePlatformsController extends OnlinePlatformsController {
  @override
  Future<List<OnlinePlatform>> build() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return <OnlinePlatform>[
      OnlinePlatform(
        id: 'qq',
        name: 'QQ音乐',
        shortName: 'QQ',
        status: 1,
        featureSupportFlag:
            PlatformFeatureSupportFlag.getTagList |
            PlatformFeatureSupportFlag.getTagPlaylist,
      ),
    ];
  }
}

class _FakePlaylistPlazaApiClient extends PlaylistPlazaApiClient {
  _FakePlaylistPlazaApiClient() : super(Dio());

  @override
  Future<List<PlaylistCategoryGroup>> fetchCategories({
    required String platform,
  }) async {
    return <PlaylistCategoryGroup>[
      PlaylistCategoryGroup(
        name: '推荐',
        categories: <CategoryInfo>[
          CategoryInfo(name: '流行', id: 'pop', platform: platform),
          CategoryInfo(name: '摇滚', id: 'rock', platform: platform),
          CategoryInfo(name: '民谣', id: 'folk', platform: platform),
        ],
      ),
      PlaylistCategoryGroup(
        name: '语种',
        categories: <CategoryInfo>[
          CategoryInfo(name: '华语', id: 'cn', platform: platform),
          CategoryInfo(name: '欧美', id: 'en', platform: platform),
        ],
      ),
    ];
  }

  @override
  Future<PlaylistPlazaPageResult> fetchCategoryPlaylists({
    required String platform,
    required String categoryId,
    int pageIndex = 1,
    int pageSize = 30,
    String? lastId,
  }) async {
    return PlaylistPlazaPageResult(
      list: <PlaylistInfo>[
        PlaylistInfo(
          name: categoryId == 'rock' ? '摇滚歌单' : '今日推荐',
          id: 'playlist-1',
          cover: '',
          creator: '测试账号',
          songCount: '20',
          playCount: '1234',
          platform: platform,
          description: '',
          songs: const <SongInfo>[],
          categories: <CategoryInfo>[
            CategoryInfo(name: '流行', id: categoryId, platform: platform),
          ],
        ),
      ],
      hasMore: false,
      lastId: '',
    );
  }
}
