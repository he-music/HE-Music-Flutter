import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../app/app_message_service.dart';
import '../../../../../app/config/app_config_controller.dart';
import '../../../../../app/i18n/app_i18n.dart';
import '../../../../../app/router/app_routes.dart';
import '../../../../../shared/song/actions/detail_song_action_handler.dart';
import '../../../../../shared/helpers/song_batch_helpers.dart';
import '../../../../../shared/models/he_music_models.dart';
import '../../../../../shared/providers/song_sort_providers.dart';
import '../../../../../shared/widgets/song_sort_button.dart';
import '../../../../../shared/widgets/app_back_button.dart';
import '../../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../../shared/widgets/detail_page_shell.dart';
import '../../../../../shared/widgets/online_platform_tabs.dart';
import '../../../../../shared/widgets/plaza_loading_skeleton.dart';
import '../../../../../shared/widgets/plaza_widgets.dart';
import '../../../../../shared/widgets/song_batch_action_bar.dart';
import '../../../../../shared/song/widgets/song_info_list_section.dart';
import '../../../../../shared/widgets/song_list_count.dart';
import '../../../../../shared/widgets/scroll_to_top_overlay.dart';
import '../../../../online/domain/entities/online_platform.dart';
import '../../../../../shared/models/song_list_pagination.dart';
import '../../../../player/domain/entities/player_queue_source.dart';
import '../controllers/new_song_page_controller.dart';
import '../providers/new_song_page_providers.dart';

class NewSongPage extends ConsumerStatefulWidget {
  const NewSongPage({this.initialPlatform, this.initialTabId, super.key});

  final String? initialPlatform;
  final String? initialTabId;

  @override
  ConsumerState<NewSongPage> createState() => _NewSongPageState();
}

class _NewSongPageState extends ConsumerState<NewSongPage> {
  late final DetailSongActionHandler _songActions;
  late final ScrollController _scrollController;
  late final NewSongPageController _pageController;
  bool _isBatchMode = false;
  bool _submittingBatch = false;
  Set<String> _selectedSongKeys = <String>{};

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _pageController = ref.read(newSongPageControllerProvider.notifier);
    _songActions = DetailSongActionHandler(
      ref: ref,
      queueSourceResolver: () {
        final state = ref.read(newSongPageControllerProvider);
        return PlayerQueueSource(
          routePath: AppRoutes.newSong,
          queryParameters: {
            'platform': state.selectedPlatformId ?? '',
            'tab_id': state.selectedTabId ?? '',
          },
          title: AppI18n.t(ref.read(appConfigProvider), 'new_song.title'),
        );
      },
      paginationResolver: () {
        final state = ref.read(newSongPageControllerProvider);
        if (state.songsLoading) return null;
        return SongListPagination(
          path: '/v1/song/tab/news',
          parameters: {
            'platform': state.selectedPlatformId ?? '',
            'tab_id': state.selectedTabId ?? '',
          },
          nextPageIndex: state.pageIndex,
          pageSize: 30,
          hasMore: state.hasMore,
        );
      },
      platformIdResolver: (song) {
        final platformId = song.platform.trim();
        return platformId.isNotEmpty ? platformId : _selectedPlatformId;
      },
      onWatchMv: _openNewSongMvDetail,
    );
    Future.microtask(() {
      ref
          .read(newSongPageControllerProvider.notifier)
          .initialize(
            preferredPlatformId: widget.initialPlatform,
            preferredTabId: widget.initialTabId,
          );
    });
  }

  @override
  void dispose() {
    _pageController.cancelLoadAll();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(newSongPageControllerProvider);
    final controller = ref.read(newSongPageControllerProvider.notifier);
    final canSort =
        !state.tabsLoading &&
        !state.songsLoading &&
        !state.loadingMore &&
        !state.hasMore &&
        state.songsErrorMessage == null;
    final songs = canSort
        ? ref.watch(sortedSongInfoProvider(state.songs))
        : state.songs;

    return DetailPageShell(
      onBackRequested: _isBatchMode ? () => _setBatchMode(false) : null,
      bottomBar: _isBatchMode
          ? SongBatchActionBar(
              enabled: _songActions
                  .collectSelectedSongs(songs, _selectedSongKeys)
                  .isNotEmpty,
              loading: _submittingBatch,
              onPlayPressed: () => unawaited(_playSelectedSongs(songs)),
              onAddToQueuePressed: () =>
                  unawaited(_appendSelectedSongsToQueue(songs)),
              onAddToPlaylistPressed: () =>
                  unawaited(_addSelectedSongsToPlaylist(songs)),
            )
          : null,
      child: Scaffold(
        appBar: AppNavigationBar(
          leading: AppBackButton(
            onPressed: _isBatchMode ? () => _setBatchMode(false) : null,
            tooltip: _isBatchMode
                ? AppI18n.t(ref.read(appConfigProvider), 'detail.batch.cancel')
                : null,
          ),
          title: Text(AppI18n.t(ref.read(appConfigProvider), 'new_song.title')),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                  ),
                  child: DefaultTextStyle.merge(
                    style: Theme.of(context).textTheme.bodySmall,
                    child: SongListCount(
                      key: const ValueKey('new-song-count'),
                      loadedCount: songs.length,
                      hasMore: state.hasMore,
                      loading: state.songsLoading || state.loadingMore,
                      error: state.songsErrorMessage,
                      onLoadAll: controller.loadAll,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 4),
              child: state.tabsLoading && state.platforms.isEmpty
                  ? const PlazaPlatformTabsSkeleton(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                    )
                  : OnlinePlatformTabs(
                      platforms: state.platforms,
                      selectedId: state.selectedPlatformId,
                      requiredFeatureFlag:
                          PlatformFeatureSupportFlag.getNewSongList,
                      onSelected: controller.selectPlatform,
                    ),
            ),
            const Divider(height: 1),
            if (state.tabsLoading && state.tabs.isEmpty)
              const PlazaFilterPanelSkeleton(rowCount: 1)
            else
              _ReleaseTabBar(
                labels: state.tabs
                    .map(
                      (item) => _ReleaseTabData(id: item.id, name: item.name),
                    )
                    .toList(growable: false),
                selectedId: state.selectedTabId,
                onSelected: controller.selectTab,
              ),
            const Divider(height: 1),
            Expanded(
              child: ScrollToTopOverlay(
                controller: _scrollController,
                enabled: !_isBatchMode,
                child: SongInfoListSection(
                  songs: songs,
                  scrollController: _scrollController,
                  resolveSongCover: _songActions.resolveCoverUrl,
                  resolvePlatformId: _songActions.resolvePlatformId,
                  artistAlbumTextBuilder: (song) => song.artistAlbumText,
                  subtitleTextBuilder: (song) => song.displaySubtitle,
                  onTapSong: (song, coverUrl, index) =>
                      _songActions.playSongFromList(context, songs, index),
                  onLikeSong: (song) => _songActions.toggleSongFavorite(song),
                  onMoreSong: (song, coverUrl) => _songActions.showSongActions(
                    context: context,
                    song: song,
                    coverUrl: coverUrl,
                  ),
                  initialLoading:
                      songs.isEmpty &&
                      (state.tabsLoading || state.songsLoading),
                  errorMessage: state.songsErrorMessage,
                  onRetry: controller.retry,
                  enablePaging: true,
                  loadingMore: state.loadingMore,
                  hasMore: state.hasMore,
                  onLoadMore: controller.loadMore,
                  empty: Center(
                    child: Text(
                      AppI18n.t(ref.read(appConfigProvider), 'new_song.empty'),
                    ),
                  ),
                  headerTrailing: SongSortButton(
                    enabled: canSort && songs.isNotEmpty,
                    allowDuration: songs.every((song) => song.duration > 0),
                    allowSize:
                        songs.isNotEmpty &&
                        songs.every((song) => song.size != null),
                  ),
                  countText: AppI18n.format(
                    ref.read(appConfigProvider),
                    'detail.play_all_count',
                    <String, String>{'count': '${songs.length}'},
                  ),
                  onPlayAll: songs.isEmpty
                      ? null
                      : () => _songActions.playAll(context, songs),
                  batchMode: _isBatchMode,
                  selectedSongKeys: _selectedSongKeys,
                  selectedCount: _songActions
                      .collectSelectedSongs(songs, _selectedSongKeys)
                      .length,
                  allSelected: areAllLoadedSongsSelected(
                    songs,
                    _selectedSongKeys,
                    songIdOf: (song) => song.id,
                    platformOf: _songActions.resolvePlatformId,
                  ),
                  onEnterBatchMode: () => _setBatchMode(true),
                  onCancelBatch: () => _setBatchMode(false),
                  onSelectAllLoaded: () => _selectAllLoadedSongs(songs),
                  onToggleSongSelection: _toggleSongSelection,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _selectedPlatformId {
    return ref.read(newSongPageControllerProvider).selectedPlatformId?.trim() ??
        '';
  }

  void _setBatchMode(bool enabled) {
    setState(() {
      _isBatchMode = enabled;
      _submittingBatch = false;
      if (!enabled) {
        _selectedSongKeys = <String>{};
      }
    });
  }

  void _toggleSongSelection(SongInfo song) {
    final key = buildSongBatchKey(
      songId: song.id,
      platform: _songActions.resolvePlatformId(song),
    );
    setState(() {
      if (_selectedSongKeys.contains(key)) {
        _selectedSongKeys.remove(key);
      } else {
        _selectedSongKeys.add(key);
      }
    });
  }

  void _selectAllLoadedSongs(List<SongInfo> songs) {
    final nextSelection = buildLoadedSongBatchKeys(
      songs,
      songIdOf: (song) => song.id,
      platformOf: _songActions.resolvePlatformId,
    );
    setState(() {
      _selectedSongKeys =
          nextSelection.isNotEmpty &&
              nextSelection.every(_selectedSongKeys.contains)
          ? <String>{}
          : nextSelection;
    });
  }

  Future<void> _playSelectedSongs(List<SongInfo> songs) async {
    final success = await _songActions.playSelectedSongs(
      context,
      songs: songs,
      selectedSongKeys: _selectedSongKeys,
      submittingBatch: _submittingBatch,
    );
    if (!mounted || !success) {
      return;
    }
    _setBatchMode(false);
  }

  Future<void> _appendSelectedSongsToQueue(List<SongInfo> songs) async {
    setState(() {
      _submittingBatch = true;
    });
    final success = await _songActions.appendSelectedSongsToQueue(
      context,
      songs: songs,
      selectedSongKeys: _selectedSongKeys,
      submittingBatch: false,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _submittingBatch = false;
    });
    if (success) {
      _setBatchMode(false);
    }
  }

  Future<void> _addSelectedSongsToPlaylist(List<SongInfo> songs) async {
    setState(() {
      _submittingBatch = true;
    });
    final success = await _songActions.addSelectedSongsToPlaylist(
      context,
      songs: songs,
      selectedSongKeys: _selectedSongKeys,
      submittingBatch: false,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _submittingBatch = false;
    });
    if (success) {
      _setBatchMode(false);
    }
  }

  void _openNewSongMvDetail(
    BuildContext context,
    SongInfo song,
    String platformId,
  ) {
    final localeCode = Localizations.localeOf(context).languageCode;
    final mvId = song.mvId.trim();
    if (mvId.isEmpty || mvId == '0') {
      AppMessageService.showWarning(
        AppI18n.tByLocaleCode(localeCode, 'search.no_mv'),
      );
      return;
    }
    context.push(
      Uri(
        path: AppRoutes.videoDetail,
        queryParameters: <String, String>{
          'type': 'mv',
          'id': mvId,
          'platform': platformId,
          'title': song.title,
        },
      ).toString(),
    );
  }
}

class _ReleaseTabData {
  const _ReleaseTabData({required this.id, required this.name});

  final String id;
  final String name;
}

class _ReleaseTabBar extends StatelessWidget {
  const _ReleaseTabBar({
    required this.labels,
    required this.selectedId,
    required this.onSelected,
  });

  final List<_ReleaseTabData> labels;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) {
      return const SizedBox.shrink();
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(
        children: labels
            .map(
              (item) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: PlazaChoiceChip(
                  label: item.name,
                  selected: item.id == selectedId,
                  onSelected: () => onSelected(item.id),
                ),
              ),
            )
            .toList(growable: false),
      ),
    );
  }
}
