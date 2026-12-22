import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/app_message_service.dart';
import '../../../../app/config/app_config_controller.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../core/network/network_error_message.dart';
import '../../../../shared/constants/layout_tokens.dart';
import '../../../../shared/helpers/detail_cover_preview_helper.dart';
import '../../../../shared/song/actions/detail_song_action_handler.dart';
import '../../../../shared/helpers/song_batch_helpers.dart';
import '../../../../shared/helpers/song_detail_navigation_helper.dart';
import '../../../../shared/providers/song_sort_providers.dart';
import '../../../../shared/widgets/adaptive_action_menu.dart';
import '../../../../shared/widgets/song_sort_button.dart';
import '../../../../shared/utils/compact_number_formatter.dart';
import '../../../../shared/widgets/detail_description_sheet.dart';
import '../../../../shared/utils/share_link_builder.dart';
import '../../../../shared/widgets/music_detail_share_button.dart';
import '../../../../shared/widgets/detail_page_shell.dart';
import '../../../../shared/widgets/song_detail_scroll_view.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/music_detail_slivers.dart';
import '../../../../shared/song/widgets/song_info_list_section.dart';
import '../../../../shared/widgets/song_list_count.dart';
import '../../../../shared/widgets/song_batch_action_bar.dart';
import '../../../../shared/models/song_list_pagination.dart';
import '../../../my/presentation/providers/favorite_collection_status_providers.dart';
import '../../../online/presentation/providers/online_providers.dart';
import '../../../player/domain/entities/player_queue_source.dart';
import '../../domain/entities/playlist_detail_content.dart';
import '../../domain/entities/playlist_detail_request.dart';
import '../../domain/entities/playlist_detail_song.dart';
import '../../domain/entities/playlist_detail_state.dart';
import '../providers/playlist_detail_providers.dart';

class PlaylistDetailPage extends ConsumerStatefulWidget {
  const PlaylistDetailPage({
    required this.id,
    required this.platform,
    required this.title,
    super.key,
  });

  final String id;
  final String platform;
  final String title;

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  late final PlaylistDetailRequest _request;
  late final DetailSongActionHandler _songActions;
  bool _isBatchMode = false;
  bool _submittingBatch = false;
  Set<String> _selectedSongKeys = <String>{};

  @override
  void initState() {
    super.initState();
    _request = PlaylistDetailRequest(
      id: widget.id,
      platform: widget.platform,
      title: widget.title,
    );
    _songActions = DetailSongActionHandler(
      ref: ref,
      paginationResolver: () {
        final state = ref.read(
          playlistDetailControllerProvider(_request.cacheKey),
        );
        if (state.songsLoading) return null;
        return SongListPagination(
          path: '/v1/playlist/songs',
          parameters: {'id': widget.id, 'platform': widget.platform},
          nextPageIndex: state.pageIndex + 1,
          pageSize: state.pageSize,
          hasMore: state.hasMore,
        );
      },
      queueSource: PlayerQueueSource(
        routePath: AppRoutes.playlistDetail,
        queryParameters: <String, String>{
          'id': widget.id,
          'platform': widget.platform,
          'title': widget.title,
        },
        title: widget.title,
      ),
    );
    Future.microtask(() {
      ref
          .read(playlistDetailControllerProvider(_request.cacheKey).notifier)
          .initialize(_request);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = playlistDetailControllerProvider(_request.cacheKey);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final content = state.content;

    if (content == null) {
      if (state.loading) {
        return DetailPageShell(child: DetailLoadingBody(title: widget.title));
      }
      return DetailPageShell(
        child: _buildPlaceholderBody(
          context: context,
          state: state,
          onRetry: () => controller.retry(_request),
        ),
      );
    }

    final songs =
        state.hasMore || state.songsLoading || state.songsErrorMessage != null
        ? content.songs
        : ref.watch(sortedSongInfoProvider(content.songs));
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
      child: _buildDetailBody(
        context: context,
        content: content,
        songsLoading: state.songsLoading,
        songsErrorMessage: state.songsErrorMessage,
        loadingMore: state.loadingMore,
        hasMore: state.hasMore,
        loadMoreErrorMessage: state.loadMoreErrorMessage,
        onRetrySongs: () => controller.retrySongs(_request),
        onLoadMore: () => controller.loadMore(_request),
      ),
    );
  }

  Widget _buildPlaceholderBody({
    required BuildContext context,
    required PlaylistDetailState state,
    required VoidCallback onRetry,
  }) {
    if (state.loading) {
      return DetailLoadingBody(title: widget.title);
    }
    if (state.errorMessage != null) {
      return DetailErrorBody(message: state.errorMessage!, onRetry: onRetry);
    }
    return Center(
      child: Text(
        AppI18n.t(ref.read(appConfigProvider), 'detail.no_playlist_content'),
      ),
    );
  }

  Widget _buildDetailBody({
    required BuildContext context,
    required PlaylistDetailContent content,
    required bool songsLoading,
    required String? songsErrorMessage,
    required bool loadingMore,
    required bool hasMore,
    required String? loadMoreErrorMessage,
    required Future<void> Function() onRetrySongs,
    required Future<void> Function() onLoadMore,
  }) {
    final title = content.title.trim().isEmpty ? widget.title : content.title;
    final subtitle = content.subtitle.trim();
    final coverUrl = content.coverUrl.trim();
    final description = content.description;
    final canSort = !hasMore && !songsLoading && songsErrorMessage == null;
    final songs = canSort
        ? ref.watch(sortedSongInfoProvider(content.songs))
        : content.songs;
    final isFavorited = ref.watch(
      favoriteCollectionStatusProvider.select(
        (state) => state.playlistKeys.contains(
          '${widget.id.trim()}|${widget.platform.trim()}',
        ),
      ),
    );
    final metaItems = _buildMetaItems(context, content, songs.length);
    final canViewComments = ref.watch(
      onlinePlatformsProvider.select(
        (platforms) => platformSupportsComments(
          platformId: widget.platform,
          platforms: platforms.value ?? const [],
        ),
      ),
    );

    return SongDetailScrollView(
      batchMode: _isBatchMode,
      headerSliverBuilder: (context, innerBoxIsScrolled) {
        return <Widget>[
          MusicDetailSliverAppBar(
            title: title,
            subtitle: subtitle,
            coverUrl: coverUrl,
            description: description,
            metaItems: metaItems,
            actions: <Widget>[
              MusicDetailShareButton(
                resource: ShareLinkResource.playlist,
                id: widget.id,
                platform: widget.platform,
              ),
              MusicDetailActionButton(
                onPressed: () => unawaited(
                  _togglePlaylistFavorite(
                    isFavorited,
                    title: title,
                    coverUrl: coverUrl,
                    creator: subtitle,
                  ),
                ),
                icon: Icon(
                  isFavorited
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isFavorited
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
                tooltip: isFavorited
                    ? AppI18n.t(
                        ref.read(appConfigProvider),
                        'detail.favorite.remove_playlist',
                      )
                    : AppI18n.t(
                        ref.read(appConfigProvider),
                        'detail.favorite.add_playlist',
                      ),
              ),
              if (canViewComments) _buildPlaylistActions(context, title),
            ],
            onPreviewCover: () => _previewCover(title, coverUrl),
            onBack: _isBatchMode
                ? () => _setBatchMode(false)
                : () => context.appPopOrGo(),
            onShowDescription: () => showDetailDescriptionSheet(
              context,
              title: title,
              text: description,
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: MusicDetailPlayAllHeader(
              height: MusicDetailPlayAllHeader.heightFor(context),
              trailing: SongSortButton(
                enabled: canSort && songs.isNotEmpty,
                allowDuration: songs.every((song) => song.duration > 0),
                allowSize:
                    songs.isNotEmpty &&
                    songs.every((song) => song.size != null),
                onChanged: (_) => _songActions.syncQueueOrder(
                  ref.read(sortedSongInfoProvider(content.songs)),
                ),
              ),
              countText: AppI18n.format(
                ref.read(appConfigProvider),
                'detail.play_all_count',
                <String, String>{'count': '${songs.length}'},
              ),
              onPlayAll: () => _songActions.playAll(context, songs),
              onBatchAction: songs.isEmpty ? null : () => _setBatchMode(true),
              batchMode: _isBatchMode,
              selectedCount: _songActions
                  .collectSelectedSongs(songs, _selectedSongKeys)
                  .length,
              allSelected: areAllLoadedSongsSelected(
                songs,
                _selectedSongKeys,
                songIdOf: (song) => song.id,
                platformOf: (song) => song.platform,
              ),
              onSelectAll: songs.isEmpty
                  ? null
                  : () => _selectAllLoadedSongs(songs),
              onCancelBatch: _isBatchMode ? () => _setBatchMode(false) : null,
            ),
          ),
        ];
      },
      body: Padding(
        padding: const EdgeInsets.fromLTRB(
          LayoutTokens.listItemInnerGutter,
          0,
          LayoutTokens.listItemInnerGutter,
          0,
        ),
        child: SongInfoListSection(
          songs: songs,
          enableLocateCurrent: true,
          initialLoading: songsLoading && songs.isEmpty,
          errorMessage: songsErrorMessage,
          onRetry: onRetrySongs,
          enablePaging: true,
          loadingMore: loadingMore,
          hasMore: hasMore,
          onLoadMore: onLoadMore,
          loadMoreErrorMessage: loadMoreErrorMessage,
          onRetryLoadMore: onLoadMore,
          resolveSongCover: _songActions.resolveCoverUrl,
          resolvePlatformId: _songActions.resolvePlatformId,
          onTapSong: (song, coverUrl, index) =>
              _songActions.playSongFromList(context, songs, index),
          onLikeSong: (song) => _songActions.toggleSongFavorite(song),
          onMoreSong: (song, coverUrl) => _songActions.showSongActions(
            context: context,
            song: song,
            coverUrl: coverUrl,
          ),
          empty: Center(
            child: Text(
              AppI18n.t(ref.read(appConfigProvider), 'detail.empty_songs'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).hintColor,
              ),
            ),
          ),
          batchMode: _isBatchMode,
          selectedSongKeys: _selectedSongKeys,
          onToggleSongSelection: _toggleSongSelection,
        ),
      ),
    );
  }

  Widget _buildPlaylistActions(BuildContext context, String title) {
    final config = ref.read(appConfigProvider);
    return AdaptiveActionMenu<VoidCallback>(
      menuKey: const ValueKey('playlist-detail-actions'),
      tooltip: AppI18n.t(config, 'common.more'),
      icon: const Icon(Icons.more_horiz_rounded),
      items: [
        AdaptiveActionMenuItem(
          value: () {
            final uri = Uri(
              path: AppRoutes.onlineComments,
              queryParameters: {
                'id': widget.id,
                'resource_type': 'playlist',
                'platform': widget.platform,
                'title': title,
              },
            );
            context.push(uri.toString());
          },
          label: AppI18n.t(config, 'comments.title'),
          icon: Icons.mode_comment_outlined,
        ),
      ],
      onSelected: (action) => action(),
    );
  }

  List<MusicDetailMetaItem> _buildMetaItems(
    BuildContext context,
    PlaylistDetailContent content,
    int fallbackSongCount,
  ) {
    final locale = Localizations.localeOf(context);
    final items = <MusicDetailMetaItem>[];
    final playCount = content.playCount.trim();
    final songCount = content.songCount.trim();
    if (playCount.isNotEmpty) {
      items.add(
        MusicDetailMetaItem(
          icon: Icons.headphones_rounded,
          label: AppI18n.format(
            ref.read(appConfigProvider),
            'detail.play_count',
            <String, String>{
              'count': formatCompactPlayCount(playCount, locale),
            },
          ),
        ),
      );
    }
    final state = ref.read(playlistDetailControllerProvider(_request.cacheKey));
    items.add(
      MusicDetailMetaItem(
        icon: Icons.music_note_rounded,
        label: '$fallbackSongCount',
        child: SongListCount(
          key: const ValueKey('playlist-song-count'),
          loadedCount: state.songs.length,
          totalCount: state.totalCount > state.songs.length
              ? state.totalCount
              : int.tryParse(songCount),
          hasMore: state.hasMore,
          loading: state.songsLoading || state.loadingMore,
          error: state.loadMoreErrorMessage,
          onLoadAll: () => ref
              .read(
                playlistDetailControllerProvider(_request.cacheKey).notifier,
              )
              .loadAll(_request),
        ),
      ),
    );
    return items;
  }

  Future<void> _previewCover(String title, String coverUrl) {
    return showDetailCoverPreview(
      context: context,
      ref: ref,
      title: title,
      imageUrl: coverUrl,
    );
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

  void _toggleSongSelection(PlaylistDetailSong song) {
    final key = buildSongBatchKey(songId: song.id, platform: song.platform);
    setState(() {
      if (_selectedSongKeys.contains(key)) {
        _selectedSongKeys.remove(key);
      } else {
        _selectedSongKeys.add(key);
      }
    });
  }

  void _selectAllLoadedSongs(List<PlaylistDetailSong> songs) {
    final nextSelection = buildLoadedSongBatchKeys(
      songs,
      songIdOf: (song) => song.id,
      platformOf: (song) => song.platform,
    );
    setState(() {
      _selectedSongKeys =
          nextSelection.isNotEmpty &&
              nextSelection.every(_selectedSongKeys.contains)
          ? <String>{}
          : nextSelection;
    });
  }

  Future<void> _playSelectedSongs(List<PlaylistDetailSong> songs) async {
    final success = await _songActions.playSelectedSongs(
      context,
      songs: songs,
      selectedSongKeys: _selectedSongKeys,
      submittingBatch: _submittingBatch,
    );
    if (mounted && success) {
      _setBatchMode(false);
    }
  }

  Future<void> _appendSelectedSongsToQueue(
    List<PlaylistDetailSong> songs,
  ) async {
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

  Future<void> _addSelectedSongsToPlaylist(
    List<PlaylistDetailSong> songs,
  ) async {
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

  Future<void> _togglePlaylistFavorite(
    bool isFavorited, {
    required String title,
    required String coverUrl,
    required String creator,
  }) async {
    try {
      await ref
          .read(onlineControllerProvider.notifier)
          .togglePlaylistFavorite(
            playlistId: widget.id,
            platform: widget.platform,
            name: title,
            cover: coverUrl,
            creator: creator,
            like: !isFavorited,
          );
    } catch (error) {
      AppMessageService.showError(
        NetworkErrorMessage.resolve(error) ??
            AppI18n.t(
              ref.read(appConfigProvider),
              'detail.favorite.playlist_failed',
            ),
      );
    }
  }
}
