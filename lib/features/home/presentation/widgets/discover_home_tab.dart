import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import '../../../../app/theme/app_ui_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/app_message_service.dart';
import '../../../../app/config/app_config_controller.dart';
import '../../../../app/config/app_config_state.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../app/theme/skin/app_skin_background.dart';
import '../../../../app/theme/skin/app_skin_icon.dart';
import '../../../../app/theme/skin/app_skin_models.dart';
import '../../../../shared/layout/adaptive_media_grid_spec.dart';
import '../../../../shared/helpers/song_artist_navigation_helper.dart';
import '../../../../shared/helpers/album_id_helper.dart';
import '../../../../shared/helpers/platform_label_helper.dart';
import '../../../../shared/helpers/root_route_navigation_helper.dart';
import '../../../../shared/helpers/song_detail_navigation_helper.dart';
import '../../../../shared/song/actions/user_playlist_song_action_helper.dart';
import '../../../../shared/constants/layout_tokens.dart';
import '../../../../shared/models/he_music_models.dart';
import '../../../../shared/utils/favorite_song_key.dart';
import '../../../../shared/widgets/song_actions_sheet.dart';
import '../../../../shared/widgets/app_refreshable_scroll_view.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/scroll_to_top_overlay.dart';
import '../../../../shared/utils/cover_resolver.dart';
import '../../../../shared/utils/share_link_builder.dart';
import '../../domain/entities/home_page_section.dart';
import '../../domain/entities/home_page_state.dart';
import '../providers/home_page_providers.dart';
import '../../../my/presentation/providers/favorite_song_status_providers.dart';
import '../../../download/domain/entities/download_task.dart';
import '../../../download/presentation/providers/download_providers.dart';
import '../../../download/presentation/widgets/download_quality_sheet.dart';
import '../../../player/domain/entities/player_track.dart';
import '../../../player/domain/entities/player_quality_option.dart';
import '../../../player/presentation/providers/player_providers.dart';
import '../../../online/domain/entities/online_platform.dart';
import '../../../online/presentation/providers/online_providers.dart';
import '../../../online/presentation/widgets/online_platform_status_banner.dart';
import '../../../radio/presentation/helpers/radio_playback_helper.dart';
import 'home_sections.dart';
import 'home_search_field.dart';

const _entries = <_DiscoverEntry>[
  _DiscoverEntry(
    type: _DiscoverEntryType.ranking,
    iconRole: AppSkinIconRole.homeRanking,
    titleKey: 'home.entry.ranking',
  ),
  _DiscoverEntry(
    type: _DiscoverEntryType.playlist,
    iconRole: AppSkinIconRole.homePlaylist,
    titleKey: 'home.entry.playlist',
  ),
  _DiscoverEntry(
    type: _DiscoverEntryType.artist,
    iconRole: AppSkinIconRole.homeArtist,
    titleKey: 'home.entry.artist',
  ),
  _DiscoverEntry(
    type: _DiscoverEntryType.video,
    iconRole: AppSkinIconRole.homeVideo,
    titleKey: 'home.entry.video',
  ),
  _DiscoverEntry(
    type: _DiscoverEntryType.radio,
    iconRole: AppSkinIconRole.homeRadio,
    titleKey: 'home.entry.radio',
  ),
];

enum _DiscoverEntryType { ranking, playlist, artist, video, radio }

const Duration _homeSearchAnimationDuration = Duration(milliseconds: 220);

/// Clip scrolling content below the floating search row without changing layout.
class _HomeSearchContentClipper extends CustomClipper<Rect> {
  const _HomeSearchContentClipper(this.topInset);

  final double topInset;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    0,
    topInset.clamp(0.0, size.height),
    size.width,
    size.height,
  );

  @override
  bool shouldReclip(_HomeSearchContentClipper oldClipper) =>
      oldClipper.topInset != topInset;
}

List<OnlinePlatform> _platformsForPage(
  List<OnlinePlatform> platforms,
  HomePageKind page,
) {
  final flag = page == HomePageKind.recommend
      ? PlatformFeatureSupportFlag.getRecommendPage
      : PlatformFeatureSupportFlag.getDiscoverPage;
  return platforms
      .where((platform) => platform.available && platform.supports(flag))
      .toList(growable: false);
}

List<HomePageKind> _availablePages(List<OnlinePlatform> platforms) {
  return <HomePageKind>[
    if (_platformsForPage(platforms, HomePageKind.recommend).isNotEmpty)
      HomePageKind.recommend,
    if (_platformsForPage(platforms, HomePageKind.discover).isNotEmpty)
      HomePageKind.discover,
  ];
}

bool _isCurrentHomeSong({
  required String currentTrackId,
  required String currentTrackPlatform,
  required SongInfo song,
}) {
  final songId = song.id.trim();
  if (currentTrackId.isEmpty || songId.isEmpty || currentTrackId != songId) {
    return false;
  }
  final songPlatform = song.platform.trim();
  return currentTrackPlatform.isEmpty ||
      songPlatform.isEmpty ||
      currentTrackPlatform == songPlatform;
}

class DiscoverHomeTab extends ConsumerStatefulWidget {
  const DiscoverHomeTab({super.key});

  @override
  ConsumerState<DiscoverHomeTab> createState() => _DiscoverHomeTabState();
}

class _DiscoverHomeTabState extends ConsumerState<DiscoverHomeTab> {
  late final PageController _pageController;
  late final Map<HomePageKind, ScrollController> _scrollControllers;
  final ValueNotifier<bool> _searchVisible = ValueNotifier<bool>(true);
  double get _searchHeight => HomeSearchField.heightFor(context) + 8;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _scrollControllers = <HomePageKind, ScrollController>{
      HomePageKind.recommend: ScrollController(),
      HomePageKind.discover: ScrollController(),
    };
    Future.microtask(() {
      if (mounted) {
        unawaited(ref.read(playerControllerProvider.notifier).initialize());
        unawaited(ref.read(homePageControllerProvider.notifier).initialize());
      }
    });
  }

  @override
  void dispose() {
    _searchVisible.dispose();
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appConfigProvider.select((config) => config.localeCode));
    final config = ref.read(appConfigProvider);
    final homePlatforms = ref.watch(
      homePageControllerProvider.select((state) => state.platforms),
    );
    final platformErrorMessage = ref.watch(
      homePageControllerProvider.select((state) => state.platformErrorMessage),
    );
    final globalPlatforms =
        ref.watch(onlinePlatformsProvider).value ?? const <OnlinePlatform>[];
    final homeController = ref.read(homePageControllerProvider.notifier);
    final availablePages = _availablePages(homePlatforms);
    return Stack(
      children: <Widget>[
        const Positioned.fill(child: _HomeBackground()),
        Column(
          children: <Widget>[
            SafeArea(
              bottom: false,
              child: availablePages.length > 1
                  ? Consumer(
                      builder: (context, ref, _) {
                        final selectedPage = ref.watch(
                          homePageControllerProvider.select(
                            (state) => state.selectedPage,
                          ),
                        );
                        return _HomePageTabs(
                          pages: availablePages,
                          selectedPage: selectedPage,
                          config: config,
                          onSelected: (page) => _selectPage(
                            page: page,
                            availablePages: availablePages,
                          ),
                        );
                      },
                    )
                  : const SizedBox(height: 8),
            ),
            const OnlinePlatformStatusBanner(),
            Expanded(
              child: availablePages.isEmpty
                  ? platformErrorMessage == null
                        ? const Center(
                            child: SizedBox.square(
                              key: ValueKey<String>('home-platform-loading'),
                              dimension: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            ),
                          )
                        : _HomePlatformError(
                            message: platformErrorMessage,
                            retryText: AppI18n.t(config, 'home.retry'),
                            onRetry: homeController.retryPlatforms,
                          )
                  : NotificationListener<ScrollNotification>(
                      onNotification: _handleContentScrollNotification,
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.hardEdge,
                        children: <Widget>[
                          ValueListenableBuilder<bool>(
                            valueListenable: _searchVisible,
                            child: PageView(
                              controller: _pageController,
                              onPageChanged: (index) {
                                if (index >= 0 &&
                                    index < availablePages.length) {
                                  final page = availablePages[index];
                                  unawaited(homeController.selectPage(page));
                                }
                              },
                              children: availablePages
                                  .map(
                                    (page) => _buildContentPage(
                                      page: page,
                                      config: config,
                                      homePlatforms: homePlatforms,
                                      globalPlatforms: globalPlatforms,
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                            builder: (context, visible, child) =>
                                TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    begin: _searchHeight,
                                    end: visible ? _searchHeight : 0,
                                  ),
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : _homeSearchAnimationDuration,
                                  curve: Curves.easeOutCubic,
                                  child: child,
                                  builder: (context, inset, child) => ClipRect(
                                    key: const ValueKey<String>(
                                      'home-content-search-clearance',
                                    ),
                                    clipper: _HomeSearchContentClipper(inset),
                                    child: child,
                                  ),
                                ),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: _searchHeight,
                            child: ClipRect(
                              key: const ValueKey<String>('home-search-clip'),
                              child: ValueListenableBuilder<bool>(
                                valueListenable: _searchVisible,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    LayoutTokens.compactPageGutter,
                                    2,
                                    LayoutTokens.compactPageGutter,
                                    6,
                                  ),
                                  child: Consumer(
                                    builder: (context, ref, _) {
                                      final selectedPlatformId = ref.watch(
                                        homePageControllerProvider.select(
                                          (state) => state
                                              .contentFor(state.selectedPage)
                                              .selectedPlatformId,
                                        ),
                                      );
                                      return _HomeSearchActions(
                                        config: config,
                                        onSearchTap: () => _openSearchPage(
                                          context: context,
                                          config: config,
                                          platformId: selectedPlatformId ?? '',
                                        ),
                                        onParseUrl: () => context.push(
                                          AppRoutes.parseSourceUrl,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                builder: (context, visible, child) {
                                  return IgnorePointer(
                                    ignoring: !visible,
                                    child: AnimatedSlide(
                                      duration:
                                          MediaQuery.disableAnimationsOf(
                                            context,
                                          )
                                          ? Duration.zero
                                          : _homeSearchAnimationDuration,
                                      curve: Curves.easeOutCubic,
                                      offset: visible
                                          ? Offset.zero
                                          : const Offset(0, -1),
                                      child: child,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildContentPage({
    required HomePageKind page,
    required AppConfigState config,
    required List<OnlinePlatform> homePlatforms,
    required List<OnlinePlatform> globalPlatforms,
  }) {
    final platformChips = _platformsForPage(homePlatforms, page)
        .map(
          (platform) =>
              _PlatformChipData(id: platform.id, label: platform.shortName),
        )
        .toList(growable: false);
    return Consumer(
      builder: (context, pageRef, _) {
        final content = pageRef.watch(
          homePageControllerProvider.select((state) => state.contentFor(page)),
        );
        final selectedPlatformId = content.selectedPlatformId ?? '';
        final homeController = pageRef.read(
          homePageControllerProvider.notifier,
        );
        return LayoutBuilder(
          key: PageStorageKey<String>('home-${page.name}'),
          builder: (context, constraints) {
            final gridWidth =
                constraints.maxWidth - LayoutTokens.compactPageGutter * 2;
            final gridSpec = resolveAdaptiveMediaGridSpec(maxWidth: gridWidth);
            final quickEntryGridSpec = resolveHomeQuickEntryGridSpec(
              maxWidth: gridWidth,
            );
            return ScrollToTopOverlay(
              controller: _scrollControllers[page]!,
              child: AppRefreshableScrollView(
                onRefresh: () async {
                  final error = await homeController.refresh();
                  if (error != null && mounted) {
                    AppMessageService.showError(error);
                  }
                },
                cupertinoRefreshIndicatorTopPadding: _searchHeight,
                controller: _scrollControllers[page],
                slivers: <Widget>[
                  SliverToBoxAdapter(child: SizedBox(height: _searchHeight)),
                  if (page == HomePageKind.discover)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        LayoutTokens.compactPageGutter,
                        8,
                        LayoutTokens.compactPageGutter,
                        0,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _EntryRow(
                          config: config,
                          onTapEntry: (entry) => _openEntry(
                            context: context,
                            config: config,
                            platformId: selectedPlatformId,
                            entry: entry,
                          ),
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
                  SliverToBoxAdapter(
                    child: _PlatformBar(
                      selectedPlatformId: content.selectedPlatformId,
                      onSelected: homeController.selectPlatform,
                      chips: platformChips,
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 12)),
                  ...buildHomeSectionSlivers(
                    state: content,
                    gridSpec: gridSpec,
                    quickEntryGridSpec: quickEntryGridSpec,
                    loadingText: AppI18n.t(config, 'home.loading'),
                    emptyText: AppI18n.t(
                      config,
                      page == HomePageKind.recommend
                          ? 'home.recommend.empty'
                          : 'home.empty',
                    ),
                    retryText: AppI18n.t(config, 'home.retry'),
                    onRetry: homeController.retry,
                    sectionActionOf: (section) => _buildSectionAction(
                      context: context,
                      config: config,
                      sectionType: section.sectionType,
                      selectedPlatformId: selectedPlatformId,
                    ),
                    onTapSong: (songs, index) => _playDiscoverSong(
                      context: context,
                      ref: pageRef,
                      songs: songs,
                      startIndex: index,
                    ),
                    onTapAlbum: (album) => context.pushAlbumDetail(
                      id: album.id,
                      platform: album.platform,
                      title: album.name,
                    ),
                    onTapPlaylist: (playlist) => context.pushPlaylistDetail(
                      id: playlist.id,
                      platform: playlist.platform,
                      title: playlist.name,
                    ),
                    onTapMv: (mv) => _openDiscoverDetailPage(
                      context: context,
                      path: AppRoutes.videoDetail,
                      id: mv.id,
                      platform: mv.platform,
                      title: mv.name,
                    ),
                    onTapArtist: (artist) => _openDiscoverDetailPage(
                      context: context,
                      path: AppRoutes.artistDetail,
                      id: artist.id,
                      platform: artist.platform,
                      title: artist.name,
                    ),
                    onTapRanking: (ranking) => _openDiscoverDetailPage(
                      context: context,
                      path: AppRoutes.rankingDetail,
                      id: ranking.id,
                      platform: ranking.platform,
                      title: ranking.name,
                    ),
                    onTapRadio: (radio) => handleRadioPlayback(pageRef, radio),
                    onTapEntry: (entry) => _openPageEntry(
                      context: context,
                      config: config,
                      platformId: selectedPlatformId,
                      entry: entry,
                    ),
                    onMoreSong: (song) => _showDiscoverSongActions(
                      context: context,
                      ref: pageRef,
                      song: song,
                    ),
                    buildSongStatus: (context, song, builder) {
                      final platform = song.platform.isEmpty
                          ? selectedPlatformId
                          : song.platform;
                      final favoriteKey = buildFavoriteSongKey(
                        songId: song.id,
                        platform: platform,
                      );
                      return Consumer(
                        builder: (context, ref, _) {
                          final isLiked = ref.watch(
                            favoriteSongStatusProvider.select(
                              (state) => state.songKeys.contains(favoriteKey),
                            ),
                          );
                          final isCurrent = ref.watch(
                            playerControllerProvider.select(
                              (state) => _isCurrentHomeSong(
                                currentTrackId:
                                    state.displayTrack?.id.trim() ?? '',
                                currentTrackPlatform:
                                    (state.displayTrack?.platform ?? '').trim(),
                                song: song,
                              ),
                            ),
                          );
                          return builder(isLiked, isCurrent);
                        },
                      );
                    },
                    onLikeSong: (song) => _toggleSongFavorite(
                      ref: pageRef,
                      song: song,
                      fallbackPlatformId: selectedPlatformId,
                    ),
                    buildRadioStatus: (context, radio, builder) => Consumer(
                      builder: (context, ref, _) {
                        final selected = ref.watch(
                          playerControllerProvider.select(
                            (state) =>
                                state.isRadioMode &&
                                state.currentRadioId == radio.id &&
                                state.currentRadioPlatform == radio.platform,
                          ),
                        );
                        return builder(selected);
                      },
                    ),
                    buildEntryRadioStatus: (context, entry, builder) =>
                        Consumer(
                          builder: (context, ref, _) {
                            final selected = ref.watch(
                              playerControllerProvider.select(
                                (state) =>
                                    state.isRadioMode &&
                                    state.currentRadioId == entry.targetId &&
                                    state.currentRadioPlatform ==
                                        selectedPlatformId,
                              ),
                            );
                            return builder(selected);
                          },
                        ),
                    resolveSongCover: (song) => _resolveDiscoverSongCover(
                      config: config,
                      platforms: globalPlatforms,
                      platformId: content.selectedPlatformId,
                      song: song,
                    ),
                    resolveAlbumCover: (album) => _resolveDiscoverGridCover(
                      platforms: globalPlatforms,
                      selectedPlatformId: content.selectedPlatformId,
                      itemPlatformId: album.platform,
                      cover: album.cover,
                    ),
                    resolvePlaylistCover: (playlist) =>
                        _resolveDiscoverGridCover(
                          platforms: globalPlatforms,
                          selectedPlatformId: content.selectedPlatformId,
                          itemPlatformId: playlist.platform,
                          cover: playlist.cover,
                        ),
                    resolveMvCover: (mv) => _resolveDiscoverGridCover(
                      platforms: globalPlatforms,
                      selectedPlatformId: content.selectedPlatformId,
                      itemPlatformId: mv.platform,
                      cover: mv.cover,
                    ),
                    resolveArtistCover: (artist) => _resolveDiscoverGridCover(
                      platforms: globalPlatforms,
                      selectedPlatformId: content.selectedPlatformId,
                      itemPlatformId: artist.platform,
                      cover: artist.cover,
                    ),
                    resolveRadioCover: (radio) => _resolveDiscoverGridCover(
                      platforms: globalPlatforms,
                      selectedPlatformId: content.selectedPlatformId,
                      itemPlatformId: radio.platform,
                      cover: radio.cover,
                    ),
                  ),
                  if (page == HomePageKind.recommend && content.loadingMore)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                  if (page == HomePageKind.recommend &&
                      content.loadMoreErrorMessage != null)
                    SliverToBoxAdapter(
                      child: Center(
                        child: AppButton.text(
                          onPressed: homeController.loadMore,
                          child: Text(
                            AppI18n.t(config, 'common.load_more_failed_retry'),
                          ),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 20 + MediaQuery.paddingOf(context).bottom,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  bool _handleContentScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.horizontal) {
      if (notification is ScrollEndNotification) {
        _showSearchAfterPageSwitch();
      }
      return false;
    }
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }

    if (notification is UserScrollNotification) {
      switch (notification.direction) {
        case ScrollDirection.reverse:
          if (_isPastSearchHideOffset(notification.metrics)) {
            _searchVisible.value = false;
          }
          break;
        case ScrollDirection.forward:
          _searchVisible.value = true;
          break;
        case ScrollDirection.idle:
          break;
      }
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta > 0 && _isPastSearchHideOffset(notification.metrics)) {
        _searchVisible.value = false;
      } else if (delta < 0) {
        _searchVisible.value = true;
      }
    }

    if (ref.read(homePageControllerProvider).selectedPage ==
            HomePageKind.recommend &&
        notification.metrics.extentAfter <= 240) {
      unawaited(ref.read(homePageControllerProvider.notifier).loadMore());
    }
    return false;
  }

  bool _isPastSearchHideOffset(ScrollMetrics metrics) {
    return metrics.pixels - metrics.minScrollExtent >= _searchHeight + 8;
  }

  void _showSearchAfterPageSwitch() {
    _searchVisible.value = true;
  }

  void _selectPage({
    required HomePageKind page,
    required List<HomePageKind> availablePages,
  }) {
    final index = availablePages.indexOf(page);
    if (index < 0) {
      return;
    }
    unawaited(ref.read(homePageControllerProvider.notifier).selectPage(page));
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(index);
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _playDiscoverSong({
    required BuildContext context,
    required WidgetRef ref,
    required List<SongInfo> songs,
    required int startIndex,
  }) async {
    if (songs.isEmpty || startIndex < 0 || startIndex >= songs.length) {
      return;
    }
    final selectedPlatformId = ref
        .read(homePageControllerProvider)
        .contentFor(ref.read(homePageControllerProvider).selectedPage)
        .selectedPlatformId;
    final playerController = ref.read(playerControllerProvider.notifier);
    final config = ref.read(appConfigProvider);
    final platforms =
        ref.read(onlinePlatformsProvider).value ?? const <OnlinePlatform>[];
    try {
      PlayerTrack toTrack(SongInfo song) {
        final artworkUrl = _resolveDiscoverSongCover(
          config: config,
          platforms: platforms,
          platformId: selectedPlatformId,
          song: song,
          size: maxCoverSize,
        );
        return PlayerTrack(
          id: song.id,
          title: song.title,
          links: song.links,
          artist: song.artist,
          album: song.album?.name.trim().isEmpty ?? true
              ? null
              : song.album?.name,
          albumId: song.album?.id.trim().isEmpty ?? true
              ? null
              : song.album?.id,
          artists: song.artists,
          mvId: song.mvId,
          artworkUrl: artworkUrl.isEmpty ? null : artworkUrl,
          platform: selectedPlatformId,
          duration: song.duration > 0 ? Duration(seconds: song.duration) : null,
        );
      }

      if (config.keepQueueOnListSongTap) {
        await playerController.insertNextAndPlay(toTrack(songs[startIndex]));
        return;
      }
      final tracks = songs.map(toTrack).toList(growable: false);
      await playerController.replaceQueue(tracks, startIndex: startIndex);
    } catch (error) {
      AppMessageService.showError(
        AppI18n.format(
          ref.read(appConfigProvider),
          'detail.play_failed',
          <String, String>{'error': '$error'},
        ),
      );
    }
  }

  HomeSectionAction? _buildSectionAction({
    required BuildContext context,
    required AppConfigState config,
    required HomeSectionType sectionType,
    required String selectedPlatformId,
  }) {
    if (sectionType == HomeSectionType.newSongs) {
      return HomeSectionAction(
        label: AppI18n.t(config, 'common.more'),
        onTap: () => context.push(
          Uri(
            path: AppRoutes.newSong,
            queryParameters: <String, String>{
              if (selectedPlatformId.isNotEmpty) 'platform': selectedPlatformId,
            },
          ).toString(),
        ),
      );
    }
    if (sectionType == HomeSectionType.newAlbums) {
      return HomeSectionAction(
        label: AppI18n.t(config, 'common.more'),
        onTap: () => context.push(
          Uri(
            path: AppRoutes.newAlbum,
            queryParameters: <String, String>{
              if (selectedPlatformId.isNotEmpty) 'platform': selectedPlatformId,
            },
          ).toString(),
        ),
      );
    }
    if (sectionType == HomeSectionType.ranking) {
      return HomeSectionAction(
        label: AppI18n.t(config, 'common.more'),
        onTap: () => context.push(
          Uri(
            path: AppRoutes.rankingList,
            queryParameters: <String, String>{
              if (selectedPlatformId.isNotEmpty) 'platform': selectedPlatformId,
            },
          ).toString(),
        ),
      );
    }
    return null;
  }

  void _showDiscoverSongActions({
    required BuildContext context,
    required WidgetRef ref,
    required SongInfo song,
  }) {
    final config = ref.read(appConfigProvider);
    final platformId = ref
        .read(homePageControllerProvider)
        .contentFor(ref.read(homePageControllerProvider).selectedPage)
        .selectedPlatformId;
    if (platformId == null || platformId.trim().isEmpty) {
      AppMessageService.showWarning(
        AppI18n.t(config, 'home.platform_not_ready'),
      );
      return;
    }

    final title = song.title;
    final subtitle = song.artist;
    final albumId = song.album?.id.trim() ?? '';
    final albumTitle = song.album?.name.trim() ?? '';
    final platforms =
        ref.read(onlinePlatformsProvider).value ?? const <OnlinePlatform>[];
    final canViewAlbum =
        hasValidAlbumId(albumId) &&
        platformSupportsAlbumDetail(
          platformId: platformId,
          platforms: platforms,
        );
    final artistActionLabel =
        platformSupportsArtistDetail(
          platformId: platformId,
          platforms: platforms,
        )
        ? songArtistActionLabel(song.artists, localeCode: config.localeCode)
        : null;
    final sourceLabel = AppI18n.format(
      ref.read(appConfigProvider),
      'song.source',
      <String, String>{
        'platform': resolvePlatformLabel(platformId, platforms: platforms),
      },
    );
    final artworkUrl = _resolveDiscoverSongCover(
      config: config,
      platforms: platforms,
      platformId: platformId,
      song: song,
    );
    final playerArtworkUrl = _resolveDiscoverSongCover(
      config: config,
      platforms: platforms,
      platformId: platformId,
      song: song,
      size: maxCoverSize,
    );
    final qualities = buildDownloadQualityOptions(
      links: song.links,
      qualityDescriptions: _platformQualityDescriptions(
        platforms: platforms,
        platformId: platformId,
      ),
    );

    showSongActionsSheet(
      context: context,
      coverUrl: artworkUrl.isEmpty ? null : artworkUrl,
      title: title,
      subtitle: subtitle,
      duration: song.duration > 0 ? Duration(seconds: song.duration) : null,
      hasMv: song.hasMv,
      sourceLabel: sourceLabel,
      onPlay: () => unawaited(
        _playOnlineSongNow(
          ref: ref,
          songId: song.id,
          title: title,
          links: song.links,
          duration: song.duration,
          artist: subtitle,
          album: albumTitle.isEmpty ? null : albumTitle,
          albumId: albumId.isEmpty ? null : albumId,
          artists: song.artists,
          mvId: song.mvId,
          artworkUrl: playerArtworkUrl,
          platformId: platformId,
        ),
      ),
      onPlayNext: () => unawaited(
        _insertNextFromOnlineSong(
          ref: ref,
          songId: song.id,
          title: title,
          links: song.links,
          duration: song.duration,
          artist: subtitle,
          album: albumTitle.isEmpty ? null : albumTitle,
          albumId: albumId.isEmpty ? null : albumId,
          artists: song.artists,
          mvId: song.mvId,
          artworkUrl: playerArtworkUrl,
          platformId: platformId,
        ),
      ),
      onAddToPlaylist: () => unawaited(
        _appendFromOnlineSong(
          ref: ref,
          songId: song.id,
          title: title,
          links: song.links,
          duration: song.duration,
          artist: subtitle,
          album: albumTitle.isEmpty ? null : albumTitle,
          albumId: albumId.isEmpty ? null : albumId,
          artists: song.artists,
          mvId: song.mvId,
          artworkUrl: playerArtworkUrl,
          platformId: platformId,
        ),
      ),
      onAddToUserPlaylist: () => unawaited(
        addSingleSongToUserPlaylist(
          context: context,
          ref: ref,
          song: IdPlatformInfo(id: song.id, platform: platformId),
        ),
      ),
      onDownload: qualities.isEmpty
          ? null
          : () => unawaited(
              _downloadDiscoverSong(
                context: context,
                ref: ref,
                song: song,
                platformId: platformId,
                artworkUrl: artworkUrl.isEmpty ? null : artworkUrl,
                qualities: qualities,
              ),
            ),
      onWatchMv: () => _openDiscoverSongMvDetail(
        context: context,
        platformId: platformId,
        song: song,
      ),
      onViewComment:
          platformSupportsComments(platformId: platformId, platforms: platforms)
          ? () => _openSongComments(
              context: context,
              ref: ref,
              songId: song.id,
              platformId: platformId,
              title: title,
            )
          : null,
      onViewDetail:
          canOpenSongDetail(
            songId: song.id,
            platformId: platformId,
            platforms: platforms,
          )
          ? () => openSongDetailPage(
              context: context,
              songId: song.id,
              platformId: platformId,
              title: title,
            )
          : null,
      onViewSheetMusic:
          canListSongSheetMusic(
            songId: song.id,
            platformId: platformId,
            platforms: platforms,
          )
          ? () => openSongSheetMusicPage(
              context: context,
              songId: song.id,
              platformId: platformId,
              title: title,
            )
          : null,
      albumActionLabel: canViewAlbum
          ? AppI18n.t(config, 'player.action.view_album')
          : null,
      onViewAlbum: canViewAlbum
          ? () => _openAlbumDetail(
              context: context,
              albumId: albumId,
              platformId: platformId,
              albumTitle: albumTitle,
            )
          : null,
      artistActionLabel: artistActionLabel,
      onViewArtists: artistActionLabel == null
          ? null
          : () => unawaited(
              openSongArtistSelection(
                context: context,
                platformId: platformId,
                artists: song.artists,
              ),
            ),
      onCopySongName: () => unawaited(
        _copyText(
          context: context,
          value: title,
          successLabel: AppI18n.t(config, 'player.copy.name_done'),
        ),
      ),
      onCopySongShareLink: () => unawaited(
        _copyText(
          context: context,
          value: buildShareLink(
            type: 'song',
            platform: platformId,
            id: song.id,
          ),
          successLabel: AppI18n.t(config, 'player.copy.share_done'),
        ),
      ),
      onSearchSameName: () => _openSongSearch(
        context: context,
        platformId: platformId,
        keyword: title,
      ),
      onCopySongId: () => unawaited(
        _copyText(
          context: context,
          value: song.id,
          successLabel: AppI18n.t(config, 'player.copy.id_done'),
        ),
      ),
    );
  }

  Future<void> _toggleSongFavorite({
    required WidgetRef ref,
    required SongInfo song,
    required String fallbackPlatformId,
  }) async {
    final platform = song.platform.isEmpty ? fallbackPlatformId : song.platform;
    final liked = ref.read(
      favoriteSongStatusProvider.select(
        (state) => state.songKeys.contains(
          buildFavoriteSongKey(songId: song.id, platform: platform),
        ),
      ),
    );
    try {
      await ref
          .read(onlineControllerProvider.notifier)
          .toggleSongFavorite(
            songId: song.id,
            platform: platform,
            like: !liked,
          );
    } catch (error) {
      AppMessageService.showError('$error');
    }
  }

  String _resolveDiscoverSongCover({
    required AppConfigState config,
    required List<OnlinePlatform> platforms,
    required String? platformId,
    required SongInfo song,
    int size = 300,
  }) {
    final resolvedPlatform = (platformId ?? '').trim();
    if (resolvedPlatform.isEmpty) {
      return song.cover;
    }
    return resolveSongCoverUrl(
      baseUrl: config.apiBaseUrl,
      token: config.authToken ?? '',
      platforms: platforms,
      platformId: resolvedPlatform,
      songId: song.id,
      cover: song.cover,
      size: size,
    );
  }

  String _resolveDiscoverGridCover({
    required List<OnlinePlatform> platforms,
    required String? selectedPlatformId,
    required String itemPlatformId,
    required String cover,
  }) {
    final platformId = itemPlatformId.trim().isNotEmpty
        ? itemPlatformId.trim()
        : (selectedPlatformId ?? '').trim();
    if (platformId.isEmpty) {
      return cover;
    }
    final resolved = resolveTemplateCoverUrl(
      platforms: platforms,
      platformId: platformId,
      cover: cover,
      size: 300,
    );
    return resolved.isEmpty ? cover : resolved;
  }

  Map<String, String> _platformQualityDescriptions({
    required List<OnlinePlatform> platforms,
    required String platformId,
  }) {
    for (final platform in platforms) {
      if (platform.id == platformId) {
        return platform.qualities;
      }
    }
    return const <String, String>{};
  }

  Future<void> _downloadDiscoverSong({
    required BuildContext context,
    required WidgetRef ref,
    required SongInfo song,
    required String platformId,
    required String? artworkUrl,
    required List<PlayerQualityOption> qualities,
  }) async {
    final config = ref.read(appConfigProvider);
    final selected = await showDownloadQualitySheet(
      context: context,
      qualities: qualities,
      selectedQualityName: qualities.isEmpty ? null : qualities.first.name,
    );
    if (selected == null) {
      return;
    }
    try {
      await ref
          .read(downloadControllerProvider.notifier)
          .enqueue(
            title: song.title,
            quality: DownloadTaskQuality(
              label: selected.name,
              bitrate: selected.quality.toDouble(),
              fileExtension: selected.format.trim().toLowerCase(),
            ),
            songId: song.id,
            platform: platformId,
            artist: song.artist,
            album: song.album?.name,
            artworkUrl: artworkUrl,
          );
      if (!context.mounted) {
        return;
      }
      AppMessageService.showSuccess(
        AppI18n.format(config, 'player.download.added', <String, String>{
          'title': song.title,
        }),
      );
    } catch (_) {
      if (!context.mounted) {
        return;
      }
      AppMessageService.showError(AppI18n.t(config, 'player.download.failed'));
    }
  }

  PlayerTrack _buildOnlineTrack({
    required String songId,
    required String title,
    required List<LinkInfo> links,
    int? duration,
    required String artist,
    String? album,
    String? albumId,
    List<SongInfoArtistInfo> artists = const <SongInfoArtistInfo>[],
    String? mvId,
    required String artworkUrl,
    required String platformId,
  }) {
    return PlayerTrack(
      id: songId,
      title: title,
      links: links,
      duration: (duration ?? 0) > 0 ? Duration(seconds: duration!) : null,
      artist: artist,
      album: album,
      albumId: albumId,
      artists: artists,
      mvId: mvId,
      artworkUrl: artworkUrl.isEmpty ? null : artworkUrl,
      platform: platformId,
    );
  }

  Future<void> _playOnlineSongNow({
    required WidgetRef ref,
    required String songId,
    required String title,
    required List<LinkInfo> links,
    int? duration,
    required String artist,
    String? album,
    String? albumId,
    List<SongInfoArtistInfo> artists = const <SongInfoArtistInfo>[],
    String? mvId,
    required String artworkUrl,
    required String platformId,
  }) async {
    final track = _buildOnlineTrack(
      songId: songId,
      title: title,
      links: links,
      duration: duration,
      artist: artist,
      album: album,
      albumId: albumId,
      artists: artists,
      mvId: mvId,
      artworkUrl: artworkUrl,
      platformId: platformId,
    );
    await ref.read(playerControllerProvider.notifier).insertNextAndPlay(track);
  }

  Future<void> _insertNextFromOnlineSong({
    required WidgetRef ref,
    required String songId,
    required String title,
    required List<LinkInfo> links,
    int? duration,
    required String artist,
    String? album,
    String? albumId,
    List<SongInfoArtistInfo> artists = const <SongInfoArtistInfo>[],
    String? mvId,
    required String artworkUrl,
    required String platformId,
  }) async {
    final track = _buildOnlineTrack(
      songId: songId,
      title: title,
      links: links,
      duration: duration,
      artist: artist,
      album: album,
      albumId: albumId,
      artists: artists,
      mvId: mvId,
      artworkUrl: artworkUrl,
      platformId: platformId,
    );
    await ref.read(playerControllerProvider.notifier).insertNextTrack(track);
  }

  Future<void> _appendFromOnlineSong({
    required WidgetRef ref,
    required String songId,
    required String title,
    required List<LinkInfo> links,
    int? duration,
    required String artist,
    String? album,
    String? albumId,
    List<SongInfoArtistInfo> artists = const <SongInfoArtistInfo>[],
    String? mvId,
    required String artworkUrl,
    required String platformId,
  }) async {
    final track = _buildOnlineTrack(
      songId: songId,
      title: title,
      links: links,
      duration: duration,
      artist: artist,
      album: album,
      albumId: albumId,
      artists: artists,
      mvId: mvId,
      artworkUrl: artworkUrl,
      platformId: platformId,
    );
    await ref.read(playerControllerProvider.notifier).appendTrack(track);
  }

  void _openSongSearch({
    required BuildContext context,
    required String platformId,
    required String keyword,
  }) {
    final uri = Uri(
      path: AppRoutes.onlineSearch,
      queryParameters: <String, String>{
        'platform': platformId,
        'keyword': keyword,
      },
    );
    context.push(uri.toString());
  }

  void _openAlbumDetail({
    required BuildContext context,
    required String albumId,
    required String platformId,
    required String albumTitle,
  }) {
    final localeCode = Localizations.localeOf(context).languageCode;
    context.pushAlbumDetail(
      id: albumId,
      platform: platformId,
      title: albumTitle.isEmpty
          ? AppI18n.tByLocaleCode(localeCode, 'album.fallback_title')
          : albumTitle,
    );
  }

  void _openSongComments({
    required BuildContext context,
    required WidgetRef ref,
    required String songId,
    required String platformId,
    required String title,
  }) {
    final localeCode = Localizations.localeOf(context).languageCode;
    if (!_platformSupports(
      ref: ref,
      platformId: platformId,
      featureFlag: PlatformFeatureSupportFlag.getCommentList,
    )) {
      AppMessageService.showWarning(
        AppI18n.tByLocaleCode(localeCode, 'search.comment_unsupported'),
      );
      return;
    }
    final uri = Uri(
      path: AppRoutes.onlineComments,
      queryParameters: <String, String>{
        'id': songId,
        'resource_type': 'song',
        'platform': platformId,
        'title': title,
      },
    );
    context.push(uri.toString());
  }

  void _openDiscoverSongMvDetail({
    required BuildContext context,
    required String platformId,
    required SongInfo song,
  }) {
    final localeCode = Localizations.localeOf(context).languageCode;
    final mvId = song.mvId.trim();
    if (mvId.isEmpty || mvId == '0') {
      AppMessageService.showWarning(
        AppI18n.tByLocaleCode(localeCode, 'search.no_mv'),
      );
      return;
    }
    final uri = Uri(
      path: AppRoutes.videoDetail,
      queryParameters: <String, String>{
        'type': 'mv',
        'id': mvId,
        'platform': platformId,
        'title': song.title,
      },
    );
    context.push(uri.toString());
  }

  bool _platformSupports({
    required WidgetRef ref,
    required String platformId,
    required BigInt featureFlag,
  }) {
    final all = ref.read(onlinePlatformsProvider).value;
    if (all == null) return true;
    for (final platform in all) {
      if (platform.id != platformId) continue;
      return platform.available && platform.supports(featureFlag);
    }
    return true;
  }

  Future<void> _copyText({
    required BuildContext context,
    required String value,
    required String successLabel,
  }) async {
    final localeCode = Localizations.localeOf(context).languageCode;
    final text = value.trim();
    if (text.isEmpty) {
      AppMessageService.showWarning(
        AppI18n.tByLocaleCode(localeCode, 'search.copy_empty'),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    AppMessageService.showSuccess(successLabel);
  }

  void _openDiscoverDetailPage({
    required BuildContext context,
    required String path,
    required String id,
    required String platform,
    required String title,
  }) {
    final resolvedPlatform = platform.trim();
    if (resolvedPlatform.isEmpty) {
      throw StateError(
        'Missing selected platform when opening discover detail.',
      );
    }
    context.push(
      Uri(
        path: path,
        queryParameters: <String, String>{
          'id': id,
          'platform': resolvedPlatform,
          'title': title,
        },
      ).toString(),
    );
  }

  void _openSearchPage({
    required BuildContext context,
    required AppConfigState config,
    required String? platformId,
  }) {
    if (platformId == null || platformId.isEmpty) {
      AppMessageService.showWarning(
        AppI18n.t(config, 'home.platform_not_ready'),
      );
      return;
    }
    final uri = Uri(
      path: AppRoutes.onlineSearch,
      queryParameters: <String, String>{'platform': platformId},
    );
    context.push(uri.toString());
  }

  void _openEntry({
    required BuildContext context,
    required AppConfigState config,
    required String? platformId,
    required _DiscoverEntry entry,
  }) {
    if (platformId == null || platformId.isEmpty) {
      AppMessageService.showWarning(
        AppI18n.t(config, 'home.platform_not_ready'),
      );
      return;
    }
    final uri = switch (entry.type) {
      _DiscoverEntryType.ranking => Uri(
        path: AppRoutes.rankingList,
        queryParameters: <String, String>{'platform': platformId},
      ),
      _DiscoverEntryType.playlist => Uri(
        path: AppRoutes.playlistPlaza,
        queryParameters: <String, String>{'platform': platformId},
      ),
      _DiscoverEntryType.artist => Uri(
        path: AppRoutes.artistPlaza,
        queryParameters: <String, String>{'platform': platformId},
      ),
      _DiscoverEntryType.video => Uri(
        path: AppRoutes.videoPlaza,
        queryParameters: <String, String>{'platform': platformId},
      ),
      _DiscoverEntryType.radio => Uri(
        path: AppRoutes.radioPlaza,
        queryParameters: <String, String>{'platform': platformId},
      ),
    };
    context.push(uri.toString());
  }

  void _openPageEntry({
    required BuildContext context,
    required AppConfigState config,
    required String? platformId,
    required HomePageEntry entry,
  }) {
    final platform = platformId?.trim() ?? '';
    if (platform.isEmpty) {
      AppMessageService.showWarning(
        AppI18n.t(config, 'home.platform_not_ready'),
      );
      return;
    }
    switch (entry.targetType) {
      case HomePageEntryTargetType.songList:
        context.push(
          Uri(
            path: AppRoutes.recommendSongList,
            queryParameters: <String, String>{
              'platform': platform,
              'id': entry.targetId,
            },
          ).toString(),
        );
      case HomePageEntryTargetType.radio:
        unawaited(
          handleRadioPlayback(
            ref,
            RadioInfo(
              name: entry.title,
              id: entry.targetId,
              cover: entry.cover,
              platform: platform,
            ),
          ),
        );
      case HomePageEntryTargetType.playlist:
        context.pushPlaylistDetail(
          id: entry.targetId,
          platform: platform,
          title: entry.title,
        );
    }
  }
}

class _HomePageTabs extends StatefulWidget {
  const _HomePageTabs({
    required this.pages,
    required this.selectedPage,
    required this.config,
    required this.onSelected,
  });

  final List<HomePageKind> pages;
  final HomePageKind selectedPage;
  final AppConfigState config;
  final ValueChanged<HomePageKind> onSelected;

  @override
  State<_HomePageTabs> createState() => _HomePageTabsState();
}

class _HomePageTabsState extends State<_HomePageTabs>
    with TickerProviderStateMixin {
  late TabController _tabController;
  bool? _disableAnimations;

  int get _selectedIndex {
    final index = widget.pages.indexOf(widget.selectedPage);
    return index < 0 ? 0 : index;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (_disableAnimations == disableAnimations) return;
    if (_disableAnimations != null) _tabController.dispose();
    _disableAnimations = disableAnimations;
    _tabController = _createTabController();
  }

  TabController _createTabController() => TabController(
    length: widget.pages.length,
    initialIndex: _selectedIndex,
    animationDuration: _disableAnimations == true
        ? Duration.zero
        : _homeSearchAnimationDuration,
    vsync: this,
  );

  @override
  void didUpdateWidget(covariant _HomePageTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pages.length != widget.pages.length) {
      _tabController.dispose();
      _tabController = _createTabController();
    } else if (_tabController.index != _selectedIndex) {
      // PageView remains the page container; this only updates the indicator.
      _tabController.animateTo(
        _selectedIndex,
        duration: _disableAnimations == true
            ? Duration.zero
            : _homeSearchAnimationDuration,
      );
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String labelFor(HomePageKind page) => AppI18n.t(
      widget.config,
      page == HomePageKind.recommend
          ? 'home.tab.recommend'
          : 'home.tab.discover',
    );
    final Widget tabs;
    if (AppUiTheme.usesCupertino(context)) {
      final scale = MediaQuery.textScalerOf(context).scale(17) / 17;
      tabs = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: 240 * scale,
          child: CupertinoSlidingSegmentedControl<HomePageKind>(
            padding: const EdgeInsets.all(3),
            groupValue: widget.pages[_selectedIndex],
            onValueChanged: (page) {
              if (page != null) widget.onSelected(page);
            },
            children: {
              for (final page in widget.pages)
                page: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 38),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Center(
                      child: Text(
                        labelFor(page),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ),
            },
          ),
        ),
      );
    } else {
      final textHeight = MediaQuery.textScalerOf(context).scale(15) * 1.4 + 12;
      tabs = TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: EdgeInsets.zero,
        labelPadding: const EdgeInsets.symmetric(horizontal: 12),
        labelStyle: theme.textTheme.titleSmall?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: theme.textTheme.titleSmall?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        labelColor: theme.colorScheme.primary,
        unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
        indicatorColor: theme.colorScheme.primary,
        indicatorWeight: 2,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        onTap: (index) => widget.onSelected(widget.pages[index]),
        tabs: [
          for (final page in widget.pages)
            Tab(
              height: textHeight < 48 ? 48 : textHeight,
              text: labelFor(page),
            ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        LayoutTokens.compactPageGutter,
        4,
        LayoutTokens.compactPageGutter,
        4,
      ),
      child: Align(alignment: AlignmentDirectional.centerStart, child: tabs),
    );
  }
}

class _HomePlatformError extends StatelessWidget {
  const _HomePlatformError({
    required this.message,
    required this.retryText,
    required this.onRetry,
  });

  final String message;
  final String retryText;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(LayoutTokens.compactPageGutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            AppButton.outlined(onPressed: onRetry, child: Text(retryText)),
          ],
        ),
      ),
    );
  }
}

class _HomeSearchActions extends StatelessWidget {
  const _HomeSearchActions({
    required this.config,
    required this.onSearchTap,
    required this.onParseUrl,
  });

  final AppConfigState config;
  final VoidCallback onSearchTap;
  final VoidCallback onParseUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: _HomeSearchPlaceholderField(
            config: config,
            onTap: onSearchTap,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox.square(
          dimension: HomeSearchField.heightFor(context),
          child: AppIconButton(
            tooltip: AppI18n.t(config, 'parse.title'),
            onPressed: onParseUrl,
            style: IconButton.styleFrom(
              backgroundColor: AppSearchField.materialFillColorFor(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  AppSearchField.radiusFor(context),
                ),
              ),
            ),
            icon: Icon(
              AppUiTheme.usesCupertino(context)
                  ? CupertinoIcons.link
                  : Icons.link_rounded,
              color: theme.colorScheme.primary,
              size: 18,
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeSearchPlaceholderField extends ConsumerWidget {
  const _HomeSearchPlaceholderField({
    required this.config,
    required this.onTap,
  });

  final AppConfigState config;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placeholder = ref.watch(
      searchDefaultPlaceholderProvider.select((state) {
        final entry = state.currentEntry;
        return (
          primary: entry?.key.trim() ?? '',
          secondary: entry?.description.trim() ?? '',
        );
      }),
    );
    return HomeSearchField(
      placeholderPrimary: placeholder.primary.isEmpty
          ? AppI18n.t(config, 'home.search')
          : placeholder.primary,
      placeholderSecondary: placeholder.secondary.isEmpty
          ? null
          : placeholder.secondary,
      onTap: onTap,
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.config, required this.onTapEntry});

  final AppConfigState config;
  final ValueChanged<_DiscoverEntry> onTapEntry;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: _entries
          .asMap()
          .entries
          .map((entry) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: entry.key == _entries.length - 1 ? 0 : 8,
                ),
                child: _EntryTile(
                  iconRole: entry.value.iconRole,
                  title: AppI18n.t(config, entry.value.titleKey),
                  onTap: () => onTapEntry(entry.value),
                ),
              ),
            );
          })
          .toList(growable: false),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.iconRole, required this.title, this.onTap});

  final AppSkinIconRole iconRole;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Column(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(12),
              ),
              child: AppSkinIcon(
                role: iconRole,
                color: theme.colorScheme.primary,
                size: 20,
              ),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeBackground extends StatelessWidget {
  const _HomeBackground();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppSkinLegacyPageBackground(
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                theme.colorScheme.primaryContainer.withValues(alpha: 0.10),
                theme.colorScheme.surface.withValues(alpha: 0.98),
                theme.scaffoldBackgroundColor,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlatformBar extends StatelessWidget {
  const _PlatformBar({
    required this.selectedPlatformId,
    required this.onSelected,
    required this.chips,
  });

  final String? selectedPlatformId;
  final ValueChanged<String> onSelected;
  final List<_PlatformChipData> chips;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        key: const ValueKey<String>('home-platform-chips'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: LayoutTokens.compactPageGutter,
        ),
        child: Row(
          children: [
            for (var index = 0; index < chips.length; index++) ...[
              if (index > 0) const SizedBox(width: 6),
              _HomePlatformChip(
                label: chips[index].label,
                selected: chips[index].id == selectedPlatformId,
                onSelected: () => onSelected(chips[index].id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HomePlatformChip extends StatelessWidget {
  const _HomePlatformChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labelStyle = theme.textTheme.labelMedium?.copyWith(
      fontSize: 13,
      color: selected ? colors.primary : colors.onSurfaceVariant,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
    );
    if (AppUiTheme.usesCupertino(context)) {
      return Semantics(
        selected: selected,
        child: CupertinoButton(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(vertical: 6),
          onPressed: onSelected,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: selected
                  ? colors.primary.withValues(alpha: 0.12)
                  : colors.onSurface.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(label, style: labelStyle),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48),
      child: FilterChip(
        label: Text(label),
        labelStyle: labelStyle,
        selected: selected,
        onSelected: (_) => onSelected(),
        showCheckmark: false,
        selectedColor: colors.primary.withValues(alpha: 0.12),
        backgroundColor: colors.surfaceContainerLow,
        side: BorderSide(
          color: selected
              ? colors.primary.withValues(alpha: 0.25)
              : colors.outlineVariant,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        visualDensity: VisualDensity.standard,
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }
}

class _PlatformChipData {
  const _PlatformChipData({required this.id, required this.label});

  final String id;
  final String label;
}

class _DiscoverEntry {
  const _DiscoverEntry({
    required this.type,
    required this.iconRole,
    required this.titleKey,
  });

  final _DiscoverEntryType type;
  final AppSkinIconRole iconRole;
  final String titleKey;
}
