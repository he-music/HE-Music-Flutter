import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/features/lyrics_overlay/application/overlay_lyrics_service.dart';
import 'package:he_music_flutter/features/lyrics_overlay/presentation/providers/overlay_lyrics_provider.dart';
import 'package:he_music_flutter/features/my/domain/entities/favorite_song_status_state.dart';
import 'package:he_music_flutter/features/my/presentation/providers/favorite_song_status_providers.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_feature_state.dart';
import 'package:he_music_flutter/features/online/presentation/controllers/online_controller.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/playback_notification_controls_provider.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_audio_provider.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late HeAudioHandler handler;
  late _TestOnlineController online;
  late _TestOverlay overlay;

  setUp(() {
    handler = HeAudioHandler(disposeOverride: (_) async {});
    addTearDown(handler.disposeHandler);
    overlay = _TestOverlay();
    online = _TestOnlineController();
    container = ProviderContainer(
      overrides: [
        heAudioHandlerProvider.overrideWithValue(handler),
        appConfigProvider.overrideWith(_TestConfig.new),
        playerControllerProvider.overrideWith(_TestPlayer.new),
        favoriteSongStatusProvider.overrideWith(_TestFavorites.new),
        overlayLyricsServiceProvider.overrideWithValue(overlay),
        onlineControllerProvider.overrideWith(() => online),
      ],
    );
    addTearDown(container.dispose);
    handler.mediaItem.add(_mediaItem('qq'));
    container.listen(playbackNotificationControlsBindingProvider, (_, _) {});
  });

  List<MediaControl> controls() => handler.playbackState.value.controls;

  Future<void> tap(MediaControl control) {
    final action = control.customAction!;
    return handler.customAction(action.name, action.extras);
  }

  test(
    'keeps transport controls and toggles the matching online favorite',
    () async {
      expect(controls().take(3), [
        MediaControl.skipToPrevious,
        MediaControl.play,
        MediaControl.skipToNext,
      ]);
      expect(handler.playbackState.value.androidCompactActionIndices, [
        0,
        1,
        2,
      ]);
      final heart = controls()[3];
      expect(heart.androidIcon, 'drawable/playback_widget_favorite_off');
      await tap(heart);
      expect(online.favorites, [(id: '42', platform: 'qq', like: true)]);
      await container.pump();
      expect(
        container
            .read(favoriteSongStatusProvider.notifier)
            .contains(songId: '42', platform: 'qq'),
        isTrue,
      );
      final selected = controls()[3];
      expect(selected.androidIcon, 'drawable/playback_widget_favorite_on');

      await tap(heart); // Stale action from before the icon update.
      expect(online.favorites, [(id: '42', platform: 'qq', like: true)]);
      await tap(selected);
      await container.pump();
      expect(
        controls()[3].androidIcon,
        'drawable/playback_widget_favorite_off',
      );
      expect(online.favorites.last, (id: '42', platform: 'qq', like: false));
    },
  );

  test(
    'hides the favorite when the session switches to a local track',
    () async {
      final heart = controls()[3];
      (container.read(playerControllerProvider.notifier) as _TestPlayer)
          .switchToLocal();
      handler.mediaItem.add(_mediaItem('local'));
      await tap(heart);
      await container.pump();
      expect(controls(), hasLength(4));
      expect(controls().last.androidIcon, 'drawable/media_lyrics_off');
      expect(online.favorites, isEmpty);
    },
  );

  test(
    'toggles the shared lyrics setting only if Android permission is granted',
    () async {
      final off = controls().last;
      await tap(off);
      expect(container.read(appConfigProvider).enableDesktopLyric, isFalse);

      overlay.permissionGranted = true;
      await tap(off);
      await container.pump();
      expect(container.read(appConfigProvider).enableDesktopLyric, isTrue);
      expect(controls().last.androidIcon, 'drawable/media_lyrics_on');

      await tap(controls().last);
      await container.pump();
      expect(container.read(appConfigProvider).enableDesktopLyric, isFalse);
      expect(controls().last.androidIcon, 'drawable/media_lyrics_off');
    },
  );
}

MediaItem _mediaItem(String platform) => MediaItem(
  id: '42',
  title: 'Track',
  extras: {HeAudioHandler.mediaItemPlatformExtra: platform},
);

class _TestPlayer extends PlayerController {
  @override
  PlayerPlaybackState build() => PlayerPlaybackState.initial([
    const PlayerTrack(id: '42', title: 'Track', platform: 'qq'),
    const PlayerTrack(id: '42', title: 'Local', platform: 'local'),
  ]);

  void switchToLocal() => state = state.copyWith(currentIndex: 1);
}

class _TestFavorites extends FavoriteSongStatusController {
  @override
  FavoriteSongStatusState build() =>
      const FavoriteSongStatusState(ready: true, songKeys: {});
}

class _TestOnlineController extends OnlineController {
  final favorites = <({String id, String platform, bool like})>[];

  @override
  OnlineFeatureState build() => OnlineFeatureState.initial;

  @override
  Future<void> toggleSongFavorite({
    required String songId,
    required String platform,
    required bool like,
  }) async {
    favorites.add((id: songId, platform: platform, like: like));
    final status = ref.read(favoriteSongStatusProvider.notifier);
    if (like) {
      status.addSong(songId: songId, platform: platform);
    } else {
      status.removeSong(songId: songId, platform: platform);
    }
  }
}

class _TestConfig extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial.copyWith(authToken: 'token');

  @override
  void setEnableDesktopLyric(bool value) =>
      state = state.copyWith(enableDesktopLyric: value);
}

class _TestOverlay extends OverlayLyricsService {
  var permissionGranted = false;

  @override
  Future<bool> isPermissionGranted() async => permissionGranted;
}
