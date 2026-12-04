import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/features/my/domain/entities/favorite_song_status_state.dart';
import 'package:he_music_flutter/features/my/presentation/providers/favorite_song_status_providers.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_feature_state.dart';
import 'package:he_music_flutter/features/online/presentation/controllers/online_controller.dart';
import 'package:he_music_flutter/features/online/presentation/providers/online_providers.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_play_mode.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_playback_state.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/controllers/player_controller.dart';
import 'package:he_music_flutter/features/player/presentation/providers/playback_widget_controls_provider.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/shared/utils/favorite_song_key.dart';

const _channel = MethodChannel('com.hemusic/playback_widget_controls');
const _qq = PlayerTrack(id: '42', title: 'Track', platform: 'qq');
const _otherPlatform = PlayerTrack(id: '42', title: 'Track', platform: 'kuwo');

class _Config extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial.copyWith(authToken: 'token');

  void logout() => state = state.copyWith(clearToken: true);
}

class _Account extends AuthSessionRevision {
  @override
  void advance() => state++;
}

class _Player extends PlayerController {
  var cycleCalls = 0;
  Future<void>? pendingCycle;

  @override
  PlayerPlaybackState build() =>
      PlayerPlaybackState.initial([_qq, _otherPlatform]);

  @override
  Future<void> cyclePlayMode() async {
    cycleCalls++;
    await pendingCycle;
    state = state.copyWith(playMode: PlayerPlayMode.shuffle);
  }
}

class _Favorites extends FavoriteSongStatusController {
  @override
  FavoriteSongStatusState build() => FavoriteSongStatusState.initial;

  void setFavorites(List<PlayerTrack> tracks) =>
      state = FavoriteSongStatusState(
        ready: true,
        songKeys: {
          for (final track in tracks)
            buildFavoriteSongKey(songId: track.id, platform: track.platform!),
        },
      );
}

class _Online extends OnlineController {
  final calls = <({String id, String platform, bool like})>[];
  Future<void>? pending;

  @override
  OnlineFeatureState build() => OnlineFeatureState.initial;

  @override
  Future<void> toggleSongFavorite({
    required String songId,
    required String platform,
    required bool like,
  }) async {
    calls.add((id: songId, platform: platform, like: like));
    await pending;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late ProviderContainer container;
  late _Player player;
  late _Favorites favorites;
  late _Online online;
  late List<MethodCall> published;

  setUp(() {
    published = [];
    messenger.setMockMethodCallHandler(
      _channel,
      (call) async => published.add(call),
    );
    container = ProviderContainer.test(
      overrides: [
        appConfigProvider.overrideWith(_Config.new),
        authSessionRevisionProvider.overrideWith(_Account.new),
        playerControllerProvider.overrideWith(_Player.new),
        favoriteSongStatusProvider.overrideWith(_Favorites.new),
        onlineControllerProvider.overrideWith(_Online.new),
      ],
    );
    player = container.read(playerControllerProvider.notifier) as _Player;
    favorites =
        container.read(favoriteSongStatusProvider.notifier) as _Favorites;
    online = container.read(onlineControllerProvider.notifier) as _Online;
    container.read(playbackWidgetControlsBindingProvider);
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  });

  Future<Object?> native(String method, [Object? arguments]) {
    final reply = Completer<Object?>();
    unawaited(
      messenger.handlePlatformMessage(
        _channel.name,
        _channel.codec.encodeMethodCall(MethodCall(method, arguments)),
        (bytes) {
          try {
            reply.complete(_channel.codec.decodeEnvelope(bytes!));
          } catch (error, stack) {
            reply.completeError(error, stack);
          }
        },
      ),
    );
    return reply.future;
  }

  Object? lastFavorite() =>
      published.lastWhere((call) => call.method == 'favoriteChanged').arguments;

  Object? lastMode() =>
      published.lastWhere((call) => call.method == 'playModeChanged').arguments;

  test(
    'publishes ready favorites for the stable online track even when paused',
    () async {
      expect(published.single.method, 'controlsBridgeReady');
      await native('watchControls', true);
      expect(lastFavorite(), isNull);

      player.updateState(
        (state) => state.copyWith(isPlaybackSessionActive: true),
      );
      await container.pump();
      expect(lastFavorite(), isNull);
      favorites.setFavorites([_otherPlatform]);
      await container.pump();
      expect(lastFavorite(), {
        'id': '42',
        'platform': 'qq',
        'liked': false,
        'authRevision': 0,
      });
      final count = published.length;
      player.updateState(
        (state) => state.copyWith(isPlaybackSessionActive: false),
      );
      await container.pump();
      expect(published, hasLength(count));
      player.updateState(
        (state) => state.copyWith(position: const Duration(seconds: 1)),
      );
      await container.pump();
      expect(published, hasLength(count));

      player.updateState((state) => state.copyWith(requestedTransitionId: 1));
      await container.pump();
      expect(lastFavorite(), isNull);
      player.updateState(
        (state) =>
            state.copyWith(currentIndex: 1, clearRequestedTransitionId: true),
      );
      await container.pump();
      expect(lastFavorite(), {
        'id': '42',
        'platform': 'kuwo',
        'liked': true,
        'authRevision': 0,
      });
      player.updateState(
        (state) => state.copyWith(
          queue: [
            const PlayerTrack(id: '42', title: 'Local', platform: 'local'),
          ],
          currentIndex: 0,
        ),
      );
      await container.pump();
      expect(lastFavorite(), isNull);
      player.updateState((state) => state.copyWith(queue: [_qq]));
      await container.pump();
      (container.read(appConfigProvider.notifier) as _Config).logout();
      await container.pump();
      expect(lastFavorite(), isNull);

      await native('watchControls', false);
      final stoppedCount = published.length;
      favorites.setFavorites([_qq]);
      await container.pump();
      expect(published, hasLength(stoppedCount));
      expect(await native('toggleFavorite', lastFavorite()), isFalse);
      expect(online.calls, isEmpty);
    },
  );

  test(
    'routes matching toggles through the existing controller, rejects stale and busy clicks',
    () async {
      player.updateState(
        (state) => state.copyWith(isPlaybackSessionActive: true),
      );
      favorites.setFavorites([]);
      await native('watchControls', true);
      final first = lastFavorite()! as Map<Object?, Object?>;
      expect(
        await native('toggleFavorite', {...first, 'platform': 'kuwo'}),
        isFalse,
      );
      expect(await native('toggleFavorite', {...first, 'id': 'old'}), isFalse);
      container.read(authSessionRevisionProvider.notifier).advance();
      await container.pump();
      expect(await native('toggleFavorite', first), isFalse);

      final request = Completer<void>();
      online.pending = request.future;
      final click = lastFavorite();
      final result = native('toggleFavorite', click);
      expect(await native('toggleFavorite', click), isFalse);
      expect(online.calls, [(id: '42', platform: 'qq', like: true)]);
      request.complete();
      expect(await result, isTrue);
      expect(
        lastFavorite(),
        click,
      ); // A request alone does not change the heart.

      favorites.setFavorites([_qq]);
      await container.pump();
      expect(await native('toggleFavorite', click), isFalse);
      expect(await native('toggleFavorite', lastFavorite()), isTrue);
      expect(online.calls.last, (id: '42', platform: 'qq', like: false));
    },
  );

  test(
    'syncs play mode while paused and delegates only current, allowed clicks',
    () async {
      player.updateState((state) => state.copyWith(queue: []));
      await native('watchControls', true);
      expect(lastMode(), isNull);
      expect(await native('cyclePlayMode', 'sequence'), isFalse);

      (container.read(appConfigProvider.notifier) as _Config).logout();
      player.updateState(
        (state) => state.copyWith(
          queue: [
            const PlayerTrack(id: 'file', title: 'Local', platform: 'local'),
          ],
        ),
      );
      await container.pump();
      expect(lastMode(), {'mode': 'sequence', 'canCycle': true});

      final pending = Completer<void>();
      player.pendingCycle = pending.future;
      final result = native('cyclePlayMode', 'sequence');
      expect(await native('cyclePlayMode', 'sequence'), isFalse);
      pending.complete();
      expect(await result, isTrue);
      await container.pump();
      expect(lastMode(), {'mode': 'shuffle', 'canCycle': true});
      expect(await native('cyclePlayMode', 'sequence'), isFalse);

      player.updateState(
        (state) => state.copyWith(playMode: PlayerPlayMode.single),
      );
      await container.pump();
      expect(lastMode(), {'mode': 'single', 'canCycle': true});
      player.updateState((state) => state.copyWith(isRadioMode: true));
      await container.pump();
      expect(lastMode(), {'mode': 'single', 'canCycle': false});
      expect(await native('cyclePlayMode', 'single'), isFalse);

      player.updateState((state) => state.copyWith(queue: []));
      await container.pump();
      expect(lastMode(), isNull);
      await native('watchControls', false);
      final stoppedCount = published.length;
      player.updateState(
        (state) => state.copyWith(queue: [_qq], isRadioMode: false),
      );
      await container.pump();
      expect(published, hasLength(stoppedCount));
      expect(await native('cyclePlayMode', 'single'), isFalse);
      expect(player.cycleCalls, 1);
    },
  );
}
