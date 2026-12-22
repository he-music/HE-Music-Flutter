import 'dart:async';
import 'dart:io' show File, FileSystemException, Platform;

import 'package:file_selector/file_selector.dart';

import '../../../../shared/widgets/app_alert_dialog.dart';
import '../../../../shared/widgets/song_actions_sheet.dart';
import '../../../../shared/widgets/app_activity_indicator.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_dialog.dart';
import '../../../../shared/widgets/app_list_tile.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show kMinInteractiveDimensionCupertino;
import '../../../../shared/widgets/app_text_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/app_message_service.dart';
import '../../../../app/config/app_config_controller.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../core/database/local_music_database.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/app_ui_theme.dart';
import '../../../../app/theme/skin/app_skin_icon.dart';
import '../../../../app/theme/skin/app_skin_models.dart';
import '../../../../features/player/domain/entities/player_track.dart';
import '../../../../features/player/presentation/providers/player_providers.dart';
import '../../../../shared/utils/song_sort.dart';
import '../../../../shared/widgets/song_sort_button.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/app_search_field.dart';
import '../../../../shared/widgets/song_batch_action_bar.dart';
import '../../../../shared/widgets/song_list_item.dart';
import '../../../../shared/song/widgets/song_list_component.dart';
import '../../../../shared/widgets/scroll_to_top_overlay.dart';
import '../../../../shared/widgets/underline_tab.dart';
import '../../domain/entities/local_song.dart';
import '../../domain/repositories/local_music_repository.dart';
import '../controllers/local_library_controller.dart';
import '../helpers/local_song_share_action.dart';
import '../helpers/local_song_playback_helper.dart';
import '../widgets/local_song_list_item.dart';
import '../providers/local_library_providers.dart';
import '../providers/local_song_artwork_provider.dart';

enum _LocalLibraryView { songs, artists, albums, genres, folders }

class LocalLibraryPage extends ConsumerStatefulWidget {
  const LocalLibraryPage({super.key});

  @override
  ConsumerState<LocalLibraryPage> createState() => _LocalLibraryPageState();
}

class _LocalLibraryPageState extends ConsumerState<LocalLibraryPage> {
  final TextEditingController _searchController = TextEditingController();
  final _searchFieldKey = GlobalKey();
  _LocalLibraryView _view = _LocalLibraryView.songs;
  bool _initialized = false;

  final _scrollController = ScrollController();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      // 页面首次加载时开始监听歌曲列表流
      Future.microtask(() async {
        if (!mounted) return;
        try {
          await ref.read(localLibraryControllerProvider.future);
        } catch (_) {
          // Initialization errors are rendered by the provider's error state.
          return;
        }
        if (!mounted) return;
        ref.read(localLibraryControllerProvider.notifier).startWatchingSongs();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(localLibraryControllerProvider);
    final controller = ref.read(localLibraryControllerProvider.notifier);
    final selectionController = ref.read(
      localLibrarySelectionProvider.notifier,
    );
    final isMultiSelectMode = ref.watch(
      localLibrarySelectionProvider.select((state) => state.isMultiSelectMode),
    );
    final localeCode = ref.watch(
      appConfigProvider.select((config) => config.localeCode),
    );
    final isSearching = controller.searchState.isActive;
    final usesCupertino = AppUiTheme.usesCupertino(context);
    final showSearch = isSearching && !isMultiSelectMode;
    final searchHeight = showSearch
        ? AppSearchField.heightFor(context) + 8
        : 0.0;
    final toolbarHeight = usesCupertino
        ? kMinInteractiveDimensionCupertino
        : showSearch
        ? searchHeight
        : kToolbarHeight;
    final page = Scaffold(
      appBar: _LocalLibraryAppBar(
        state: state,
        controller: controller,
        localeCode: localeCode,
        isSearching: isSearching,
        searchFieldKey: _searchFieldKey,
        searchController: _searchController,
        onCloseSearch: () => _closeSearch(controller),
        toolbarHeight: toolbarHeight,
        searchBottomHeight: usesCupertino ? searchHeight : 0,
        onShowClearDialog: () =>
            _showClearDialog(context, controller, localeCode),
      ),
      body: Column(
        children: <Widget>[
          const SizedBox(height: 8),
          Expanded(
            child: state.when(
              data: (songs) => _SongList(
                songs: songs,
                scrollController: _scrollController,
                enableScrollToTop: !isMultiSelectMode,
                view: _view,
                onScan: controller.scanLibrary,
                onClear: controller.clearLibrary,
                localeCode: localeCode,
                sortPreference: controller.sortPreference,
                artistGroups: controller.artistGroups,
                albumGroups: controller.albumGroups,
                genreGroups: controller.genreGroups,
                loadingMore: controller.loadingMore,
                hasMore: controller.hasMore,
                loadMoreErrorMessage: controller.loadMoreErrorMessage,
                onViewChanged: (view) {
                  if (_view == view) return;
                  if (isMultiSelectMode) selectionController.exitMultiSelect();
                  setState(() => _view = view);
                },
                onPlayTap: (index) =>
                    playLocalSongs(ref, songs, startIndex: index),
                onPlayGroupTap: (groupSongs, index) =>
                    playLocalSongFromList(ref, groupSongs, index),
                onMoreTap: (song) =>
                    _showMoreActionsSheet(context, song, localeCode, ref),
                onSortChanged: (preference) async {
                  try {
                    await controller.setSortPreference(preference);
                  } catch (_) {
                    AppMessageService.showError(
                      AppI18n.tByLocaleCode(
                        localeCode,
                        'song_sort.save_failed',
                      ),
                    );
                  }
                },
                onLoadMore: controller.loadMore,
                onEnterMultiSelect: isMultiSelectMode
                    ? null
                    : selectionController.enterMultiSelect,
                onSelectionToggle: selectionController.toggleSelection,
              ),
              loading: () => const Center(child: AppActivityIndicator()),
              error: (error, stackTrace) => _ErrorView(
                message: '$error',
                localeCode: localeCode,
                onRetry: controller.scanLibrary,
              ),
            ),
          ),
          _LocalLibrarySelectionBottomBar(
            songs: state.asData?.value ?? const <LocalSong>[],
            localeCode: localeCode,
            onPlay: (songs) async {
              selectionController.exitMultiSelect();
              await playLocalSongs(ref, songs, replaceQueue: true);
            },
            onAddToQueue: (songs) async {
              final player = ref.read(playerControllerProvider.notifier);
              selectionController.exitMultiSelect();
              try {
                final tracks = await localSongsToTracks(ref, songs);
                if (!mounted) return;
                await player.appendTracks(tracks);
              } catch (_) {
                AppMessageService.showError(
                  AppI18n.tByLocaleCode(localeCode, 'local.queue_failed'),
                );
              }
            },
          ),
        ],
      ),
    );
    return PopScope(
      canPop: !isMultiSelectMode && !isSearching,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          if (isMultiSelectMode) {
            selectionController.exitMultiSelect();
          } else if (isSearching) {
            _closeSearch(controller);
          }
        }
      },
      child: page,
    );
  }

  PlayerTrack _toPlayerTrack(LocalSong song, {String? artworkUrl}) =>
      localSongToTrack(song, artworkUrl: artworkUrl);

  void _closeSearch(LocalLibraryController controller) {
    _searchController.clear();
    controller.toggleSearch();
  }

  Future<void> _showClearDialog(
    BuildContext context,
    LocalLibraryController controller,
    String localeCode,
  ) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text(
          AppI18n.tByLocaleCode(localeCode, 'local.clear_dialog.title'),
        ),
        content: Text(
          AppI18n.tByLocaleCode(localeCode, 'local.clear_dialog.content'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppI18n.tByLocaleCode(localeCode, 'common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(
              AppI18n.tByLocaleCode(localeCode, 'local.clear_dialog.confirm'),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.clearLibrary();
    }
  }

  Future<void> _showMoreActionsSheet(
    BuildContext context,
    LocalSong song,
    String localeCode,
    WidgetRef ref,
  ) async {
    final artworkBytes =
        song.artworkBytes ??
        (song.hasArtwork
            ? await ref.read(localSongArtworkProvider(song.filePath).future)
            : null);
    if (!context.mounted) return;
    final track = _toPlayerTrack(song.copyWith(artworkBytes: artworkBytes));
    final player = ref.read(playerControllerProvider.notifier);
    Future<void> copy(String value, String key) async {
      await Clipboard.setData(ClipboardData(text: value));
      if (context.mounted) {
        AppMessageService.showSuccess(AppI18n.tByLocaleCode(localeCode, key));
      }
    }

    return showSongActionsSheet(
      context: context,
      coverUrl: null,
      coverBytes: artworkBytes,
      title: song.title,
      subtitle: song.artist,
      duration: song.duration,
      sourceLabel: AppI18n.formatByLocaleCode(localeCode, 'song.source', {
        'platform': 'LOCAL',
      }),
      hasMv: false,
      onPlay: () => unawaited(playLocalSongs(ref, [song])),
      onPlayNext: () => unawaited(player.insertNextTrack(track)),
      onAddToPlaylist: () => unawaited(player.appendTrack(track)),
      onShareFile: () =>
          unawaited(_shareLocalSong(context, song, localeCode, ref)),
      onEditMetadata: () =>
          context.push(AppRoutes.localMetadataEdit, extra: song),
      onCopySongName: () =>
          unawaited(copy(song.title, 'player.copy.name_done')),
      onCopySongId: () => unawaited(copy(song.id, 'player.copy.id_done')),
    );
  }

  Future<void> _shareLocalSong(
    BuildContext context,
    LocalSong song,
    String localeCode,
    WidgetRef ref,
  ) async {
    await shareLocalSongIfAvailable(
      song: song,
      fileExists: _localFileExists,
      shareSong: ref.read(localSongFileShareProvider),
      onMissing: () {
        if (!mounted) {
          return;
        }
        AppMessageService.showWarning(
          AppI18n.tByLocaleCode(localeCode, 'local.share.missing'),
        );
      },
    );
  }

  Future<bool> _localFileExists(String path) async {
    try {
      return await File(path).exists();
    } on FileSystemException {
      return false;
    }
  }
}

class _LocalLibraryAppBar extends ConsumerWidget
    implements PreferredSizeWidget {
  const _LocalLibraryAppBar({
    required this.state,
    required this.controller,
    required this.localeCode,
    required this.isSearching,
    required this.searchFieldKey,
    required this.searchController,
    required this.onCloseSearch,
    required this.toolbarHeight,
    required this.searchBottomHeight,
    required this.onShowClearDialog,
  });

  final AsyncValue<List<LocalSong>> state;
  final LocalLibraryController controller;
  final String localeCode;
  final bool isSearching;
  final Key searchFieldKey;
  final TextEditingController searchController;
  final VoidCallback onCloseSearch;
  final double toolbarHeight;
  final double searchBottomHeight;
  final VoidCallback onShowClearDialog;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight + searchBottomHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(localLibrarySelectionProvider);
    if (selection.isMultiSelectMode) {
      final songs = state.asData?.value ?? const <LocalSong>[];
      final selectedCount = selection.selectedSongIds.length;
      final allSelected = songs.isNotEmpty && selectedCount == songs.length;
      return AppNavigationBar(
        leading: AppIconButton(
          onPressed: ref
              .read(localLibrarySelectionProvider.notifier)
              .exitMultiSelect,
          icon: const AppSkinIcon(role: AppSkinIconRole.close),
          tooltip: AppI18n.tByLocaleCode(localeCode, 'common.cancel'),
        ),
        title: Text('$selectedCount'),
        actions: <Widget>[
          AppIconButton(
            onPressed: () => ref
                .read(localLibrarySelectionProvider.notifier)
                .selectAll(songs),
            icon: AppSkinIcon(
              role: allSelected
                  ? AppSkinIconRole.batchDeselectAll
                  : AppSkinIconRole.batchSelectAll,
            ),
            tooltip: AppI18n.tByLocaleCode(
              localeCode,
              allSelected ? 'local.select.deselect_all' : 'local.select.all',
            ),
          ),
        ],
      );
    }
    final title = Text(AppI18n.tByLocaleCode(localeCode, 'local.title'));
    if (isSearching) {
      final searchField = AppSearchField(
        key: searchFieldKey,
        controller: searchController,
        autofocus: true,
        onChanged: controller.updateSearchQuery,
        placeholderPrimary: AppI18n.tByLocaleCode(
          localeCode,
          'local.search_hint',
        ),
      );
      final searchInBottom = searchBottomHeight > 0;
      return AppNavigationBar(
        toolbarHeight: toolbarHeight,
        leading: AppBackButton(onPressed: onCloseSearch),
        title: searchInBottom ? title : searchField,
        bottom: searchInBottom
            ? PreferredSize(
                preferredSize: Size.fromHeight(searchBottomHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: searchField,
                ),
              )
            : null,
      );
    }
    return AppNavigationBar(
      leading: const AppBackButton(),
      title: title,
      actions: <Widget>[
        AppIconButton(
          onPressed: controller.toggleSearch,
          tooltip: AppI18n.tByLocaleCode(localeCode, 'common.search'),
          icon: const AppSkinIcon(role: AppSkinIconRole.search),
        ),
        AppIconButton(
          onPressed: controller.scanLibrary,
          tooltip: AppI18n.tByLocaleCode(localeCode, 'common.scan'),
          icon: const AppSkinIcon(role: AppSkinIconRole.localLibraryScan),
        ),
        AppIconButton(
          onPressed: onShowClearDialog,
          tooltip: AppI18n.tByLocaleCode(localeCode, 'common.clear'),
          icon: const AppSkinIcon(role: AppSkinIconRole.localLibraryClear),
        ),
      ],
    );
  }
}

class _LocalLibrarySelectionBottomBar extends ConsumerWidget {
  const _LocalLibrarySelectionBottomBar({
    required this.songs,
    required this.localeCode,
    required this.onPlay,
    required this.onAddToQueue,
  });

  final List<LocalSong> songs;
  final String localeCode;
  final Future<void> Function(List<LocalSong> songs) onPlay;
  final ValueChanged<List<LocalSong>> onAddToQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(localLibrarySelectionProvider);
    if (!selection.isMultiSelectMode) {
      return const SizedBox.shrink();
    }
    final selectedSongs = songs
        .where((song) => selection.selectedSongIds.contains(song.id))
        .toList(growable: false);
    return SongBatchActionBar(
      enabled: selectedSongs.isNotEmpty,
      showPlaylistAction: false,
      onPlayPressed: () => unawaited(onPlay(selectedSongs)),
      onAddToQueuePressed: () => onAddToQueue(selectedSongs),
    );
  }
}

class _SongList extends StatelessWidget {
  const _SongList({
    required this.songs,
    required this.scrollController,
    required this.enableScrollToTop,
    required this.view,
    required this.onScan,
    required this.onClear,
    required this.localeCode,
    required this.sortPreference,
    required this.artistGroups,
    required this.albumGroups,
    required this.genreGroups,
    required this.loadingMore,
    required this.hasMore,
    required this.loadMoreErrorMessage,
    required this.onViewChanged,
    required this.onPlayTap,
    required this.onPlayGroupTap,
    required this.onMoreTap,
    required this.onSortChanged,
    required this.onLoadMore,
    required this.onEnterMultiSelect,
    required this.onSelectionToggle,
  });

  final List<LocalSong> songs;
  final ScrollController scrollController;
  final bool enableScrollToTop;
  final _LocalLibraryView view;
  final Future<void> Function() onScan;
  final Future<void> Function() onClear;
  final String localeCode;
  final SongSortPreference sortPreference;
  final List<ArtistGroup> artistGroups;
  final List<AlbumGroup> albumGroups;
  final List<GenreGroup> genreGroups;
  final bool loadingMore;
  final bool hasMore;
  final String? loadMoreErrorMessage;
  final ValueChanged<_LocalLibraryView> onViewChanged;
  final ValueChanged<int> onPlayTap;
  final void Function(List<LocalSong> songs, int index) onPlayGroupTap;
  final void Function(LocalSong song) onMoreTap;
  final Future<void> Function(SongSortPreference) onSortChanged;
  final Future<void> Function() onLoadMore;
  final VoidCallback? onEnterMultiSelect;
  final void Function(String songId) onSelectionToggle;

  @override
  Widget build(BuildContext context) {
    // macOS 上即使没有歌曲也显示标签页，方便用户管理扫描文件夹
    if (songs.isEmpty && !Platform.isMacOS) {
      return _EmptyLibrary(onScan: onScan, localeCode: localeCode);
    }
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      UnderlineTab(
                        label: AppI18n.tByLocaleCode(
                          localeCode,
                          'local.tab.songs',
                        ),
                        selected: view == _LocalLibraryView.songs,
                        enabled: true,
                        onTap: () => onViewChanged(_LocalLibraryView.songs),
                      ),
                      UnderlineTab(
                        label: AppI18n.tByLocaleCode(
                          localeCode,
                          'local.tab.artists',
                        ),
                        selected: view == _LocalLibraryView.artists,
                        enabled: true,
                        onTap: () => onViewChanged(_LocalLibraryView.artists),
                      ),
                      UnderlineTab(
                        label: AppI18n.tByLocaleCode(
                          localeCode,
                          'local.tab.albums',
                        ),
                        selected: view == _LocalLibraryView.albums,
                        enabled: true,
                        onTap: () => onViewChanged(_LocalLibraryView.albums),
                      ),
                      UnderlineTab(
                        label: AppI18n.tByLocaleCode(
                          localeCode,
                          'local.tab.genres',
                        ),
                        selected: view == _LocalLibraryView.genres,
                        enabled: true,
                        onTap: () => onViewChanged(_LocalLibraryView.genres),
                      ),
                      if (Platform.isMacOS)
                        UnderlineTab(
                          label: AppI18n.tByLocaleCode(
                            localeCode,
                            'local.tab.folders',
                          ),
                          selected: view == _LocalLibraryView.folders,
                          enabled: true,
                          onTap: () => onViewChanged(_LocalLibraryView.folders),
                        ),
                    ],
                  ),
                ),
              ),
              if (view == _LocalLibraryView.songs &&
                  songs.isNotEmpty &&
                  onEnterMultiSelect != null)
                AppIconButton(
                  onPressed: onEnterMultiSelect,
                  tooltip: AppI18n.tByLocaleCode(
                    localeCode,
                    'detail.batch.action',
                  ),
                  icon: const AppSkinIcon(role: AppSkinIconRole.batchSelectAll),
                ),
              Visibility(
                visible: view == _LocalLibraryView.songs,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: SongSortButton(
                  preference: sortPreference,
                  fields: localSongSortFields,
                  allowSize: true,
                  onChanged: onSortChanged,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (view) {
            _LocalLibraryView.songs => _buildSongList(),
            _LocalLibraryView.artists => _buildArtistGroupList(
              context,
              groups: artistGroups,
            ),
            _LocalLibraryView.albums => _buildAlbumGroupList(
              context,
              groups: albumGroups,
            ),
            _LocalLibraryView.genres => _buildGenreGroupList(
              context,
              groups: genreGroups,
            ),
            _LocalLibraryView.folders => _FolderManagerView(
              localeCode: localeCode,
            ),
          },
        ),
      ],
    );
  }

  Widget _buildSongList() {
    return ScrollToTopOverlay(
      controller: scrollController,
      enabled: enableScrollToTop,
      child: SongListComponent(
        itemCount: songs.length,
        controller: scrollController,
        loadingMore: loadingMore,
        hasMore: hasMore,
        onLoadMore: onLoadMore,
        loadMoreErrorMessage: loadMoreErrorMessage,
        onRetryLoadMore: onLoadMore,
        // macOS 上歌曲为空时显示扫描按钮
        empty: Platform.isMacOS && songs.isEmpty
            ? _EmptyLibrary(onScan: onScan, localeCode: localeCode)
            : null,
        itemBuilder: (context, index) {
          final song = songs[index];
          return _LocalSongRow(
            song: song,
            localeCode: localeCode,
            onPlayTap: () => onPlayTap(index),
            onMoreTap: () => onMoreTap(song),
            onSelectionToggle: () => onSelectionToggle(song.id),
          );
        },
      ),
    );
  }

  Widget _buildArtistGroupList(
    BuildContext context, {
    required List<ArtistGroup> groups,
  }) {
    if (groups.isEmpty) {
      return Center(
        child: Text(AppI18n.tByLocaleCode(localeCode, 'local.empty.artist')),
      );
    }
    return ScrollToTopOverlay(
      controller: scrollController,
      enabled: enableScrollToTop,
      child: ListView.separated(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        itemCount: groups.length,
        separatorBuilder: (_, _) => const SizedBox(height: 4),
        itemBuilder: (context, index) {
          final group = groups[index];
          return _GroupListItem(
            title: group.name,
            subtitle: AppI18n.formatByLocaleCode(
              localeCode,
              'local.group.artist_subtitle',
              {'songs': '${group.songCount}', 'albums': '${group.albumCount}'},
            ),
            icon: Icons.person_rounded,
            onTap: () => context.push(
              '${AppRoutes.artistDetail}?platform=local'
              '&id=${Uri.encodeComponent(group.name)}'
              '&title=${Uri.encodeComponent(group.name)}',
            ),
          );
        },
      ),
    );
  }

  Widget _buildAlbumGroupList(
    BuildContext context, {
    required List<AlbumGroup> groups,
  }) {
    if (groups.isEmpty) {
      return Center(
        child: Text(AppI18n.tByLocaleCode(localeCode, 'local.empty.album')),
      );
    }
    return ScrollToTopOverlay(
      controller: scrollController,
      enabled: enableScrollToTop,
      child: ListView.separated(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        itemCount: groups.length,
        separatorBuilder: (_, _) => const SizedBox(height: 4),
        itemBuilder: (context, index) {
          final group = groups[index];
          return _GroupListItem(
            title: group.name,
            subtitle: AppI18n.formatByLocaleCode(
              localeCode,
              'local.group.album_subtitle',
              {'songs': '${group.songCount}', 'artists': group.artist},
            ),
            icon: Icons.album_rounded,
            artworkPath: group.artworkPath,
            onTap: () => context.push(
              '${AppRoutes.albumDetail}?platform=local'
              '&id=${Uri.encodeComponent(group.name)}'
              '&title=${Uri.encodeComponent(group.name)}',
            ),
          );
        },
      ),
    );
  }

  Widget _buildGenreGroupList(
    BuildContext context, {
    required List<GenreGroup> groups,
  }) {
    if (groups.isEmpty) {
      return Center(
        child: Text(AppI18n.tByLocaleCode(localeCode, 'local.empty.genre')),
      );
    }
    return ScrollToTopOverlay(
      controller: scrollController,
      enabled: enableScrollToTop,
      child: ListView.separated(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        itemCount: groups.length,
        separatorBuilder: (_, _) => const SizedBox(height: 4),
        itemBuilder: (context, index) {
          final group = groups[index];
          return _GroupListItem(
            title: group.name,
            subtitle: AppI18n.formatByLocaleCode(
              localeCode,
              'local.group.genre_subtitle',
              {'songs': '${group.songCount}'},
            ),
            icon: Icons.category_rounded,
            onTap: () => context.push(
              '${AppRoutes.localGenre}?name=${Uri.encodeComponent(group.name)}',
            ),
          );
        },
      ),
    );
  }
}

class _LocalSongRow extends ConsumerWidget {
  const _LocalSongRow({
    required this.song,
    required this.localeCode,
    required this.onPlayTap,
    required this.onMoreTap,
    required this.onSelectionToggle,
  });

  final LocalSong song;
  final String localeCode;
  final VoidCallback onPlayTap;
  final VoidCallback onMoreTap;
  final VoidCallback onSelectionToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(
      localLibrarySelectionProvider.select(
        (state) => (
          isMultiSelectMode: state.isMultiSelectMode,
          isSelected: state.selectedSongIds.contains(song.id),
        ),
      ),
    );
    return LocalSongListItem(
      song: song,
      data: SongListItemData(
        title: song.title,
        artistAlbumText: '${song.artist} - ${song.album}',
        subtitleText: song.filePath,
        coverBytes: song.artworkBytes,
        tags: <String>[
          AppI18n.tByLocaleCode(localeCode, 'local.tag.local'),
          if (song.formatLabel.isNotEmpty) song.formatLabel,
        ],
      ),
      selectable: selection.isMultiSelectMode,
      selected: selection.isSelected,
      onTap: selection.isMultiSelectMode ? onSelectionToggle : onPlayTap,
      onSelectTap: onSelectionToggle,
      onMoreTap: selection.isMultiSelectMode ? null : onMoreTap,
    );
  }
}

class _GroupListItem extends StatelessWidget {
  const _GroupListItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.artworkPath,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  /// 用于加载专辑封面的歌曲文件路径（原始音频路径）
  final String? artworkPath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: theme.colorScheme.surfaceContainerHigh,
            ),
            clipBehavior: Clip.antiAlias,
            child: artworkPath != null
                ? _AlbumCover(artworkPath: artworkPath!)
                : Icon(icon, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: child,
      );
    }
    return child;
  }
}

/// 异步加载专辑封面的小部件
///
/// 根据歌曲原始文件路径，从磁盘缓存中读取已提取的封面图片。
class _AlbumCover extends ConsumerStatefulWidget {
  const _AlbumCover({required this.artworkPath});

  /// 歌曲的原始文件路径（用于定位封面缓存）
  final String artworkPath;

  @override
  ConsumerState<_AlbumCover> createState() => _AlbumCoverState();
}

class _AlbumCoverState extends ConsumerState<_AlbumCover> {
  Future<List<int>?>? _future;

  @override
  void initState() {
    super.initState();
    final extractor = ref.read(localArtworkExtractorProvider);
    _future = extractor.getArtworkBytes(widget.artworkPath);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<int>?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done ||
            !snapshot.hasData ||
            snapshot.data == null) {
          return const Icon(Icons.album_rounded, size: 22);
        }
        return Image.memory(
          Uint8List.fromList(snapshot.data!),
          fit: BoxFit.cover,
          width: 48,
          height: 48,
          errorBuilder: (_, _, _) => const Icon(Icons.album_rounded, size: 22),
        );
      },
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onScan, required this.localeCode});

  final Future<void> Function() onScan;
  final String localeCode;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.library_music_rounded,
              size: 44,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              AppI18n.tByLocaleCode(localeCode, 'local.empty'),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 16),
            AppButton.filledIcon(
              onPressed: onScan,
              icon: const Icon(Icons.folder_open_rounded),
              label: Text(AppI18n.tByLocaleCode(localeCode, 'local.scan')),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.localeCode,
    required this.onRetry,
  });

  final String message;
  final String localeCode;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.error_outline_rounded,
              size: 42,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
            AppButton.filled(
              onPressed: onRetry,
              child: Text(AppI18n.tByLocaleCode(localeCode, 'local.rescan')),
            ),
          ],
        ),
      ),
    );
  }
}

/// macOS 扫描文件夹管理视图
class _FolderManagerView extends ConsumerStatefulWidget {
  const _FolderManagerView({required this.localeCode});

  final String localeCode;

  @override
  ConsumerState<_FolderManagerView> createState() => _FolderManagerViewState();
}

class _FolderManagerViewState extends ConsumerState<_FolderManagerView> {
  List<ScanFolder> _folders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadFolders();
  }

  Future<void> _loadFolders() async {
    final dao = ref.read(localMusicDaoProvider);
    final folders = await dao.getScanFolders('macos');
    setState(() {
      _folders = folders;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: AppActivityIndicator());
    }
    return Column(
      children: <Widget>[
        Expanded(
          child: _folders.isEmpty
              ? Center(
                  child: Text(
                    AppI18n.tByLocaleCode(
                      widget.localeCode,
                      'local.empty.folder',
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: _folders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final folder = _folders[index];
                    return _FolderListItem(
                      folder: folder,
                      localeCode: widget.localeCode,
                      onToggle: (enabled) async {
                        final dao = ref.read(localMusicDaoProvider);
                        await dao.toggleScanFolder(
                          'macos',
                          folder.path,
                          enabled,
                        );
                        _loadFolders();
                      },
                      onDelete: () => _confirmDelete(folder),
                    );
                  },
                ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          child: SizedBox(
            width: double.infinity,
            child: AppButton.outlinedIcon(
              onPressed: _addFolder,
              icon: const Icon(Icons.create_new_folder_rounded),
              label: Text(
                AppI18n.tByLocaleCode(widget.localeCode, 'local.folder.add'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _addFolder() async {
    if (Platform.isMacOS) {
      // macOS：使用原生文件夹选择器（NSOpenPanel）
      try {
        final path = await _getDirectoryPath();
        if (path != null && path.isNotEmpty) {
          final dao = ref.read(localMusicDaoProvider);
          await dao.addScanFolder('macos', path);
          _loadFolders();
        }
      } catch (e) {
        if (mounted) {
          AppMessageService.showError(
            AppI18n.tByLocaleCode(
              widget.localeCode,
              'local.folder.permission_error',
            ),
          );
        }
      }
    } else {
      // 其他平台：文本输入
      final path = await showAppDialog<String>(
        context: context,
        builder: (context) {
          final controller = TextEditingController();
          return AppAlertDialog(
            title: Text(
              AppI18n.tByLocaleCode(widget.localeCode, 'local.folder.add'),
            ),
            content: AppTextField(
              controller: controller,
              decoration: const InputDecoration(
                hintText: '/path/to/music/folder',
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  AppI18n.tByLocaleCode(widget.localeCode, 'common.cancel'),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(controller.text),
                child: Text(
                  AppI18n.tByLocaleCode(widget.localeCode, 'common.confirm'),
                ),
              ),
            ],
          );
        },
      );
      if (path != null && path.isNotEmpty) {
        final dao = ref.read(localMusicDaoProvider);
        await dao.addScanFolder('macos', path);
        _loadFolders();
      }
    }
  }

  /// 调用原生目录选择器（macOS 上为 NSOpenPanel）
  Future<String?> _getDirectoryPath() {
    return getDirectoryPath(
      confirmButtonText: AppI18n.tByLocaleCode(
        widget.localeCode,
        'local.folder.add',
      ),
    );
  }

  Future<void> _confirmDelete(ScanFolder folder) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text(
          AppI18n.tByLocaleCode(widget.localeCode, 'local.folder.delete'),
        ),
        content: Text(folder.path),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              AppI18n.tByLocaleCode(widget.localeCode, 'common.cancel'),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(
              AppI18n.tByLocaleCode(widget.localeCode, 'common.confirm'),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final dao = ref.read(localMusicDaoProvider);
      await dao.removeScanFolder('macos', folder.path);
      _loadFolders();
    }
  }
}

class _FolderListItem extends StatelessWidget {
  const _FolderListItem({
    required this.folder,
    required this.localeCode,
    required this.onToggle,
    required this.onDelete,
  });

  final ScanFolder folder;
  final String localeCode;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEnabled = folder.enabled == 1;
    return AppListTile(
      leading: Icon(
        Icons.folder_rounded,
        color: isEnabled
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(
        folder.path,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isEnabled ? null : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Switch(value: isEnabled, onChanged: onToggle),
          AppIconButton(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
            color: theme.colorScheme.error,
          ),
        ],
      ),
    );
  }
}
