import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';
import 'package:he_music_flutter/shared/widgets/online_song_list_item.dart';
import 'package:he_music_flutter/shared/widgets/song_detail_scroll_view.dart';
import 'package:he_music_flutter/shared/song/widgets/song_info_list_section.dart';

const _playbackClearance = 104.0;
final _locate = find.text('Locate current song');

void main() {
  testWidgets('locate needs a loaded, offscreen song and recent user scroll', (
    tester,
  ) async {
    final songs = List.generate(40, _song);
    final player = await _pumpList(tester, songs, current: songs[30]);
    final inner = tester
        .state<NestedScrollViewState>(find.byType(NestedScrollView))
        .innerController;

    expect(_locate, findsNothing);
    inner.jumpTo(120);
    await tester.pumpAndSettle();
    expect(
      _locate,
      findsNothing,
      reason: 'a programmatic scroll is not user input',
    );
    tester
        .state<NestedScrollViewState>(find.byType(NestedScrollView))
        .outerController
        .jumpTo(0);
    await tester.pumpAndSettle();

    player.play(songs.first);
    await _dragList(tester, -55);
    expect(_row(songs.first), findsOneWidget);
    expect(
      _locate,
      findsNothing,
      reason: 'a partially visible row counts as visible',
    );

    player.play(_song(100));
    await _dragList(tester, -340);
    expect(
      _locate,
      findsNothing,
      reason: 'the current track has not been loaded',
    );

    player.play(songs[30]);
    await tester.pumpAndSettle();
    expect(
      _locate,
      findsOneWidget,
      reason: 'track identity updates without another drag',
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(
      _locate,
      findsNothing,
      reason: 'the dwell expires after rolling stops',
    );
  });

  testWidgets(
    'locate reveals the precise far row and never requests the next page',
    (tester) async {
      // Keep the short layouts near the origin and change line wrapping halfway
      // down so an offset calculated from the first viewport alone isn't enough.
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final songs = List.generate(
        640,
        (index) => _song(index, long: index > 310),
      );
      songs[5] = _song(639, title: 'other platform', platform: 'kg');
      var pageRequests = 0;
      final player = await _pumpList(
        tester,
        songs,
        current: songs.last,
        onLoadMore: () async => pageRequests++,
        uiStyle: AppUiStyle.cupertino,
        reduceMotion: true,
      );

      await _dragList(tester, -180);
      expect(_locate.hitTestable(), findsOneWidget);
      expect(
        find.ancestor(of: _locate, matching: find.byType(CupertinoButton)),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(_locate).dy,
        lessThan(700 - _playbackClearance),
      );
      expect(_row(songs.last), findsNothing);
      await tester.tap(_locate);
      await tester.pumpAndSettle();

      expect(_row(songs.last).hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(_row(songs.last)).dy,
        lessThanOrEqualTo(700 - _playbackClearance + 0.1),
      );
      expect(
        tester.widget<OnlineSongListItem>(_row(songs.last)).isCurrent,
        isTrue,
      );
      expect(_locate, findsNothing);
      expect(pageRequests, 0);

      // The next user scroll can locate index zero, even from the other end.
      player.play(songs.first);
      await _dragList(tester, 250);
      expect(_locate.hitTestable(), findsOneWidget);
      await tester.tap(_locate);
      await tester.pumpAndSettle();
      expect(_row(songs.first).hitTestable(), findsOneWidget);
      expect(
        tester.widget<OnlineSongListItem>(_row(songs.first)).isCurrent,
        isTrue,
      );
    },
  );

  testWidgets('Material locate reveals a row obscured by the pinned header', (
    tester,
  ) async {
    final songs = List.generate(40, _song);
    final player = await _pumpList(tester, songs, current: songs.first);
    await _dragList(tester, -195);

    final header = tester.getRect(find.byType(AppBar));
    // The row is still laid out, but no part of it is visible below the header.
    expect(
      tester.getBottomLeft(_row(songs.first)).dy,
      lessThanOrEqualTo(header.bottom),
    );
    expect(_locate.hitTestable(), findsOneWidget);
    expect(
      find.ancestor(of: _locate, matching: find.bySubtype<FilledButton>()),
      findsOneWidget,
    );

    // Changing to a visible song hides the button without another gesture.
    player.play(songs[3]);
    await tester.pumpAndSettle();
    expect(_row(songs[3]).hitTestable(), findsOneWidget);
    expect(_locate, findsNothing);
    player.play(songs.first);
    await tester.pumpAndSettle();
    await tester.tap(_locate);
    await tester.pumpAndSettle();

    expect(_row(songs.first).hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(_row(songs.first)).dy,
      greaterThanOrEqualTo(header.bottom),
    );
    expect(_locate, findsNothing);
  });

  testWidgets('locate does not offer an ambiguous duplicate occurrence', (
    tester,
  ) async {
    final songs = List.generate(30, _song);
    songs[25] = _song(29, title: 'same track earlier in the list');
    await _pumpList(tester, songs, current: songs.last);
    await _dragList(tester, -250);
    expect(_locate, findsNothing);
  });
}

Future<void> _dragList(WidgetTester tester, double dy) async {
  await tester.timedDrag(
    find.byType(ListView),
    Offset(0, dy),
    const Duration(milliseconds: 600),
  );
  await tester.pumpAndSettle();
}

Finder _row(SongInfo song) => find.byWidgetPredicate(
  (widget) => widget is OnlineSongListItem && identical(widget.song, song),
);

Future<_Player> _pumpList(
  WidgetTester tester,
  List<SongInfo> songs, {
  required SongInfo current,
  Future<void> Function()? onLoadMore,
  AppUiStyle uiStyle = AppUiStyle.material,
  bool reduceMotion = false,
}) async {
  final player = _Player(current);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWith(_Config.new),
        playerControllerProvider.overrideWith(() => player),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: [AppUiTheme(style: uiStyle)]),
        home: Builder(
          builder: (context) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                padding: const EdgeInsets.only(bottom: _playbackClearance),
                disableAnimations: reduceMotion,
                textScaler: TextScaler.linear(reduceMotion ? 1.45 : 1),
              ),
              child: Scaffold(
                body: SongDetailScrollView(
                  headerSliverBuilder: (_, _) => const [
                    SliverToBoxAdapter(child: SizedBox(height: 100)),
                    SliverAppBar(
                      primary: false,
                      pinned: true,
                      title: Text('Playlist'),
                    ),
                  ],
                  body: SongInfoListSection(
                    songs: songs,
                    enableLocateCurrent: true,
                    enablePaging: onLoadMore != null,
                    hasMore: onLoadMore != null,
                    onLoadMore: onLoadMore,
                    resolveSongCover: (_) => '',
                    resolvePlatformId: (song) => song.platform,
                    onTapSong: (_, _, _) {},
                    onLikeSong: (_) {},
                    onMoreSong: (_, _) {},
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return player;
}

SongInfo _song(
  int index, {
  String? title,
  String platform = 'qq',
  bool long = false,
}) => SongInfo(
  name:
      title ??
      (long
          ? 'Long title for wrapping around two lines: song $index'
          : 'Song $index'),
  subtitle: '',
  id: 'song-$index',
  duration: 180,
  mvId: '',
  album: const SongInfoAlbumInfo(name: '', id: ''),
  artists: const <SongInfoArtistInfo>[],
  links: const <LinkInfo>[],
  platform: platform,
  cover: '',
);

class _Config extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial.copyWith(localeCode: 'en');
}

class _Player extends PlayerController {
  _Player(this.initialSong);

  final SongInfo initialSong;

  @override
  PlayerPlaybackState build() =>
      PlayerPlaybackState.initial([_track(initialSong)]);

  void play(SongInfo song) => state = state.copyWith(queue: [_track(song)]);

  PlayerTrack _track(SongInfo song) =>
      PlayerTrack(id: song.id, title: song.title, platform: song.platform);
}
