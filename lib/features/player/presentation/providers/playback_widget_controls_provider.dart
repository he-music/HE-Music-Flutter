import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../online/presentation/providers/online_providers.dart';
import '../../domain/entities/player_play_mode.dart';
import 'current_playback_favorite_provider.dart';
import 'player_providers.dart';

typedef _WidgetPlayMode = ({PlayerPlayMode mode, bool canCycle});

final _playbackWidgetPlayModeProvider = Provider<_WidgetPlayMode?>((ref) {
  return ref.watch(
    playerControllerProvider.select((state) {
      // Android gates clicks on the MediaSession, which can remain live while paused.
      if (state.currentTrack == null) {
        return null;
      }
      return (mode: state.playMode, canCycle: !state.isRadioMode);
    }),
  );
});

const _channel = MethodChannel('com.hemusic/playback_widget_controls');

final playbackWidgetControlsBindingProvider = Provider<void>((ref) {
  ProviderSubscription<CurrentPlaybackFavorite?>? favoriteSubscription;
  ProviderSubscription<_WidgetPlayMode?>? modeSubscription;
  var favoriteBusy = false;
  var modeBusy = false;

  _channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'watchControls':
        if (call.arguments == true) {
          favoriteSubscription ??= ref.listen(currentPlaybackFavoriteProvider, (
            _,
            song,
          ) {
            unawaited(_publishFavorite(song));
          });
          modeSubscription ??= ref.listen(_playbackWidgetPlayModeProvider, (
            _,
            mode,
          ) {
            unawaited(_publishMode(mode));
          });
          unawaited(_publishFavorite(favoriteSubscription!.read()));
          unawaited(_publishMode(modeSubscription!.read()));
        } else {
          favoriteSubscription?.close();
          favoriteSubscription = null;
          modeSubscription?.close();
          modeSubscription = null;
        }
        return null;
      case 'toggleFavorite':
        final song = favoriteSubscription?.read();
        final args = call.arguments;
        if (favoriteBusy ||
            song == null ||
            args is! Map ||
            args['id'] != song.id ||
            args['platform'] != song.platform ||
            args['liked'] != song.liked ||
            args['authRevision'] != song.authRevision) {
          return false;
        }
        favoriteBusy = true;
        try {
          await ref
              .read(onlineControllerProvider.notifier)
              .toggleSongFavorite(
                songId: song.id,
                platform: song.platform,
                like: !song.liked,
              );
          return true;
        } finally {
          favoriteBusy = false;
        }
      case 'cyclePlayMode':
        final mode = modeSubscription?.read();
        if (modeBusy ||
            mode == null ||
            !mode.canCycle ||
            call.arguments != mode.mode.name) {
          return false;
        }
        modeBusy = true;
        try {
          await ref.read(playerControllerProvider.notifier).cyclePlayMode();
          return true;
        } finally {
          modeBusy = false;
        }
      default:
        throw MissingPluginException();
    }
  });
  unawaited(_notifyNative('controlsBridgeReady'));
  ref.onDispose(() => _channel.setMethodCallHandler(null));
});

Future<void> _publishFavorite(CurrentPlaybackFavorite? song) => _notifyNative(
  'favoriteChanged',
  song == null
      ? null
      : {
          'id': song.id,
          'platform': song.platform,
          'liked': song.liked,
          'authRevision': song.authRevision,
        },
);

Future<void> _publishMode(_WidgetPlayMode? mode) => _notifyNative(
  'playModeChanged',
  mode == null ? null : {'mode': mode.mode.name, 'canCycle': mode.canCycle},
);

Future<void> _notifyNative(String method, [Object? arguments]) async {
  try {
    await _channel.invokeMethod<void>(method, arguments);
  } on MissingPluginException {
    // Native attachment requests the latest state once the activity connects.
  } on PlatformException catch (error) {
    developer.log('Playback widget controls channel: ${error.code}');
  }
}
