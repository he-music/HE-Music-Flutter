import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_environment.dart';
import 'package:he_music_flutter/app/router/app_routes.dart';
import 'package:he_music_flutter/app/theme/skins/starlit_melody_skin.dart';
import 'package:he_music_flutter/app/theme/app_theme.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_icon.dart';
import 'package:he_music_flutter/app/theme/skin/app_skin_models.dart';
import 'package:he_music_flutter/app/theme/skins/city_sound_creator_skin.dart';
import 'package:he_music_flutter/features/online/data/datasources/search_history_data_source.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_platform.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_bars.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_hot_panel.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_browse_entries.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_models.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_suggest_panel.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_result_page.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_page.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';
import 'package:he_music_flutter/shared/song/widgets/song_list_component.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_result_list.dart';
import 'package:he_music_flutter/shared/widgets/underline_tab.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'a ranking share link opens details before platforms are loaded',
    (tester) async {
      await AppEnvironment.initialize();
      final platforms = Completer<List<OnlinePlatform>>();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const OnlineSearchPage(platform: 'qq'),
          ),
          GoRoute(
            path: AppRoutes.rankingDetail,
            builder: (context, state) {
              final query = state.uri.queryParameters;
              return Scaffold(
                body: Text('Ranking ${query['id']} ${query['platform']}'),
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _buildOnlineSearchApp(
          router: router,
          platformsFuture: platforms.future,
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byType(TextField),
        'https://example.com/#/ranking?id=A%2FB&platform=kuwo',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.text('Ranking A/B kuwo'), findsOneWidget);
      expect(find.byType(OnlineSearchResultPage), findsNothing);
    },
  );
  testWidgets('browse entries appear above history only for an empty search', (
    tester,
  ) async {
    await tester.pumpWidget(_buildOnlineSearchApp());
    await tester.pumpAndSettle();
    final entries = find.byType(OnlineSearchBrowseEntries);
    expect(entries, findsOneWidget);
    final pageRect = tester.getRect(find.byType(OnlineSearchPage));
    expect(tester.getRect(entries).left, pageRect.left);
    expect(tester.getRect(entries).right, pageRect.right);
    expect(
      tester.getTopLeft(find.text('Search History')).dx,
      pageRect.left + 14,
    );
    expect(
      tester.getBottomLeft(entries).dy,
      lessThan(tester.getTopLeft(find.text('Search History')).dy),
    );

    await tester.enterText(find.byType(TextField), 'Taylor');
    await tester.pumpAndSettle();
    expect(entries, findsNothing);
    expect(find.byType(OnlineSearchSuggestPanel), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(entries, findsNothing);
    expect(find.byType(OnlineSearchResultPage), findsOneWidget);
    for (final bar in [
      find.byType(SearchTypeBar),
      find.byType(SearchPlatformBar),
    ]) {
      final scroll = find.descendant(
        of: bar,
        matching: find.byType(SingleChildScrollView),
      );
      expect(tester.getRect(scroll).left, pageRect.left);
      expect(tester.getRect(scroll).right, pageRect.right);
    }

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(entries, findsOneWidget);
    expect(find.byType(OnlineSearchHotPanel), findsOneWidget);
  });

  testWidgets('suggestion loading and results preserve the search page shell', (
    tester,
  ) async {
    final client = _PendingSuggestionsClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        client: client,
        platformsFuture: Future.value(_suggestPlatforms),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Taylor');
    await tester.pump();
    final shell = tester.widget<Scaffold>(find.byType(Scaffold).first);
    final header = tester.widget<SearchTopBox>(find.byType(SearchTopBox));
    await tester.pump(const Duration(milliseconds: 280));
    expect(
      tester
          .widget<OnlineSearchSuggestPanel>(
            find.byType(OnlineSearchSuggestPanel),
          )
          .loading,
      isTrue,
    );
    expect(tester.widget<Scaffold>(find.byType(Scaffold).first), same(shell));
    expect(
      tester.widget<SearchTopBox>(find.byType(SearchTopBox)),
      same(header),
    );
    client.requests.single.complete(['Taylor suggestion']);
    await tester.pump();
    expect(find.text('Taylor suggestion'), findsOneWidget);
    expect(tester.widget<Scaffold>(find.byType(Scaffold).first), same(shell));
    expect(
      tester.widget<SearchTopBox>(find.byType(SearchTopBox)),
      same(header),
    );

    await tester.enterText(find.byType(TextField), 'Taylor Swift');
    await tester.pump(const Duration(milliseconds: 280));
    expect(tester.widget<Scaffold>(find.byType(Scaffold).first), same(shell));
    expect(
      tester.widget<SearchTopBox>(find.byType(SearchTopBox)),
      same(header),
    );
    client.requests.last.complete(['Swift suggestion']);
    await tester.pump();
    expect(find.text('Swift suggestion'), findsOneWidget);
    expect(find.text('Taylor suggestion'), findsNothing);
    expect(
      tester.widget<SearchTopBox>(find.byType(SearchTopBox)),
      same(header),
    );
    await tester.tap(find.text('Swift suggestion'));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineSearchResultPage), findsOneWidget);
    expect(find.byType(OnlineSearchSuggestPanel), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Swift suggestion',
    );
    expect(client.comprehensiveSearchCallCount, 1);
  });

  testWidgets(
    'clearing and retyping ignores an older request for the same query',
    (tester) async {
      final client = _PendingSuggestionsClient();
      await tester.pumpWidget(
        _buildOnlineSearchApp(
          client: client,
          platformsFuture: Future.value(_suggestPlatforms),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Taylor');
      await tester.pump(const Duration(milliseconds: 280));
      final oldRequest = client.requests.single;
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.byType(OnlineSearchHotPanel), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Taylor');
      await tester.pump(const Duration(milliseconds: 280));
      client.requests.last.complete(['Current suggestion']);
      await tester.pump();
      oldRequest.complete(['Stale suggestion']);
      await tester.pump();
      expect(find.text('Current suggestion'), findsOneWidget);
      expect(find.text('Stale suggestion'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'submitting during suggestion loading keeps search results visible',
    (tester) async {
      final client = _PendingSuggestionsClient();
      await tester.pumpWidget(
        _buildOnlineSearchApp(
          client: client,
          platformsFuture: Future.value(_suggestPlatforms),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Taylor');
      await tester.pump(const Duration(milliseconds: 280));
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      final result = tester.widget<OnlineSearchResultPage>(
        find.byType(OnlineSearchResultPage),
      );
      client.requests.single.complete(['Late suggestion']);
      await tester.pump();
      expect(
        tester.widget<OnlineSearchResultPage>(
          find.byType(OnlineSearchResultPage),
        ),
        same(result),
      );
      expect(find.byType(OnlineSearchSuggestPanel), findsNothing);
      expect(client.comprehensiveSearchCallCount, 1);
    },
  );

  testWidgets(
    'suggestion failure shows local matches and disposal ignores replies',
    (tester) async {
      final client = _PendingSuggestionsClient();
      await tester.pumpWidget(
        _buildOnlineSearchApp(
          client: client,
          platformsFuture: Future.value(_suggestPlatforms),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '周');
      await tester.pump(const Duration(milliseconds: 280));
      client.requests.single.completeError(
        Exception('suggestions unavailable'),
      );
      await tester.pump();
      expect(
        tester
            .widget<OnlineSearchSuggestPanel>(
              find.byType(OnlineSearchSuggestPanel),
            )
            .loading,
        isFalse,
      );
      expect(find.text('周杰伦'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Adele');
      await tester.pump(const Duration(milliseconds: 280));
      await tester.pumpWidget(const SizedBox.shrink());
      client.requests.last.complete(['Late reply']);
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('online search autofocuses the search field', (tester) async {
    await tester.pumpWidget(_buildOnlineSearchApp());
    await tester.pump();

    final textField = tester.widget<TextField>(find.byType(TextField));
    expect(textField.autofocus, isTrue);
    expect(textField.focusNode?.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets(
    'online search defaults to comprehensive when platform supports it',
    (tester) async {
      await tester.pumpWidget(
        _buildOnlineSearchApp(initialKeyword: 'Taylor Swift'),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text('All'), findsOneWidget);
    },
  );

  testWidgets('platform visibility follows the selected search capability', (
    tester,
  ) async {
    final client = _SearchPageOnlineApiClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        initialKeyword: 'Love',
        client: client,
        platformsFuture: Future.value([
          ..._searchPlatforms,
          _searchPlatform(
            'Disabled source',
            PlatformFeatureSupportFlag.searchSong,
            status: 0,
          ),
          _searchPlatform(
            'Other status',
            PlatformFeatureSupportFlag.searchSong,
            status: 2,
          ),
          _searchPlatform('Song source', PlatformFeatureSupportFlag.searchSong),
          _searchPlatform(
            'Playlist source',
            PlatformFeatureSupportFlag.searchPlaylist,
          ),
          _searchPlatform('No search', BigInt.zero),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(SearchPlatformBar);
    Finder source(String label) =>
        find.descendant(of: bar, matching: find.text(label));
    expect(source('QQ'), findsOneWidget);
    expect(source('Song source'), findsNothing);
    expect(source('Disabled source'), findsNothing);
    expect(source('Playlist source'), findsNothing);
    expect(source('No search'), findsNothing);

    await tester.tap(find.text('Songs').first);
    await tester.pumpAndSettle();
    expect(source('Song source'), findsOneWidget);
    expect(source('Disabled source'), findsNothing);
    expect(source('Other status'), findsNothing);
    expect(source('Playlist source'), findsNothing);
    expect(client.songSearchPlatforms, ['qq']);

    await tester.tap(find.text('Playlists').first);
    await tester.pumpAndSettle();
    expect(source('Playlist source'), findsOneWidget);
    expect(source('Song source'), findsNothing);
    expect(source('Disabled source'), findsNothing);
    expect(source('Other status'), findsNothing);

    await tester.tap(find.text('Songs').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(source('Song source'));
    await tester.tap(source('Song source'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SearchPlatformBar>(bar).selectedPlatformId,
      'Song source',
    );
    expect(client.songSearchPlatforms, ['qq', 'Song source']);
  });

  testWidgets('a disabled initial platform falls back to an available source', (
    tester,
  ) async {
    final client = _SearchPageOnlineApiClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        initialKeyword: 'Love',
        initialType: 'song',
        client: client,
        platformsFuture: Future.value([
          _searchPlatform(
            'qq',
            PlatformFeatureSupportFlag.searchSong,
            status: 0,
          ),
          _searchPlatform(
            'Active source',
            PlatformFeatureSupportFlag.searchSong,
          ),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    expect(client.songSearchPlatforms, ['Active source']);
    expect(
      tester
          .widget<SearchPlatformBar>(find.byType(SearchPlatformBar))
          .selectedPlatformId,
      'Active source',
    );
    expect(find.text('qq'), findsNothing);
  });

  testWidgets('disabled platforms alone do not start a search', (tester) async {
    final client = _SearchPageOnlineApiClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        initialKeyword: 'Love',
        client: client,
        platformsFuture: Future.value([
          _searchPlatform(
            'qq',
            _searchPlatforms.single.featureSupportFlag,
            status: 0,
          ),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(OnlineSearchResultPage), findsNothing);
    expect(client.comprehensiveSearchCallCount, 0);
    expect(client.songSearchPlatforms, isEmpty);
  });

  testWidgets(
    'online search does not refetch comprehensive result for same key',
    (tester) async {
      final client = _SearchPageOnlineApiClient();
      await tester.pumpWidget(
        _buildOnlineSearchApp(
          initialKeyword: 'Taylor Swift',
          initialType: 'all',
          client: client,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(client.comprehensiveSearchCallCount, 1);

      await tester.tap(find.text('Songs').first);
      await tester.pump();
      await tester.pump();

      await tester.tap(find.text('All'));
      await tester.pump();
      await tester.pump();

      expect(client.comprehensiveSearchCallCount, 1);
    },
  );

  testWidgets('online search reloads hot keywords when platforms load later', (
    tester,
  ) async {
    final platformsCompleter = Completer<List<OnlinePlatform>>();
    final client = _SearchPageOnlineApiClient();

    await tester.pumpWidget(
      _buildOnlineSearchApp(
        client: client,
        platformsFuture: platformsCompleter.future,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(SearchPlatformBar), findsNothing);
    expect(client.comprehensiveSearchCallCount, 0);
    expect(find.text('平台热词'), findsNothing);

    platformsCompleter.complete(_searchPlatforms);
    await tester.pump();
    await tester.pump();

    expect(find.text('平台热词'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'wallpaper search submit matches its input with glass off in $brightness',
      (tester) async {
        final skin = starlitMelodySkin();
        final theme = brightness == Brightness.light
            ? AppTheme.light(skin)
            : AppTheme.dark(skin);
        final client = _SearchPageOnlineApiClient();
        await tester.pumpWidget(
          _buildOnlineSearchApp(theme: theme, client: client),
        );
        await tester.pumpAndSettle();
        final icon = find.byWidgetPredicate(
          (widget) =>
              widget is AppSkinIcon &&
              widget.role == AppSkinIconRole.searchSubmit,
        );
        final button = find.ancestor(
          of: icon,
          matching: find.byType(IconButton),
        );
        final style = tester.widget<IconButton>(button).style!;
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(style.backgroundColor!.resolve({}), field.decoration!.fillColor);
        expect(style.foregroundColor!.resolve({}), theme.colorScheme.primary);
        expect(
          (style.shape!.resolve({})! as RoundedRectangleBorder).borderRadius,
          (field.decoration!.enabledBorder! as OutlineInputBorder).borderRadius,
        );
        expect(tester.getSize(button), const Size(48, 48));
        await tester.enterText(find.byType(TextField), 'Taylor');
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(client.comprehensiveSearchCallCount, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('online search submit requests the skin submit role', (
    tester,
  ) async {
    await tester.pumpWidget(_buildOnlineSearchApp());
    await tester.pump();
    await tester.pump();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AppSkinIcon &&
            widget.role == AppSkinIconRole.searchSubmit,
      ),
      findsOneWidget,
    );
  });

  testWidgets('photo brightness changes do not rebuild search results', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildOnlineSearchApp(initialKeyword: 'Taylor Swift'),
    );
    await tester.pumpAndSettle();
    final results = find.byType(OnlineSearchResultPage);
    final initialResults = tester.widget(results);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(OnlineSearchPage)),
    );
    for (var index = 0; index < 10; index++) {
      container
          .read(appConfigProvider.notifier)
          .setLyricPhotoBrightness(0.9 - index * 0.01, persist: false);
      await tester.pump();
      expect(tester.widget(results), same(initialResults));
    }
  });

  testWidgets('placeholder updates without rebuilding online search results', (
    tester,
  ) async {
    late _StaticSearchDefaultPlaceholderController placeholderController;
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        placeholderControllerFactory: () {
          placeholderController = _StaticSearchDefaultPlaceholderController();
          return placeholderController;
        },
      ),
    );
    await tester.pump();
    await tester.pump();

    tester.widget<EditableText>(find.byType(EditableText)).focusNode.unfocus();
    await tester.pump();
    final initialHotPanel = tester.widget<OnlineSearchHotPanel>(
      find.byType(OnlineSearchHotPanel),
    );
    placeholderController.show(
      const SearchDefaultEntry(key: 'New placeholder', description: 'Detail'),
    );
    await tester.pump();

    expect(
      tester.widget<OnlineSearchHotPanel>(find.byType(OnlineSearchHotPanel)),
      same(initialHotPanel),
    );
    final searchTopBox = tester.widget<SearchTopBox>(find.byType(SearchTopBox));
    expect(searchTopBox.placeholderPrimary, 'New placeholder');
    expect(searchTopBox.placeholderSecondary, 'Detail');
  });

  testWidgets('lyric search entry is hidden without current platform support', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildOnlineSearchApp(initialKeyword: 'Taylor Swift'),
    );
    await tester.pump();
    await tester.pump();

    final bar = tester.widget<SearchTypeBar>(find.byType(SearchTypeBar));
    expect(bar.types, isNot(contains(SearchType.lyric)));
    expect(bar.types, isNot(contains(SearchType.audiobook)));
    expect(
      find.descendant(
        of: find.byType(SearchTypeBar),
        matching: find.text('Lyrics'),
      ),
      findsNothing,
    );
  });

  testWidgets('audiobook capability enables album-shaped search', (
    tester,
  ) async {
    final client = _SearchPageOnlineApiClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        initialKeyword: '故事',
        initialType: 'audiobook',
        client: client,
        platformsFuture: Future.value([
          OnlinePlatform(
            id: 'qq',
            name: 'QQ音乐',
            shortName: 'QQ',
            status: 1,
            featureSupportFlag: PlatformFeatureSupportFlag.searchAudiobook,
          ),
        ]),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final bar = tester.widget<SearchTypeBar>(find.byType(SearchTypeBar));
    expect(bar.types, [SearchType.audiobook]);
    expect(bar.selectedType, SearchType.audiobook);
    expect(find.text('Audiobooks'), findsOneWidget);
    expect(client.searchedTypes, ['audiobook']);
  });

  testWidgets(
    'supported current platform shows lyric entry last and searches',
    (tester) async {
      final client = _SearchPageOnlineApiClient();
      await tester.pumpWidget(
        _buildOnlineSearchApp(
          initialKeyword: 'Love',
          client: client,
          platformsFuture: Future<List<OnlinePlatform>>.value(<OnlinePlatform>[
            OnlinePlatform(
              id: 'qq',
              name: 'QQ音乐',
              shortName: 'QQ',
              status: 1,
              featureSupportFlag:
                  _searchPlatforms.single.featureSupportFlag |
                  PlatformFeatureSupportFlag.searchLyricSong,
            ),
          ]),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final bar = tester.widget<SearchTypeBar>(find.byType(SearchTypeBar));
      expect(bar.types.last, SearchType.lyric);

      final lyricType = find.descendant(
        of: find.byType(SearchTypeBar),
        matching: find.text('Lyrics'),
      );
      expect(lyricType, findsOneWidget);
      expect(find.byType(PopupMenuButton<SearchType>), findsNothing);
      await tester.ensureVisible(lyricType);
      await tester.tap(lyricType);
      await tester.pump();
      await tester.pump();

      expect(client.lyricSearchCallCount, 1);
      expect(find.text('Love Story'), findsWidgets);
    },
  );

  testWidgets(
    'lyric search pagination follows server page index and has more',
    (tester) async {
      final client = _PagingSearchPageOnlineApiClient();
      await tester.pumpWidget(
        _buildOnlineSearchApp(
          initialKeyword: 'Love',
          initialType: 'lyric',
          client: client,
          platformsFuture: Future<List<OnlinePlatform>>.value(<OnlinePlatform>[
            _lyricSearchPlatform,
          ]),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(client.requestedLyricPages, <int>[1]);

      final songList = tester.widget<SongListComponent>(
        find.byType(SongListComponent),
      );
      expect(songList.hasMore, isTrue);
      await songList.onLoadMore?.call();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(client.requestedLyricPages, <int>[1, 4]);
      final updatedSongList = tester.widget<SongListComponent>(
        find.byType(SongListComponent),
      );
      expect(updatedSongList.itemCount, 11);
      expect(updatedSongList.hasMore, isFalse);
    },
  );
  testWidgets('old pagination does not overwrite a refreshed first page', (
    tester,
  ) async {
    final client = _RefreshingSearchPageOnlineApiClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        initialKeyword: 'Love',
        initialType: 'lyric',
        client: client,
        platformsFuture: Future.value([_lyricSearchPlatform]),
      ),
    );
    await tester.pumpAndSettle();
    SongListComponent songs() =>
        tester.widget<SongListComponent>(find.byType(SongListComponent));
    expect(songs().itemCount, 10);

    final oldLoad = songs().onLoadMore!.call();
    await tester.pump();
    expect(client.pages, [1, 2]);

    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.enterText(field, 'Love');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(client.pages, [1, 2, 1]);
    expect(songs().itemCount, 1);

    client.secondPage.complete(client.page(2, [11], false));
    await oldLoad;
    await tester.pumpAndSettle();
    expect(songs().itemCount, 1);
    expect(songs().hasMore, isFalse);
  });

  testWidgets('search keeps recent results and reloads an evicted query', (
    tester,
  ) async {
    final client = _SearchPageOnlineApiClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        initialKeyword: 'Love',
        initialType: 'lyric',
        client: client,
        platformsFuture: Future.value([_lyricSearchPlatform]),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> selectType(String title) async {
      final tab = find.descendant(
        of: find.byType(SearchTypeBar),
        matching: find.text(title),
      );
      await tester.ensureVisible(tab);
      await tester.tap(tab);
      await tester.pumpAndSettle();
    }

    Future<void> submit(String query) async {
      final field = find.byType(TextField);
      await tester.tap(field);
      await tester.enterText(field, query);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }

    expect(client.lyricSearchCallCount, 1);
    await selectType('Songs');
    await selectType('Lyrics');
    expect(client.lyricSearchCallCount, 1);

    await selectType('Songs');
    for (var index = 0; index < 24; index++) {
      await submit('Query $index');
    }
    expect(client.songSearchPlatforms, hasLength(25));

    await selectType('Lyrics');
    await selectType('Songs');
    expect(client.songSearchPlatforms, hasLength(25));
    expect(client.lyricSearchCallCount, 2);

    await submit('Love');
    await selectType('Lyrics');
    expect(client.lyricSearchCallCount, 3);
  });

  testWidgets('initial search failure is friendly and retry keeps the query', (
    tester,
  ) async {
    final client = _RecoveringSearchClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(initialKeyword: 'Love', client: client),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('StateError'), findsNothing);
    expect(
      find.text('Search is unavailable right now. Please try again.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(client.attempts, 2);
    expect(find.text('Love Story'), findsWidgets);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Love',
    );
  });

  for (final type in ['song', 'playlist']) {
    testWidgets(
      '$type pagination failure preserves rows and retries the same page',
      (tester) async {
        final client = _RecoveringPageClient();
        await tester.pumpWidget(
          _buildOnlineSearchApp(
            initialKeyword: 'Love',
            initialType: type,
            client: client,
          ),
        );
        await tester.pumpAndSettle();
        await tester
            .widget<OnlineSearchResultPage>(find.byType(OnlineSearchResultPage))
            .onLoadMore();
        await tester.pumpAndSettle();
        final list = tester.widget<OnlineSearchResultList>(
          find.byType(OnlineSearchResultList),
        );
        expect(
          type == 'song' ? list.songResults.length : list.results.length,
          1,
        );
        expect(list.loadMoreError, isNotNull);
        expect(client.pages, [1, 2]);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        final updated = tester.widget<OnlineSearchResultList>(
          find.byType(OnlineSearchResultList),
        );
        expect(
          type == 'song' ? updated.songResults.length : updated.results.length,
          2,
        );
        expect(updated.loadMoreError, isNull);
        expect(client.pages, [1, 2, 2]);
      },
    );
  }

  testWidgets(
    'empty results offer query editing without persistent source hints',
    (tester) async {
      await tester.pumpWidget(
        _buildOnlineSearchApp(
          initialKeyword: 'nothing',
          initialType: 'playlist',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Source: QQ · All results are from this source'),
        findsNothing,
      );
      expect(
        find.text(
          'Try a shorter song title, an artist name, or another source above.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Edit search'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode!.hasFocus, isTrue);
      expect(
        field.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 7),
      );
    },
  );

  testWidgets('source choice is remembered only while still supported', (
    tester,
  ) async {
    final second = OnlinePlatform(
      id: 'second',
      name: 'Second',
      shortName: 'Second',
      status: 1,
      featureSupportFlag: _searchPlatforms.single.featureSupportFlag,
    );
    final platforms = [..._searchPlatforms, second];
    await tester.pumpWidget(
      _buildOnlineSearchApp(
        initialKeyword: 'Love',
        platformsFuture: Future.value(platforms),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      _buildOnlineSearchApp(platformsFuture: Future.value(platforms)),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<OnlineSearchBrowseEntries>(
            find.byType(OnlineSearchBrowseEntries),
          )
          .platform,
      'second',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_buildOnlineSearchApp());
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<OnlineSearchBrowseEntries>(
            find.byType(OnlineSearchBrowseEntries),
          )
          .platform,
      'qq',
    );
  });

  testWidgets('compact tabs preserve layout and selection', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_buildOnlineSearchApp(initialKeyword: 'Love'));
    await tester.pumpAndSettle();
    final platformBar = find.byType(SearchPlatformBar);
    expect(
      find.descendant(of: platformBar, matching: find.byType(UnderlineTab)),
      findsNothing,
    );
    final ink = tester.widget<Ink>(
      find.descendant(of: platformBar, matching: find.byType(Ink)),
    );
    expect(
      (ink.decoration as BoxDecoration).borderRadius,
      BorderRadius.circular(999),
    );
    expect(tester.getSize(find.byWidget(ink)).height, 36);
    final chip = find.descendant(
      of: platformBar,
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
    final typeBar = find.byType(SearchTypeBar);
    expect(tester.getSize(typeBar).height, greaterThanOrEqualTo(48));
    expect(
      tester.getTopLeft(platformBar).dy - tester.getBottomLeft(typeBar).dy,
      4,
    );
    expect(
      tester.getSemantics(find.text('QQ')),
      matchesSemantics(
        label: 'QQ',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });
  testWidgets(
    'clearing the query ignores a late result for the previous search',
    (tester) async {
      final client = _DelayedSearchClient();
      await tester.pumpWidget(
        _buildOnlineSearchApp(initialKeyword: 'Love', client: client),
      );
      await tester.pump();
      await tester.pump();
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      client.result.complete(
        const OnlineComprehensiveSearchResult(
          keyword: 'Love',
          song: OnlineComprehensiveSearchSection(items: [_searchSong]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OnlineSearchHotPanel), findsOneWidget);
      expect(find.byType(OnlineSearchResultPage), findsNothing);
    },
  );

  testWidgets('a waiting default submission does not replace newer input', (
    tester,
  ) async {
    final platforms = Completer<List<OnlinePlatform>>();
    final client = _SearchPageOnlineApiClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(platformsFuture: platforms.future, client: client),
    );
    final input = find.byType(TextField);
    await tester.enterText(input, '');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.enterText(input, 'New keyword');
    platforms.complete(_searchPlatforms);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(input).controller!.text, 'New keyword');
    expect(client.comprehensiveSearchCallCount, 0);
  });

  testWidgets('an off-screen result does not rebuild visible results', (
    tester,
  ) async {
    final client = _DelayedSearchClient();
    await tester.pumpWidget(
      _buildOnlineSearchApp(initialKeyword: 'Love', client: client),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Taylor');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final results = find.byType(OnlineSearchResultPage);
    final visible = tester.widget<OnlineSearchResultPage>(results);
    expect(visible.comprehensiveResult?.keyword, 'Taylor');

    client.result.complete(
      const OnlineComprehensiveSearchResult(
        keyword: 'Love',
        song: OnlineComprehensiveSearchSection(items: [_searchSong]),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<OnlineSearchResultPage>(results), same(visible));
  });
}

class _DelayedSearchClient extends _SearchPageOnlineApiClient {
  final result = Completer<OnlineComprehensiveSearchResult>();
  @override
  Future<OnlineComprehensiveSearchResult> comprehensiveSearch({
    required String keyword,
    required String platform,
  }) => keyword == 'Love'
      ? result.future
      : super.comprehensiveSearch(keyword: keyword, platform: platform);
}

class _RecoveringSearchClient extends _SearchPageOnlineApiClient {
  int attempts = 0;
  @override
  Future<OnlineComprehensiveSearchResult> comprehensiveSearch({
    required String keyword,
    required String platform,
  }) {
    if (++attempts == 1) throw StateError('private transport details');
    return super.comprehensiveSearch(keyword: keyword, platform: platform);
  }
}

class _RecoveringPageClient extends _SearchPageOnlineApiClient {
  final pages = <int>[];
  void _check(int pageIndex) {
    pages.add(pageIndex);
    if (pages.length == 2) {
      throw DioException(
        requestOptions: RequestOptions(path: '/search'),
        type: DioExceptionType.connectionError,
      );
    }
  }

  @override
  Future<OnlineSearchPageResult<SearchSongInfo>> searchSongs({
    required String keyword,
    required String platform,
    int pageIndex = 1,
    int pageSize = 30,
  }) async {
    _check(pageIndex);
    return OnlineSearchPageResult(
      platform: platform,
      keyword: keyword,
      items: [_searchSongForPage(pageIndex)],
      pageIndex: pageIndex,
      pageSize: pageSize,
      totalCount: 2,
      hasMore: pageIndex == 1,
    );
  }

  @override
  Future<OnlineSearchPageResult<Map<String, dynamic>>> searchMusic({
    required String keyword,
    required String platform,
    required String type,
    int pageIndex = 1,
    int pageSize = 30,
  }) async {
    _check(pageIndex);
    return OnlineSearchPageResult(
      platform: platform,
      keyword: keyword,
      items: [
        {
          'id': '$pageIndex',
          'name': 'Playlist $pageIndex',
          'platform': platform,
        },
      ],
      pageIndex: pageIndex,
      pageSize: pageSize,
      totalCount: 2,
      hasMore: pageIndex == 1,
    );
  }
}

Widget _buildOnlineSearchApp({
  String? initialKeyword,
  ThemeData? theme,
  String? initialType,
  GoRouter? router,
  OnlineApiClient? client,
  Future<List<OnlinePlatform>>? platformsFuture,
  SearchDefaultPlaceholderController Function()? placeholderControllerFactory,
}) {
  return ProviderScope(
    overrides: [
      appConfigProvider.overrideWith(_TestAppConfigController.new),
      playerControllerProvider.overrideWith(_MiniPlayerTestController.new),
      onlinePlatformsProvider.overrideWith(
        () => _SearchPlatformsController(platformsFuture),
      ),
      onlineApiClientProvider.overrideWithValue(
        client ?? _SearchPageOnlineApiClient(),
      ),
      searchHistoryDataSourceProvider.overrideWithValue(
        const _SearchHistoryDataSourceStub(),
      ),
      searchDefaultPlaceholderProvider.overrideWith(
        placeholderControllerFactory ??
            _StaticSearchDefaultPlaceholderController.new,
      ),
    ],
    child: router != null
        ? MaterialApp.router(routerConfig: router, theme: theme)
        : MaterialApp(
            theme: theme ?? AppTheme.light(citySoundCreatorSkin()),
            home: OnlineSearchPage(
              platform: 'qq',
              initialKeyword: initialKeyword,
              initialType: initialType,
            ),
          ),
  );
}

class _TestAppConfigController extends AppConfigController {
  @override
  AppConfigState build() {
    return AppConfigState.initial.copyWith(localeCode: 'en');
  }
}

class _MiniPlayerTestController extends PlayerController {
  @override
  PlayerPlaybackState build() {
    return PlayerPlaybackState.initial(const <PlayerTrack>[
      PlayerTrack(
        id: 'song-1',
        title: '测试歌曲',
        artist: '测试歌手',
        album: '测试专辑',
        platform: 'qq',
        links: <LinkInfo>[
          LinkInfo(
            name: 'SQ',
            quality: 500,
            format: 'mp3',
            size: '3145728',
            url: 'https://example.com/song-1.mp3',
          ),
        ],
      ),
    ]);
  }

  @override
  Future<void> initialize() async {}
}

class _SearchPlatformsController extends OnlinePlatformsController {
  _SearchPlatformsController([this.platformsFuture]);

  final Future<List<OnlinePlatform>>? platformsFuture;

  @override
  Future<List<OnlinePlatform>> build() async {
    return platformsFuture ?? _searchPlatforms;
  }
}

OnlinePlatform _searchPlatform(String id, BigInt flags, {int status = 1}) {
  return OnlinePlatform(
    id: id,
    name: id,
    shortName: id,
    status: status,
    featureSupportFlag: flags,
  );
}

final _searchPlatforms = <OnlinePlatform>[
  OnlinePlatform(
    id: 'qq',
    name: 'QQ音乐',
    shortName: 'QQ',
    status: 1,
    featureSupportFlag:
        PlatformFeatureSupportFlag.getSearchHotkey |
        PlatformFeatureSupportFlag.comprehensiveSearch |
        PlatformFeatureSupportFlag.searchSong |
        PlatformFeatureSupportFlag.searchSinger |
        PlatformFeatureSupportFlag.searchPlaylist,
  ),
];

final _lyricSearchPlatform = OnlinePlatform(
  id: 'qq',
  name: 'QQ音乐',
  shortName: 'QQ',
  status: 1,
  featureSupportFlag:
      _searchPlatforms.single.featureSupportFlag |
      PlatformFeatureSupportFlag.searchLyricSong,
);

final _suggestPlatforms = [
  OnlinePlatform(
    id: 'qq',
    name: 'QQ音乐',
    shortName: 'QQ',
    status: 1,
    featureSupportFlag:
        _searchPlatforms.single.featureSupportFlag |
        PlatformFeatureSupportFlag.getSearchSuggest,
  ),
];

class _PendingSuggestionsClient extends _SearchPageOnlineApiClient {
  final requests = <Completer<List<String>>>[];

  @override
  Future<List<String>> fetchSearchSuggestions({
    required String keyword,
    String? platform,
  }) {
    final request = Completer<List<String>>();
    requests.add(request);
    return request.future;
  }
}

class _SearchPageOnlineApiClient extends OnlineApiClient {
  _SearchPageOnlineApiClient() : super(Dio());

  int comprehensiveSearchCallCount = 0;
  int lyricSearchCallCount = 0;
  final searchedTypes = <String>[];
  final songSearchPlatforms = <String>[];

  @override
  Future<List<String>> fetchHotKeywords({String? platform}) async {
    return const <String>['平台热词'];
  }

  @override
  Future<List<SearchDefaultEntry>> fetchDefaultKeywords({
    String? platform,
    bool silentErrorMessage = false,
  }) async {
    return const <SearchDefaultEntry>[
      SearchDefaultEntry(key: '周杰伦', description: '稻香'),
    ];
  }

  @override
  Future<OnlineComprehensiveSearchResult> comprehensiveSearch({
    required String keyword,
    required String platform,
  }) async {
    comprehensiveSearchCallCount += 1;
    return OnlineComprehensiveSearchResult(
      keyword: keyword,
      artist: OnlineComprehensiveSearchSection(
        items: const <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'artist-1',
            'platform': 'qq',
            'name': 'Taylor Swift',
            'cover': '',
            'song_count': 10,
            'album_count': 5,
            'mv_count': 1,
          },
        ],
      ),
      song: const OnlineComprehensiveSearchSection<SearchSongInfo>(
        items: <SearchSongInfo>[_searchSong],
      ),
    );
  }

  @override
  Future<OnlineSearchPageResult<Map<String, dynamic>>> searchMusic({
    required String keyword,
    required String platform,
    required String type,
    int pageIndex = 1,
    int pageSize = 30,
  }) async {
    searchedTypes.add(type);
    return OnlineSearchPageResult<Map<String, dynamic>>(
      platform: platform,
      keyword: keyword,
      items: const <Map<String, dynamic>>[],
      pageIndex: pageIndex,
      pageSize: pageSize,
      totalCount: 0,
      hasMore: false,
    );
  }

  @override
  Future<OnlineSearchPageResult<SearchSongInfo>> searchSongs({
    required String keyword,
    required String platform,
    int pageIndex = 1,
    int pageSize = 30,
  }) async {
    songSearchPlatforms.add(platform);
    return OnlineSearchPageResult<SearchSongInfo>(
      platform: platform,
      keyword: keyword,
      items: const <SearchSongInfo>[_searchSong],
      pageIndex: pageIndex,
      pageSize: pageSize,
      totalCount: 1,
      hasMore: false,
    );
  }

  @override
  Future<OnlineSearchPageResult<SearchSongInfo>> searchLyricSong({
    required String keyword,
    required String platform,
    int pageIndex = 1,
    int pageSize = 30,
  }) async {
    lyricSearchCallCount += 1;
    return OnlineSearchPageResult<SearchSongInfo>(
      platform: platform,
      keyword: keyword,
      items: const <SearchSongInfo>[_searchSong],
      pageIndex: pageIndex,
      pageSize: pageSize,
      totalCount: 1,
      hasMore: false,
    );
  }
}

class _PagingSearchPageOnlineApiClient extends _SearchPageOnlineApiClient {
  final List<int> requestedLyricPages = <int>[];

  @override
  Future<OnlineSearchPageResult<SearchSongInfo>> searchLyricSong({
    required String keyword,
    required String platform,
    int pageIndex = 1,
    int pageSize = 30,
  }) async {
    requestedLyricPages.add(pageIndex);
    if (pageIndex == 1) {
      return OnlineSearchPageResult<SearchSongInfo>(
        platform: platform,
        keyword: keyword,
        items: List<SearchSongInfo>.generate(
          10,
          (index) => _searchSongForPage(index + 1),
        ),
        pageIndex: 3,
        pageSize: pageSize,
        totalCount: 11,
        hasMore: true,
      );
    }
    return OnlineSearchPageResult<SearchSongInfo>(
      platform: platform,
      keyword: keyword,
      items: <SearchSongInfo>[_searchSongForPage(11)],
      pageIndex: 4,
      pageSize: pageSize,
      totalCount: 11,
      hasMore: false,
    );
  }
}

class _RefreshingSearchPageOnlineApiClient extends _SearchPageOnlineApiClient {
  final pages = <int>[];
  final secondPage = Completer<OnlineSearchPageResult<SearchSongInfo>>();

  OnlineSearchPageResult<SearchSongInfo> page(
    int pageIndex,
    List<int> songIndices,
    bool hasMore,
  ) => OnlineSearchPageResult<SearchSongInfo>(
    platform: 'qq',
    keyword: 'Love',
    items: songIndices.map(_searchSongForPage).toList(),
    pageIndex: pageIndex,
    pageSize: 30,
    totalCount: 11,
    hasMore: hasMore,
  );

  @override
  Future<OnlineSearchPageResult<SearchSongInfo>> searchLyricSong({
    required String keyword,
    required String platform,
    int pageIndex = 1,
    int pageSize = 30,
  }) async {
    pages.add(pageIndex);
    if (pageIndex == 2) return secondPage.future;
    if (pages.length == 1) {
      return page(1, List.generate(10, (index) => index + 1), true);
    }
    return page(1, [99], false);
  }
}

SearchSongInfo _searchSongForPage(int index) {
  return SearchSongInfo(
    song: SongInfo(
      name: '分页歌曲 $index',
      subtitle: '',
      id: 'page-song-$index',
      duration: 180,
      mvId: '',
      album: const SongInfoAlbumInfo(id: 'album-1', name: '分页专辑'),
      artists: const <SongInfoArtistInfo>[
        SongInfoArtistInfo(id: 'artist-1', name: '分页歌手'),
      ],
      links: const <LinkInfo>[],
      platform: 'qq',
      cover: '',
    ),
    sublist: const <SearchSongInfo>[],
    originalType: 0,
    lyricSnippet: '分页歌词 $index',
    lyric: '',
    matchedKeywords: const <String>['分页'],
  );
}

const _searchSong = SearchSongInfo(
  song: SongInfo(
    name: 'Love Story',
    subtitle: '',
    id: 'song-1',
    duration: 235,
    mvId: '',
    album: SongInfoAlbumInfo(id: 'album-1', name: 'Fearless'),
    artists: <SongInfoArtistInfo>[
      SongInfoArtistInfo(id: 'artist-1', name: 'Taylor Swift'),
    ],
    links: <LinkInfo>[],
    platform: 'qq',
    cover: '',
  ),
  sublist: <SearchSongInfo>[],
  originalType: 0,
  lyricSnippet: 'Love Story',
  lyric: 'We were both young when I first saw you',
  matchedKeywords: <String>['Love'],
);

class _SearchHistoryDataSourceStub extends SearchHistoryDataSource {
  const _SearchHistoryDataSourceStub();

  @override
  Future<List<String>> listKeywords() async {
    return const <String>['周杰伦'];
  }

  @override
  Future<List<String>> appendKeyword(String keyword) async {
    return <String>[keyword];
  }

  @override
  Future<void> clearKeywords() async {}
}

class _StaticSearchDefaultPlaceholderController
    extends SearchDefaultPlaceholderController {
  @override
  SearchDefaultPlaceholderState build() {
    return const SearchDefaultPlaceholderState(
      entries: <SearchDefaultEntry>[
        SearchDefaultEntry(key: '周杰伦', description: '稻香'),
      ],
      currentIndex: 0,
    );
  }

  void show(SearchDefaultEntry entry) {
    state = SearchDefaultPlaceholderState(
      entries: <SearchDefaultEntry>[entry],
      currentIndex: 0,
    );
  }
}
