import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_message_service.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/adaptive_action_menu.dart';
import '../../../../shared/widgets/app_activity_indicator.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/helpers/song_detail_navigation_helper.dart';
import '../../../../shared/models/he_music_models.dart';
import '../../../../shared/widgets/song_sort_button.dart';
import '../../../../shared/widgets/music_detail_slivers.dart';
import '../../../../shared/widgets/song_list_item.dart';
import '../../../../shared/widgets/scroll_to_top_overlay.dart';
import '../../../online/domain/entities/online_platform.dart';
import '../../../online/presentation/providers/online_providers.dart';
import '../../../player/domain/entities/player_queue_source.dart';
import '../../../player/presentation/providers/player_providers.dart';
import '../../domain/entities/downloaded_song.dart';
import '../providers/download_providers.dart';
import '../providers/downloaded_music_providers.dart';
import 'download_action_menu.dart';

class DownloadedMusicContent extends ConsumerStatefulWidget {
  const DownloadedMusicContent({
    required this.locale,
    required this.onOpenTasks,
    super.key,
  });

  final String locale;
  final VoidCallback onOpenTasks;

  @override
  ConsumerState<DownloadedMusicContent> createState() =>
      _DownloadedMusicContentState();
}

class _DownloadedMusicContentState extends ConsumerState<DownloadedMusicContent>
    with WidgetsBindingObserver {
  final Set<String> _busySongs = {};
  final _scrollController = ScrollController();
  String text(String key) => AppI18n.tByLocaleCode(widget.locale, key);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(downloadedArtworkProvider);
      ref.invalidate(downloadedSongsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final songs = ref.watch(sortedDownloadedSongsProvider);
    return songs.when(
      loading: () => const Center(child: AppActivityIndicator()),
      error: (error, stack) => Center(
        child: AppButton.text(
          onPressed: () => ref.invalidate(downloadedSongsProvider),
          child: Text(text('common.retry')),
        ),
      ),
      data: (allSongs) {
        final playable = allSongs
            .where((song) => song.isAvailable)
            .toList(growable: false);
        if (allSongs.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                text('download.library.empty'),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return Column(
          children: [
            MusicDetailPlayAllHeaderBox(
              key: const Key('downloaded-music-play-all'),
              trailing: SongSortButton(
                enabled: allSongs.isNotEmpty,
                allowDuration: false,
                allowSize: allSongs.every(
                  (song) => song.task.totalBytes != null,
                ),
                onChanged: (_) => _syncQueueOrder(),
              ),
              countText: AppI18n.formatByLocaleCode(
                widget.locale,
                'detail.play_all_count',
                {'count': '${playable.length}'},
              ),
              enabled: playable.isNotEmpty,
              onPlayAll: () => unawaited(_playAll(playable)),
            ),
            Expanded(
              child: ScrollToTopOverlay(
                controller: _scrollController,
                child: ListView.builder(
                  itemCount: allSongs.length,
                  controller: _scrollController,
                  itemBuilder: (context, index) {
                    final song = allSongs[index];
                    final task = song.task;
                    return Consumer(
                      builder: (context, ref, child) {
                        final cover = ref
                            .watch(
                              downloadedArtworkProvider(task.artworkPath ?? ''),
                            )
                            .value;
                        return SongListItem(
                          key: ValueKey('downloaded-song-${song.id}'),
                          data: SongListItemData(
                            title: task.title,
                            artistAlbumText: [task.artist, task.album]
                                .whereType<String>()
                                .where((value) => value.isNotEmpty)
                                .join(' · '),
                            subtitleText: song.isAvailable
                                ? '${task.effectiveFileExtension.toUpperCase()} · ${task.quality.label}'
                                : text('download.library.missing'),
                            coverBytes: cover,
                            isCurrent: ref.watch(
                              playerControllerProvider.select(
                                (state) =>
                                    state.displayTrack?.path == song.filePath,
                              ),
                            ),
                          ),
                          onTap: song.isAvailable
                              ? () => unawaited(_playSong(song))
                              : null,
                          onMoreTap: () => unawaited(_showActions(song)),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  PlayerQueueSource get _queueSource => PlayerQueueSource(
    routePath: AppRoutes.downloads,
    queryParameters: const {'tab': 'downloaded'},
    title: text('download.library.title'),
  );

  Future<void> _syncQueueOrder() => _run(() async {
    final songs = ref.read(sortedDownloadedSongsProvider).value;
    if (songs == null) return;
    await ref
        .read(playerControllerProvider.notifier)
        .reorderQueueForSource(
          songs
              .where((song) => song.isAvailable)
              .map((song) {
                final track = downloadedSongToTrack(song);
                return IdPlatformInfo(
                  id: track.id,
                  platform: track.platform ?? 'local',
                );
              })
              .toList(growable: false),
          source: _queueSource,
        );
  });
  Future<void> _playAll(List<DownloadedSong> songs) => _play(
    () => ref
        .read(playerControllerProvider.notifier)
        .replaceQueue(
          songs.map(downloadedSongToTrack).toList(growable: false),
          queueSource: _queueSource,
        ),
  );

  Future<void> _playSong(DownloadedSong song) => _play(
    () => ref
        .read(playerControllerProvider.notifier)
        .insertNextAndPlay(downloadedSongToTrack(song)),
  );

  Future<void> _play(Future<void> Function() action) => _run(() async {
    await action();
    if (ref.read(playerControllerProvider).playbackFailure != null) {
      ref.invalidate(downloadedSongsProvider);
    }
  });

  Future<void> _showActions(DownloadedSong song) async {
    final songId = song.task.songId?.trim() ?? '';
    final platform = song.task.platform?.trim() ?? '';
    final platforms =
        ref.read(onlinePlatformsProvider).value ?? const <OnlinePlatform>[];
    final canViewSheetMusic = canListSongSheetMusic(
      songId: songId,
      platformId: platform,
      platforms: platforms,
    );
    final action = await showDownloadActionMenu<String>(
      context: context,
      title: song.task.title,
      items: [
        if (song.isAvailable)
          AdaptiveActionMenuItem(
            value: 'queue',
            icon: Icons.queue_music_rounded,
            label: text('download.library.add_to_queue'),
          ),
        if (canViewSheetMusic)
          AdaptiveActionMenuItem(
            value: 'sheet_music',
            icon: Icons.library_music_outlined,
            label: text('song.action.view_sheet_music'),
          ),
        AdaptiveActionMenuItem(
          value: 'redownload',
          enabled: !_busySongs.contains(song.id),
          icon: Icons.download_rounded,
          label: text('download.library.redownload'),
        ),
        AdaptiveActionMenuItem(
          value: 'remove',
          icon: Icons.remove_circle_outline_rounded,
          label: text('download.library.remove'),
          destructive: true,
        ),
      ],
    );
    if (!mounted || action == null) return;
    await _run(() async {
      switch (action) {
        case 'queue':
          await ref
              .read(playerControllerProvider.notifier)
              .appendTrack(downloadedSongToTrack(song));
          if (mounted) {
            AppMessageService.showSuccess(
              text('download.library.added_to_queue'),
            );
          }
        case 'sheet_music':
          openSongSheetMusicPage(
            context: context,
            songId: songId,
            platformId: platform,
            title: song.task.title,
          );
        case 'redownload':
          if (!_busySongs.add(song.id)) return;
          try {
            await ref
                .read(downloadControllerProvider.notifier)
                .redownloadSavedSong(song.task);
            if (mounted) widget.onOpenTasks();
          } finally {
            _busySongs.remove(song.id);
          }
        case 'remove':
          await ref.read(downloadedMusicRepositoryProvider).remove(song.id);
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) AppMessageService.showError(text('download.library.failed'));
    }
  }
}
