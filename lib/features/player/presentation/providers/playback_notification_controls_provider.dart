import 'dart:async';
import 'dart:developer' as developer;

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../core/audio/he_audio_handler.dart';
import '../../../lyrics_overlay/presentation/providers/overlay_lyrics_provider.dart';
import '../../../online/presentation/providers/online_providers.dart';
import 'current_playback_favorite_provider.dart';
import 'player_audio_provider.dart';

const _toggleFavorite = 'he_music.notification.toggleFavorite';
const _toggleDesktopLyrics = 'he_music.notification.toggleDesktopLyrics';

final playbackNotificationControlsBindingProvider = Provider<void>((ref) {
  final handler = ref.watch(heAudioHandlerProvider);
  var favoriteBusy = false;
  var lyricsBusy = false;

  ({String id, Object? platform})? trackOf(MediaItem? item) => item == null
      ? null
      : (
          id: item.id.trim(),
          platform: item.extras?[HeAudioHandler.mediaItemPlatformExtra],
        );

  CurrentPlaybackFavorite? favoriteForMediaItem(
    CurrentPlaybackFavorite? favorite,
  ) {
    final track = trackOf(handler.mediaItem.value);
    if (favorite == null ||
        track?.id != favorite.id ||
        track?.platform != favorite.platform) {
      return null;
    }
    return favorite;
  }

  Future<void> onAction(
    String action, {
    required CurrentPlaybackFavorite? publishedFavorite,
    required bool publishedLyricsEnabled,
  }) async {
    switch (action) {
      case _toggleFavorite:
        final favorite = favoriteForMediaItem(
          ref.read(currentPlaybackFavoriteProvider),
        );
        if (favoriteBusy || favorite == null || favorite != publishedFavorite) {
          return;
        }
        favoriteBusy = true;
        try {
          await ref
              .read(onlineControllerProvider.notifier)
              .toggleSongFavorite(
                songId: favorite.id,
                platform: favorite.platform,
                like: !favorite.liked,
              );
        } catch (error, stack) {
          developer.log(
            'Media notification favorite action failed',
            error: error,
            stackTrace: stack,
          );
        } finally {
          favoriteBusy = false;
        }
      case _toggleDesktopLyrics:
        final enabled = ref.read(appConfigProvider).enableDesktopLyric;
        if (lyricsBusy || enabled != publishedLyricsEnabled) return;
        lyricsBusy = true;
        try {
          // Initial permission must be granted from the app, not System UI.
          if (!enabled &&
              !await ref
                  .read(overlayLyricsServiceProvider)
                  .isPermissionGranted()) {
            return;
          }
          if (!ref.mounted ||
              ref.read(appConfigProvider).enableDesktopLyric != enabled) {
            return;
          }
          ref.read(appConfigProvider.notifier).setEnableDesktopLyric(!enabled);
        } catch (error, stack) {
          developer.log(
            'Media notification desktop lyrics action failed',
            error: error,
            stackTrace: stack,
          );
        } finally {
          lyricsBusy = false;
        }
    }
  }

  void publishControls(CurrentPlaybackFavorite? song) {
    final favorite = favoriteForMediaItem(song);
    final config = ref.read(appConfigProvider);
    final lyricsEnabled = config.enableDesktopLyric;
    String label(String key) => AppI18n.tByLocaleCode(config.localeCode, key);

    handler.setNotificationControls(
      [
        if (favorite != null)
          MediaControl.custom(
            androidIcon: favorite.liked
                ? 'drawable/playback_widget_favorite_on'
                : 'drawable/playback_widget_favorite_off',
            label: label(
              favorite.liked
                  ? 'detail.favorite.remove_song'
                  : 'detail.favorite.add_song',
            ),
            name: _toggleFavorite,
            extras: {
              'id': favorite.id,
              'platform': favorite.platform,
              // audio_service preserves strings and integers in Android bundles.
              'liked': favorite.liked ? 1 : 0,
              'authRevision': favorite.authRevision,
            },
          ),
        MediaControl.custom(
          androidIcon: lyricsEnabled
              ? 'drawable/media_lyrics_on'
              : 'drawable/media_lyrics_off',
          label: label(
            lyricsEnabled
                ? 'player.notification.disable_desktop_lyric'
                : 'player.notification.enable_desktop_lyric',
          ),
          name: _toggleDesktopLyrics,
          extras: {'enabled': lyricsEnabled ? 1 : 0},
        ),
      ],
      onAction: (action) => onAction(
        action,
        publishedFavorite: favorite,
        publishedLyricsEnabled: lyricsEnabled,
      ),
    );
  }

  void publishCurrentControls() =>
      publishControls(ref.read(currentPlaybackFavoriteProvider));

  ref.listen(
    currentPlaybackFavoriteProvider,
    (_, favorite) => publishControls(favorite),
  );
  ref.listen(
    appConfigProvider.select(
      (config) => (config.enableDesktopLyric, config.localeCode),
    ),
    (_, _) => publishCurrentControls(),
  );
  final mediaSubscription = handler.mediaItem
      .map(trackOf)
      .distinct()
      .listen((_) => publishCurrentControls());
  ref.onDispose(() {
    unawaited(mediaSubscription.cancel());
    handler.setNotificationControls(const []);
  });
  publishCurrentControls();
});
