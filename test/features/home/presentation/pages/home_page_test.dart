import 'dart:async';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/features/home/domain/entities/home_page_state.dart';
import 'package:he_music_flutter/features/home/presentation/controllers/home_page_controller.dart';
import 'package:he_music_flutter/features/home/presentation/pages/home_page.dart';
import 'package:he_music_flutter/features/home/presentation/providers/home_page_providers.dart';
import 'package:he_music_flutter/features/home/presentation/widgets/home_search_field.dart';
import 'package:he_music_flutter/features/my/domain/entities/favorite_collection_status_state.dart';
import 'package:he_music_flutter/features/my/domain/entities/favorite_song_status_state.dart';
import 'package:he_music_flutter/features/my/domain/entities/my_favorite_item.dart';
import 'package:he_music_flutter/features/my/domain/entities/my_overview_state.dart';
import 'package:he_music_flutter/features/my/presentation/controllers/my_overview_controller.dart';
import 'package:he_music_flutter/features/my/presentation/pages/my_page.dart';
import 'package:he_music_flutter/features/my/presentation/providers/favorite_collection_status_providers.dart';
import 'package:he_music_flutter/features/my/presentation/providers/favorite_song_status_providers.dart';
import 'package:he_music_flutter/features/my/presentation/providers/my_overview_providers.dart';
import 'package:he_music_flutter/features/my/presentation/providers/my_playlist_shelf_providers.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_platform.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';

void main() {
  testWidgets(
    'Cupertino home segments preserve the page controller across style changes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final style = ValueNotifier(AppUiStyle.cupertino);
      addTearDown(style.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder<AppUiStyle>(
          valueListenable: style,
          child: _buildTestApp(),
          builder: (context, value, child) =>
              AppUiStyleScope(style: value, child: child!),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final segments = find.byType(
        CupertinoSlidingSegmentedControl<HomePageKind>,
      );
      expect(segments, findsOneWidget);
      expect(tester.getSize(segments).height, greaterThanOrEqualTo(44));
      final controller = tester
          .widget<PageView>(find.byType(PageView))
          .controller!;
      await tester.ensureVisible(find.text('Browse'));
      await tester.tap(find.text('Browse'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.page, 1);
      expect(
        tester
            .widget<CustomScrollView>(find.byType(CustomScrollView).first)
            .physics,
        isA<BouncingScrollPhysics>(),
      );
      style.value = AppUiStyle.material;
      await tester.pump(const Duration(milliseconds: 500));
      expect(segments, findsNothing);
      expect(
        tester.widget<PageView>(find.byType(PageView)).controller,
        same(controller),
      );
      expect(controller.page, 1);
      final physics = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView).first)
          .physics!;
      expect(physics, isA<AlwaysScrollableScrollPhysics>());
      expect(physics.parent, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  for (final style in AppUiStyle.values) {
    testWidgets('$style home empty recommendation pull refreshes once', (
      tester,
    ) async {
      await tester.pumpWidget(
        AppUiStyleScope(style: style, child: _buildTestApp()),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomePage)),
      );
      final controller =
          container.read(homePageControllerProvider.notifier)
              as _TestHomePageController;
      final scroll = find.byType(CustomScrollView).first;
      await tester.timedDrag(
        scroll,
        const Offset(0, 300),
        const Duration(seconds: 1),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(controller.refreshCalls, 1);
      await tester.drag(scroll, const Offset(0, 300));
      await tester.pump(const Duration(seconds: 1));
      expect(controller.refreshCalls, 1);
      controller.pendingRefresh.complete(null);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('search respects large text and keeps a usable touch target', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_buildTestApp());
    await tester.pump();
    final search = find.byType(HomeSearchField);
    final texts = tester.widgetList<RichText>(
      find.descendant(of: search, matching: find.byType(RichText)),
    );
    expect(
      texts
          .singleWhere(
            (text) => text.text.toPlainText().contains('Search songs'),
          )
          .textScaler
          .scale(12),
      24,
    );
    expect(tester.getSize(search).height, greaterThanOrEqualTo(48));
    expect(search.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home pages omit hero title and keep mobile search gutter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildTestApp());
    await tester.pump();

    expect(find.text('What do you want to hear?'), findsNothing);
    final searchTopLeft = tester.getTopLeft(find.byType(HomeSearchField));
    expect(searchTopLeft.dx, 12);
    expect(tester.getSize(find.byType(HomeSearchField)).height, 48);
    final searchText = tester.widget<RichText>(
      find
          .descendant(
            of: find.byType(HomeSearchField),
            matching: find.byWidgetPredicate((widget) {
              if (widget is! RichText || widget.text is! TextSpan) {
                return false;
              }
              return (widget.text as TextSpan).children?.isNotEmpty ?? false;
            }),
          )
          .first,
    );
    final primaryText =
        (searchText.text as TextSpan).children!.first as TextSpan;
    expect(
      primaryText.style?.fontSize,
      Theme.of(
        tester.element(find.byType(HomeSearchField)),
      ).textTheme.bodyMedium?.fontSize,
    );

    await tester.tap(find.text('Browse'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('What do you want to hear?'), findsNothing);
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
  });

  testWidgets('home page uses page gutter only on mobile my tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildTestApp());
    await tester.pump();

    await tester.tap(find.byIcon(Icons.account_circle_outlined));
    // 骨架动画会持续运行，只推进页面切换动画所需的固定时长。
    await tester.pump(const Duration(milliseconds: 500));

    final listViewTopLeft = tester.getTopLeft(
      find.descendant(of: find.byType(MyPage), matching: find.byType(ListView)),
    );

    expect(listViewTopLeft.dx, 0);
  });

  testWidgets('discover entries stay on one line on narrow English screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_buildTestApp());
    await tester.pump();
    await tester.tap(find.text('Browse'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final ranking = find.text('Ranking');
    expect(ranking, findsOneWidget);
    final label = tester.widget<Text>(ranking);
    expect(label.maxLines, 1);
    expect(label.softWrap, isFalse);
    final rankingRect = tester.getRect(ranking);
    final playlistRect = tester.getRect(find.text('Playlist'));
    expect(rankingRect.right, lessThan(playlistRect.left));
    expect(rankingRect.top, closeTo(playlistRect.top, 2));
    expect(tester.takeException(), isNull);
    for (final indicator in tester.widgetList<RefreshIndicator>(
      find.byType(RefreshIndicator),
    )) {
      expect(indicator.elevation, 0);
    }
  });

  testWidgets('home page keeps mobile navigation on wide layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(3840, 2700);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildTestApp());
    await tester.pump();

    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}

Widget _buildTestApp() {
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWith(_TestAppConfigController.new),
      playerControllerProvider.overrideWith(_TestPlayerController.new),
      homePageControllerProvider.overrideWith(_TestHomePageController.new),
      myOverviewControllerProvider.overrideWith(_TestMyOverviewController.new),
      onlinePlatformsProvider.overrideWith(_TestOnlinePlatformsController.new),
      searchDefaultPlaceholderProvider.overrideWith(
        _TestSearchDefaultPlaceholderController.new,
      ),
      myCreatedPlaylistsProvider.overrideWith(
        (ref) async => const <MyFavoriteItem>[],
      ),
      myFavoritePlaylistsProvider.overrideWith(
        (ref) => const AsyncData(<MyFavoriteItem>[]),
      ),
      favoriteSongStatusProvider.overrideWith(_TestFavoriteSongStatus.new),
      favoriteCollectionStatusProvider.overrideWith(
        _TestFavoriteCollectionStatus.new,
      ),
    ],
    child: const MaterialApp(home: HomePage()),
  );
}

class _TestAppConfigController extends AppConfigController {
  @override
  AppConfigState build() {
    return AppConfigState.initial.copyWith(
      localeCode: 'en',
      authToken: 'token',
    );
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

class _TestHomePageController extends HomePageController {
  int refreshCalls = 0;
  final pendingRefresh = Completer<String?>();

  @override
  Future<String?> refresh() {
    refreshCalls++;
    return pendingRefresh.future;
  }

  @override
  HomePageState build() {
    final platform = OnlinePlatform(
      id: 'qq',
      name: 'QQ',
      shortName: 'QQ',
      status: 1,
      featureSupportFlag:
          PlatformFeatureSupportFlag.getRecommendPage |
          PlatformFeatureSupportFlag.getDiscoverPage,
    );
    const content = HomeContentState(
      initialized: true,
      loading: false,
      refreshing: false,
      loadingMore: false,
      selectedPlatformId: 'qq',
      sections: [],
      hasMore: false,
      nextPageIndex: 2,
    );
    return HomePageState(
      platforms: <OnlinePlatform>[platform],
      selectedPage: HomePageKind.recommend,
      recommend: content,
      discover: content,
    );
  }

  @override
  Future<void> initialize() async {}
}

class _TestMyOverviewController extends MyOverviewController {
  @override
  MyOverviewState build() {
    return MyOverviewState.initial;
  }

  @override
  Future<void> initialize() async {}
}

class _TestOnlinePlatformsController extends OnlinePlatformsController {
  @override
  Future<List<OnlinePlatform>> build() async {
    return const <OnlinePlatform>[];
  }
}

class _TestSearchDefaultPlaceholderController
    extends SearchDefaultPlaceholderController {
  @override
  SearchDefaultPlaceholderState build() {
    return const SearchDefaultPlaceholderState();
  }
}

class _TestFavoriteSongStatus extends FavoriteSongStatusController {
  @override
  FavoriteSongStatusState build() {
    return FavoriteSongStatusState.initial;
  }
}

class _TestFavoriteCollectionStatus extends FavoriteCollectionStatusController {
  @override
  FavoriteCollectionStatusState build() {
    return FavoriteCollectionStatusState.initial;
  }
}
