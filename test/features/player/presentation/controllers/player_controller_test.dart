import 'dart:async';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

import '../../../../core/audio/native_audio_test_support.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_online_audio_quality.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/core/audio/audio_handler_player_adapter.dart';
import 'package:he_music_flutter/core/audio/audio_player_port.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/features/online/data/online_api_client.dart';
import 'package:he_music_flutter/features/player/data/providers/player_progress_providers.dart';
import 'package:he_music_flutter/features/player/data/datasources/player_queue_data_source.dart';
import 'package:he_music_flutter/features/player/data/providers/player_queue_providers.dart'
    show playerQueueDataSourceProvider;
import 'package:he_music_flutter/features/player/presentation/providers/player_history_provider.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_history_item.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_play_mode.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_queue_snapshot.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_queue_source.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_audio_provider.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_playback_api_provider.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:he_music_flutter/features/radio/presentation/providers/radio_providers.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';
import 'package:he_music_flutter/shared/models/song_list_page.dart';
import 'package:he_music_flutter/shared/models/song_list_pagination.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'cycles and persists play mode without starting paused playback',
    () async {
      final audio = _SourceReorderAudioPlayerPort();
      final store = _CountingQueueDataSource();
      final container = ProviderContainer.test(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audio),
          playerQueueDataSourceProvider.overrideWithValue(store),
        ],
      );
      addTearDown(audio.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(_buildQueue(), autoplay: false);
      expect(
        container.read(playerControllerProvider).playMode,
        PlayerPlayMode.sequence,
      );

      for (final mode in [
        PlayerPlayMode.shuffle,
        PlayerPlayMode.single,
        PlayerPlayMode.sequence,
      ]) {
        await controller.cyclePlayMode();
        expect(container.read(playerControllerProvider).playMode, mode);
        expect((await store.readQueue())!.playMode, mode);
        expect(audio.shuffleValues.last, mode == PlayerPlayMode.shuffle);
        expect(audio.playCallCount, 0);
      }
    },
  );

  test(
    'append 100 tracks with one queue sync and one persisted snapshot',
    () async {
      final audio = _SourceReorderAudioPlayerPort();
      final store = _CountingQueueDataSource();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audio),
          playerQueueDataSourceProvider.overrideWithValue(store),
        ],
      );
      addTearDown(audio.dispose);
      addTearDown(container.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      PlayerTrack track(int n) => PlayerTrack(
        id: 'track-$n',
        title: 'Track $n',
        path: '/fixtures/$n.wav',
        platform: 'local',
      );
      final existing = List.generate(100, track);
      final additions = [
        existing[49].copyWith(title: 'Duplicate'),
        ...List.generate(99, (index) => track(100 + index)),
      ];
      await controller.replaceQueue(existing, startIndex: 49, autoplay: false);
      await controller.setPlayMode(PlayerPlayMode.shuffle);
      audio.emitPlaying(true);
      audio.emitPosition(Duration.zero);
      audio.emitPosition(const Duration(seconds: 23));
      audio.emitBufferedPosition(const Duration(seconds: 45));
      await Future<void>.delayed(Duration.zero);
      final syncs = audio.setQueueCallCount;
      final saves = store.saveCount;
      final plays = audio.playCallCount;
      final pauses = audio.pauseCalls;
      final seeks = audio.seekPositions.length;
      final before = container.read(playerControllerProvider);

      await controller.appendTracks(additions);

      expect(audio.setQueueCallCount - syncs, 1);
      expect(store.saveCount - saves, 1);
      expect(audio.lastSetQueueForceReloadCurrent, isFalse);
      expect(audio.playCallCount, plays);
      expect(audio.pauseCalls, pauses);
      expect(audio.seekPositions, hasLength(seeks));
      final after = container.read(playerControllerProvider);
      expect(after.currentTrack, same(before.currentTrack));
      expect(after.currentIndex, 49);
      expect(after.position, const Duration(seconds: 23));
      expect(after.bufferedPosition, const Duration(seconds: 45));
      expect(after.isPlaying, isTrue);
      expect(after.playMode, PlayerPlayMode.shuffle);
      final expected = [
        ...existing,
        ...additions,
      ].map((track) => (track.id, track.title));
      expect(
        audio.lastQueueTracks.map((track) => (track.id, track.title)),
        expected,
      );
      final restored = (await store.readQueue())!;
      expect(restored.currentIndex, 49);
      expect(restored.playMode, PlayerPlayMode.shuffle);
      expect(restored.queue.map((track) => (track.id, track.title)), expected);
    },
  );

  test('empty batch is a no-op and first batch stays paused', () async {
    final audio = _FakeAudioPlayerPort();
    final store = _CountingQueueDataSource();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audio),
        playerQueueDataSourceProvider.overrideWithValue(store),
      ],
    );
    addTearDown(audio.dispose);
    addTearDown(container.dispose);
    final controller = container.read(playerControllerProvider.notifier);
    await controller.appendTracks(const []);
    expect(audio.setQueueCallCount, 0);
    expect(store.saveCount, 0);
    await controller.appendTracks(_buildQueue());
    expect(audio.setQueueCallCount, 1);
    expect(store.saveCount, 1);
    expect(audio.playCallCount, 0);
    expect(container.read(playerControllerProvider).isPlaying, isFalse);
    expect((await store.readQueue())!.queue.map((track) => track.id), [
      'song-1',
      'song-2',
    ]);
  });

  test(
    'append a batch exits radio and restores the previous play mode',
    () async {
      final audio = _SourceReorderAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audio),
        ],
      );
      addTearDown(audio.dispose);
      addTearDown(container.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.setPlayMode(PlayerPlayMode.shuffle);
      final tracks = _buildQueue();
      await controller.replaceQueue(
        [tracks.first],
        autoplay: false,
        isRadioMode: true,
        currentRadioId: 'radio',
        currentRadioPlatform: 'qq',
      );
      expect(
        container.read(playerControllerProvider).playMode,
        PlayerPlayMode.sequence,
      );
      await controller.appendTracks(tracks);
      final state = container.read(playerControllerProvider);
      expect(state.isRadioMode, isFalse);
      expect(state.currentRadioId, isNull);
      expect(state.previousPlayModeBeforeRadio, isNull);
      expect(state.playMode, PlayerPlayMode.shuffle);
      expect(audio.shuffleValues.last, isTrue);
      expect(state.queue.map((track) => track.id), [
        'song-1',
        'song-1',
        'song-2',
      ]);
    },
  );

  test(
    'append a batch keeps the paused position across queue restore',
    () async {
      ProviderContainer createContainer(_FakeAudioPlayerPort audio) {
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWith(_TestAppConfigController.new),
            audioPlayerPortProvider.overrideWithValue(audio),
          ],
        );
        addTearDown(audio.dispose);
        addTearDown(container.dispose);
        return container;
      }

      final audio = _FakeAudioPlayerPort();
      final container = createContainer(audio);
      final controller = container.read(playerControllerProvider.notifier);
      final tracks = _buildQueue();
      const position = Duration(seconds: 23);
      await controller.replaceQueue([tracks.first], autoplay: false);
      audio.emitPlaying(true);
      audio.emitPosition(Duration.zero);
      audio.emitPosition(position);
      await Future<void>.delayed(Duration.zero);
      await controller.togglePlayPause();
      audio.emitPlaying(false);
      await Future<void>.delayed(Duration.zero);
      await controller.appendTracks([tracks.last, tracks.first]);
      expect(container.read(playerControllerProvider).position, position);
      expect(audio.playCallCount, 0);

      final restartedAudio = _FakeAudioPlayerPort();
      final restarted = createContainer(restartedAudio);
      await restarted.read(playerControllerProvider.notifier).initialize();
      final restored = restarted.read(playerControllerProvider);
      expect(restored.queue.map((track) => track.id), [
        'song-1',
        'song-2',
        'song-1',
      ]);
      expect(restored.position, position);
      expect(restartedAudio.seekPositions, [position]);
      expect(restartedAudio.playCallCount, 0);
    },
  );

  test(
    'cold radio restore does not resolve its source before later queue actions',
    () async {
      final firstAudio = _FakeAudioPlayerPort();
      final first = ProviderContainer.test(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(firstAudio),
        ],
      );
      addTearDown(firstAudio.dispose);
      await first
          .read(playerControllerProvider.notifier)
          .replaceQueue(
            _buildQueue(),
            autoplay: false,
            isRadioMode: true,
            currentRadioId: 'radio-42',
            currentRadioPlatform: 'netease',
            currentRadioPageIndex: 1,
          );
      first.dispose();

      final restartedAudio = _FakeAudioPlayerPort()
        ..setQueueErrorWhenSourceNotDeferred = StateError(
          'cold restore resolved a source',
        );
      final restarted = ProviderContainer.test(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(restartedAudio),
        ],
      );
      addTearDown(restartedAudio.dispose);
      final controller = restarted.read(playerControllerProvider.notifier);

      await controller.initialize();
      expect(restartedAudio.lastSetQueueDeferCurrentSource, isTrue);

      restartedAudio.setQueueErrorWhenSourceNotDeferred = null;
      await controller.replaceQueue([_buildQueue().last], autoplay: false);
      expect(restarted.read(playerControllerProvider).isRadioMode, isFalse);
      expect(
        restarted.read(playerControllerProvider).currentTrack?.id,
        'song-2',
      );
    },
  );

  for (final currentAllowed in [true, false]) {
    test(
      'permission switch preserves offline tracks and ${currentAllowed ? 'playing source' : 'stops revoked source'}',
      () async {
        final audioPlayer = _SourceReorderAudioPlayerPort();
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWith(_TestAppConfigController.new),
            audioPlayerPortProvider.overrideWithValue(audioPlayer),
          ],
        );
        addTearDown(container.dispose);
        addTearDown(audioPlayer.dispose);
        final controller = container.read(playerControllerProvider.notifier);
        await controller.replaceQueue(
          const [
            PlayerTrack(
              id: 'revoked',
              title: 'Revoked',
              platform: 'private',
              url: 'https://cdn.example/private.mp3',
            ),
            PlayerTrack(
              id: 'allowed',
              title: 'Allowed',
              platform: 'public',
              duration: Duration(minutes: 3),
              url: 'https://cdn.example/public.mp3',
            ),
            PlayerTrack(
              id: 'download',
              title: 'Download',
              platform: 'private',
              path: '/tmp/download.mp3',
            ),
            PlayerTrack(
              id: 'local',
              title: 'Local',
              platform: 'local',
              url: '/tmp/local.mp3',
            ),
          ],
          startIndex: currentAllowed ? 1 : 0,
          autoplay: false,
        );
        audioPlayer.emitPlaying(true);
        audioPlayer.emitPosition(Duration.zero);
        audioPlayer.emitPosition(const Duration(seconds: 23));
        await Future<void>.delayed(Duration.zero);
        final plays = audioPlayer.playCallCount;
        await controller.retainAvailablePlatforms({'public'});
        final after = container.read(playerControllerProvider);
        expect(after.queue.map((track) => track.id), [
          'allowed',
          'download',
          'local',
        ]);
        expect(after.currentTrack?.id, 'allowed');
        expect(after.isPlaying, currentAllowed);
        expect(audioPlayer.playCallCount, plays);
        if (currentAllowed) {
          expect(after.position, const Duration(seconds: 23));
          expect(audioPlayer.lastSetQueueForceReloadCurrent, isFalse);
        }
      },
    );
  }
  for (final initialDuration in [null, const Duration(seconds: 272)]) {
    test(
      'parsed duration backfills history only when seconds differ from $initialDuration',
      () async {
        final audioPlayer = _FakeAudioPlayerPort();
        final history = _DurationHistoryDataSource();
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWith(_TestAppConfigController.new),
            audioPlayerPortProvider.overrideWithValue(audioPlayer),
            playerHistoryDataSourceProvider.overrideWithValue(history),
          ],
        );
        addTearDown(container.dispose);
        addTearDown(audioPlayer.dispose);
        final controller = container.read(playerControllerProvider.notifier);
        await controller.replaceQueue([
          PlayerTrack(
            id: 'duration',
            title: 'Duration',
            platform: 'local',
            url: '/tmp/duration.mp3',
            duration: initialDuration,
          ),
        ]);
        final before = (await history.listHistory()).single;
        expect(before.duration, initialDuration?.inSeconds);
        audioPlayer.emitDuration(const Duration(milliseconds: 272999));
        await Future<void>.delayed(Duration.zero);
        await history.watchHistory().firstWhere(
          (items) => items.single.duration == 272,
        );
        expect(history.durationUpdates, initialDuration == null ? 1 : 0);
        expect(
          container.read(playerControllerProvider).currentTrack?.duration,
          const Duration(milliseconds: 272999),
        );

        audioPlayer.emitDuration(const Duration(milliseconds: 273999));
        final updated = await history.watchHistory().firstWhere(
          (items) => items.single.duration == 273,
        );
        expect(updated.single.playedAt, before.playedAt);
        final writes = history.durationUpdates;
        audioPlayer.emitDuration(const Duration(milliseconds: 273100));
        audioPlayer.emitDuration(null);
        audioPlayer.emitDuration(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(history.durationUpdates, writes);
        expect((await history.listHistory()).single.duration, 273);
      },
    );
  }

  const source = PlayerQueueSource(
    routePath: '/playlist',
    queryParameters: {'id': 'list-1', 'platform': 'qq'},
    title: 'Original title',
  );
  const equivalentSource = PlayerQueueSource(
    routePath: '/playlist',
    queryParameters: {'platform': 'qq', 'id': 'list-1'},
    title: 'Renamed title',
  );

  for (final playing in [false, true]) {
    for (final mode in PlayerPlayMode.values) {
      test('source reorder preserves playback ($playing, $mode)', () async {
        final audioPlayer = _SourceReorderAudioPlayerPort();
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWith(_TestAppConfigController.new),
            audioPlayerPortProvider.overrideWithValue(audioPlayer),
          ],
        );
        addTearDown(container.dispose);
        addTearDown(audioPlayer.dispose);
        final controller = container.read(playerControllerProvider.notifier);
        final queue = _buildQueue();
        await controller.replaceQueue([queue[0]], autoplay: false);
        await controller.replaceQueue(
          queue,
          startIndex: 1,
          autoplay: false,
          queueSource: source,
        );
        await controller.setPlayMode(mode);
        audioPlayer.emitPlaying(playing);
        audioPlayer.emitPosition(Duration.zero);
        audioPlayer.emitPosition(const Duration(seconds: 23));
        audioPlayer.emitBufferedPosition(const Duration(seconds: 45));
        await Future<void>.delayed(Duration.zero);
        final before = container.read(playerControllerProvider);
        final calls = audioPlayer.setQueueCallCount;
        final plays = audioPlayer.playCallCount;
        final pauses = audioPlayer.pauseCalls;
        final seeks = audioPlayer.seekPositions.length;
        final shuffleCalls = audioPlayer.shuffleValues.length;
        expect(
          await controller.reorderQueueForSource([
            IdPlatformInfo(id: queue[1].id, platform: 'qq'),
            IdPlatformInfo(id: queue[0].id, platform: 'qq'),
          ], source: equivalentSource),
          isTrue,
        );
        final after = container.read(playerControllerProvider);
        expect(after.queue[0], same(before.queue[1]));
        expect(after.queue[1], same(before.queue[0]));
        expect(after.currentTrack, same(before.currentTrack));
        expect(after.currentIndex, 0);
        expect(after.position, const Duration(seconds: 23));
        expect(after.bufferedPosition, const Duration(seconds: 45));
        expect(after.isPlaying, playing);
        expect(after.isPlaybackSessionActive, before.isPlaybackSessionActive);
        expect(after.playMode, mode);
        expect(after.queueSource, same(before.queueSource));
        expect(after.previousQueueSnapshot, same(before.previousQueueSnapshot));
        expect(audioPlayer.setQueueCallCount, calls + 1);
        expect(audioPlayer.lastSetQueueForceReloadCurrent, isFalse);
        expect(audioPlayer.lastQueueInitialIndex, 0);
        expect(
          audioPlayer.lastQueueTracks.map((t) => t.id),
          after.queue.map((t) => t.id),
        );
        expect(audioPlayer.lastQueueTracks.first.url, before.currentTrack!.url);
        expect(audioPlayer.playCallCount, plays);
        expect(audioPlayer.pauseCalls, pauses);
        expect(audioPlayer.seekPositions.length, seeks);
        expect(audioPlayer.shuffleValues.length, shuffleCalls + 1);
        expect(audioPlayer.shuffleValues.last, mode == PlayerPlayMode.shuffle);
        final stored = await const PlayerQueueDataSource().readQueue();
        expect(stored!.queue.map((t) => t.id), after.queue.map((t) => t.id));
        expect(stored.currentIndex, 0);
        expect(stored.playMode, mode);
        expect(stored.source!.title, source.title);
        expect(stored.previousSnapshot!.queue.single.id, queue[0].id);

        final unchanged = container.read(playerControllerProvider);
        expect(
          await controller.reorderQueueForSource([
            IdPlatformInfo(id: queue[1].id, platform: 'qq'),
            IdPlatformInfo(id: queue[0].id, platform: 'qq'),
          ], source: equivalentSource),
          isFalse,
        );
        expect(container.read(playerControllerProvider), same(unchanged));
        expect(audioPlayer.setQueueCallCount, calls + 1);
        expect(audioPlayer.shuffleValues.length, shuffleCalls + 1);
      });
    }
  }

  test(
    'source reorder handles duplicate occurrences without losing current instance',
    () async {
      final harness = await _createTargetPreviewHarness();
      final controller = harness.container.read(
        playerControllerProvider.notifier,
      );
      final first = _buildQueue()[1];
      final second = first.copyWith(
        title: 'second occurrence',
        url: 'https://example.com/other.mp3',
      );
      final other = _buildQueue()[0];
      await controller.replaceQueue(
        [first, other, second],
        startIndex: 2,
        autoplay: false,
        queueSource: source,
      );
      final before = harness.container.read(playerControllerProvider);
      expect(
        await controller.reorderQueueForSource([
          IdPlatformInfo(id: first.id, platform: 'qq'),
          IdPlatformInfo(id: first.id, platform: 'qq'),
          IdPlatformInfo(id: other.id, platform: 'qq'),
        ], source: source),
        isTrue,
      );
      final after = harness.container.read(playerControllerProvider);
      expect(after.queue[0], same(before.queue[0]));
      expect(after.queue[1], same(before.queue[2]));
      expect(after.currentTrack, same(before.currentTrack));
      expect(after.currentIndex, 1);
      expect(
        harness.audioPlayer.lastQueueTracks[1].url,
        before.currentTrack!.url,
      );
    },
  );

  test(
    'source reorder rejects changed source, membership, multiplicity and radio without mutation',
    () async {
      final harness = await _createTargetPreviewHarness();
      final controller = harness.container.read(
        playerControllerProvider.notifier,
      );
      final queue = _buildQueue();
      final reversed = [
        IdPlatformInfo(id: queue[1].id, platform: 'qq'),
        IdPlatformInfo(id: queue[0].id, platform: 'qq'),
      ];
      Future<void> rejects(
        List<IdPlatformInfo> songs,
        PlayerQueueSource requested,
      ) async {
        final before = harness.container.read(playerControllerProvider);
        final calls = harness.audioPlayer.setQueueCallCount;
        expect(
          await controller.reorderQueueForSource(songs, source: requested),
          isFalse,
        );
        expect(harness.container.read(playerControllerProvider), same(before));
        expect(harness.audioPlayer.setQueueCallCount, calls);
      }

      await controller.replaceQueue(
        queue,
        autoplay: false,
        queueSource: source,
      );
      await rejects(
        reversed,
        const PlayerQueueSource(
          routePath: '/album',
          queryParameters: {'id': 'list-1', 'platform': 'qq'},
          title: 'Other route',
        ),
      );
      await rejects(
        reversed,
        const PlayerQueueSource(
          routePath: '/playlist',
          queryParameters: {'id': 'list-2', 'platform': 'qq'},
          title: 'Other query',
        ),
      );
      await rejects([reversed[0]], source);
      await rejects([reversed[0], reversed[0]], source);
      await rejects([
        reversed[0],
        IdPlatformInfo(id: queue[0].id, platform: 'netease'),
      ], source);
      await rejects([
        reversed[0],
        IdPlatformInfo(id: 'missing', platform: 'qq'),
      ], source);
      await controller.appendTrack(
        const PlayerTrack(id: 'manual', title: 'Manual', platform: 'qq'),
      );
      await rejects(reversed, source);
      await controller.replaceQueue(
        queue,
        autoplay: false,
        queueSource: source,
      );
      await controller.removeTrackAt(0);
      await rejects(reversed, source);
      await controller.replaceQueue(queue, autoplay: false);
      await rejects(reversed, source);
      await controller.replaceQueue(
        queue,
        autoplay: false,
        queueSource: source,
        isRadioMode: true,
        currentRadioId: 'radio',
        currentRadioPlatform: 'qq',
      );
      await rejects(reversed, source);
    },
  );

  test('反复切换上个队列不会累积嵌套历史', () async {
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
      ],
    );
    addTearDown(audioPlayer.dispose);
    addTearDown(container.dispose);
    final controller = container.read(playerControllerProvider.notifier);
    final queue = _buildQueue();
    await controller.replaceQueue([queue[0]], autoplay: false);
    await controller.replaceQueue([queue[1]], autoplay: false);
    for (var i = 0; i < 10; i++) {
      await controller.swapToPreviousQueue(autoplay: false);
      final state = container.read(playerControllerProvider);
      expect(state.currentTrack?.id, queue[i % 2].id);
      expect(
        state.previousQueueSnapshot!.queue.single.id,
        queue[(i + 1) % 2].id,
      );
      expect(state.previousQueueSnapshot!.previousSnapshot, isNull);
    }
  });

  for (final action in ['点歌', '播放全部', '立即播放']) {
    test('$action 不等待上一首的进度存储完成', () async {
      final progress = _HeldProgressDataSource();
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
          playerProgressDataSourceProvider.overrideWithValue(progress),
        ],
      );
      addTearDown(audioPlayer.dispose);
      addTearDown(container.dispose);
      addTearDown(() => progress.pending.complete());
      final controller = container.read(playerControllerProvider.notifier);
      final queue = _buildQueue();
      await controller.replaceQueue(queue, autoplay: false);
      audioPlayer.emitPlaying(true);
      await Future<void>.delayed(Duration.zero);
      final switching = switch (action) {
        '点歌' => controller.playAt(1),
        '播放全部' => controller.replaceQueue([queue[1]]),
        _ => controller.insertNextAndPlay(queue[1]),
      };
      await switching.timeout(const Duration(seconds: 1));
      expect(progress.pending.isCompleted, isFalse);
      expect(progress.savedTrack?.id, queue[0].id);
      expect(
        container.read(playerControllerProvider).currentTrack?.id,
        queue[1].id,
      );
      expect(audioPlayer.playCallCount, 1);
    });
  }

  for (final playing in [false, true]) {
    test(
      'source reorder retains loaded native source and instances ($playing)',
      () async {
        final original = JustAudioPlatform.instance;
        final native = NativeAudioTestPlatform();
        JustAudioPlatform.instance = native;
        const channel = MethodChannel('com.ryanheise.audio_session');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (_) async => null);
        addTearDown(() {
          JustAudioPlatform.instance = original;
          messenger.setMockMethodCallHandler(channel, null);
        });
        final player = AudioPlayer(handleAudioSessionActivation: false);
        final handler = HeAudioHandler(player: player);
        final container = ProviderContainer(
          overrides: [
            appConfigProvider.overrideWith(_TestAppConfigController.new),
            audioPlayerPortProvider.overrideWithValue(
              AudioHandlerPlayerAdapter(handler),
            ),
          ],
        );
        addTearDown(handler.disposeHandler);
        addTearDown(container.dispose);
        final controller = container.read(playerControllerProvider.notifier);
        final queue = List.generate(
          3,
          (i) => PlayerTrack(
            id: 'local-$i',
            title: 'Local $i',
            platform: 'local',
            path: '/tmp/local-$i.mp3',
            albumId: 'album-$i',
            mvId: 'mv-$i',
          ),
        );
        await controller.replaceQueue(
          queue,
          startIndex: 1,
          autoplay: playing,
          queueSource: source,
        );
        await controller.setPlayMode(PlayerPlayMode.shuffle);
        await controller.seek(const Duration(seconds: 23));
        await Future<void>.delayed(Duration.zero);
        final before = container.read(playerControllerProvider);
        final loadedSource = player.audioSource;
        final loadedRequest = native.current.lastLoad;
        expect(
          await controller.reorderQueueForSource([
            for (final track in queue.reversed)
              IdPlatformInfo(id: track.id, platform: 'local'),
          ], source: equivalentSource),
          isTrue,
        );
        await Future<void>.delayed(Duration.zero);
        final after = container.read(playerControllerProvider);
        expect(player.audioSource, same(loadedSource));
        expect(native.current.lastLoad, same(loadedRequest));
        expect(player.playing, playing);
        expect(after.isPlaying, playing);
        expect(after.position, before.position);
        expect(after.bufferedPosition, before.bufferedPosition);
        expect(after.currentTrack, same(before.currentTrack));
        for (var i = 0; i < 3; i++) {
          expect(after.queue[i], same(before.queue[2 - i]));
        }
        expect(
          handler.queue.value.map((t) => t.id),
          queue.reversed.map((t) => t.id),
        );
        expect(after.playMode, PlayerPlayMode.shuffle);
        expect(after.queueSource, same(before.queueSource));
        expect({after.previousPreviewIndex, after.nextPreviewIndex}, {0, 2});
      },
    );
  }

  test('播放中通过真实音频适配器点歌和替换队列能够完成', () async {
    final original = JustAudioPlatform.instance;
    final native = NativeAudioTestPlatform();
    JustAudioPlatform.instance = native;
    const channel = MethodChannel('com.ryanheise.audio_session');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() {
      JustAudioPlatform.instance = original;
      messenger.setMockMethodCallHandler(channel, null);
    });
    final player = AudioPlayer(handleAudioSessionActivation: false);
    final handler = HeAudioHandler(player: player);
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(
          AudioHandlerPlayerAdapter(handler),
        ),
      ],
    );
    addTearDown(handler.disposeHandler);
    addTearDown(container.dispose);
    final controller = container.read(playerControllerProvider.notifier);
    final queue = List.generate(
      3,
      (i) => PlayerTrack(
        id: 'local-$i',
        title: 'Local $i',
        platform: 'local',
        path: '/tmp/local-$i.mp3',
      ),
    );
    await controller.replaceQueue(queue).timeout(const Duration(seconds: 3));
    await player.playingStream.firstWhere((playing) => playing);
    await controller.playAt(1).timeout(const Duration(seconds: 3));
    expect(
      container.read(playerControllerProvider).currentTrack?.id,
      'local-1',
    );
    await controller
        .replaceQueue([queue[2]])
        .timeout(const Duration(seconds: 3));
    expect(
      container.read(playerControllerProvider).currentTrack?.id,
      'local-2',
    );
    expect(player.playing, isTrue);
  });

  test(
    'committed fallback quality survives held controller load without changing preference',
    () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final config = container.read(appConfigProvider.notifier);
      config.setWifiOnlineAudioQualityPreference(AppOnlineAudioQuality.mp3320);
      config.setLastSelectedOnlineAudioQualityName('320k');
      final preference = container.read(appConfigProvider);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.initialize();
      final gate = Completer<void>();
      audioPlayer.setQueueCompleter = gate;
      final loading = controller.replaceQueue(
        _buildQualityQueue(),
        autoplay: true,
      );
      await audioPlayer.setQueueStarted.future;
      final track = _buildQualityQueue().single.copyWith(
        bitrate: 999,
        format: 'flac',
      );
      audioPlayer.emitCustomEvent(
        _queueStateEvent(
          transitionId: 123,
          currentIndex: 0,
          manualSkipTargetActive: false,
          tracks: [
            {
              ..._trackEventMap(track),
              'links': track.links
                  .map(
                    (link) => {
                      'name': link.name,
                      'quality': link.quality,
                      'format': link.format,
                      'size': link.size,
                      'url': link.url,
                    },
                  )
                  .toList(),
            },
          ],
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playerControllerProvider).currentSelectedQualityName,
        'FLAC',
      );
      gate.complete();
      await loading;
      expect(
        container.read(playerControllerProvider).currentSelectedQualityName,
        'FLAC',
      );
      expect(
        container.read(playerControllerProvider).currentTrack?.bitrate,
        999,
      );
      audioPlayer.emitCurrentIndex(0);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playerControllerProvider).currentSelectedQualityName,
        'FLAC',
      );
      final after = container.read(appConfigProvider);
      expect(
        after.lastSelectedOnlineAudioQualityName,
        preference.lastSelectedOnlineAudioQualityName,
      );
      expect(
        after.wifiOnlineAudioQualityPreference,
        preference.wifiOnlineAudioQualityPreference,
      );
      expect(
        after.cellularOnlineAudioQualityPreference,
        preference.cellularOnlineAudioQualityPreference,
      );
    },
  );

  test('并发初始化期间应保持持久化歌曲且只绑定一次播放流', () async {
    const queueDataSource = PlayerQueueDataSource();
    await queueDataSource.saveQueue(
      queue: _buildQueue(),
      currentIndex: 1,
      playMode: PlayerPlayMode.sequence,
      isRadioMode: false,
    );
    final pendingQueueLoad = Completer<void>();
    final audioPlayer = _ReplayingStartupAudioPlayerPort()
      ..setQueueCompleter = pendingQueueLoad;
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(audioPlayer.dispose);
    final controller = container.read(playerControllerProvider.notifier);

    final first = controller.initialize();
    await audioPlayer.setQueueStarted.future;
    expect(container.read(playerControllerProvider).currentTrack?.id, 'song-2');
    final visibleTrackIds = <String?>[];
    final subscription = container.listen(playerControllerProvider, (
      previous,
      next,
    ) {
      visibleTrackIds.add(next.currentTrack?.id);
    });
    addTearDown(subscription.close);

    final second = controller.initialize();
    expect(identical(first, second), isTrue);
    pendingQueueLoad.complete();
    await Future.wait(<Future<void>>[first, second]);

    expect(audioPlayer.currentIndexListenCount, 1);
    expect(audioPlayer.setShuffleCallCount, 2);
    expect(audioPlayer.setQueueCallCount, 1);
    expect(visibleTrackIds, isNot(contains('song-1')));
    expect(visibleTrackIds, isNot(contains(null)));
    expect(container.read(playerControllerProvider).currentTrack?.id, 'song-2');
  });

  test(
    'playAt should ignore stale failure from previous track switch',
    () async {
      final apiClient = _FakeOnlineApiClient(
        handlers: <String, Future<Map<String, dynamic>> Function()>{
          'song-1': () async {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            throw Exception('stale network error');
          },
          'song-2': () async => const <String, dynamic>{
            'url': 'https://example.com/song-2.mp3',
          },
        },
      );
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
          playerPlaybackApiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 1,
        autoplay: false,
      );

      final staleFuture = controller.playAt(0).catchError((Object _) {});
      final latestFuture = controller.playAt(1);

      await latestFuture;
      await staleFuture;

      final state = container.read(playerControllerProvider);
      expect(state.currentIndex, 1);
      expect(state.currentTrack?.id, 'song-2');
      expect(state.currentTrack?.url, isEmpty);
      expect(state.errorMessage, isNull);
      expect(state.isPlaybackSessionActive, isTrue);
      expect(audioPlayer.lastQueueInitialIndex, 1);
      expect(audioPlayer.lastQueueTracks[1].url, isEmpty);
    },
  );

  test('replaceQueue 应同步未解析的远程轨道给音频层', () async {
    final apiClient = _FakeOnlineApiClient(
      handlers: <String, _SongUrlHandler>{},
    );
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
        playerPlaybackApiClientProvider.overrideWithValue(apiClient),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 0,
      autoplay: false,
    );

    expect(apiClient.requests, isEmpty);
    expect(audioPlayer.lastQueueTracks.first.platform, 'qq');
    expect(audioPlayer.lastQueueTracks.first.url, isEmpty);
  });

  test('replaceQueue 未提供来源时应清空旧队列来源', () async {
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      autoplay: false,
      queueSource: const PlayerQueueSource(
        routePath: '/playlist/detail',
        queryParameters: <String, String>{'id': 'playlist-1'},
        title: '旧歌单',
      ),
    );
    expect(container.read(playerControllerProvider).queueSource, isNotNull);

    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 1,
      autoplay: false,
    );

    expect(container.read(playerControllerProvider).queueSource, isNull);
  });

  test('playAt 在底层队列装载成功前保留正式 currentIndex', () async {
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 0,
      autoplay: false,
    );
    audioPlayer.emitDuration(const Duration(minutes: 2));
    await Future<void>.delayed(Duration.zero);
    final pendingLoad = Completer<void>();
    audioPlayer.setQueueCompleter = pendingLoad;

    final switching = controller.playAt(1);
    await Future<void>.delayed(Duration.zero);

    expect(container.read(playerControllerProvider).currentIndex, 0);
    expect(container.read(playerControllerProvider).currentTrack?.id, 'song-1');
    expect(container.read(playerControllerProvider).requestedTrackIndex, 1);
    expect(container.read(playerControllerProvider).displayTrack?.id, 'song-2');
    expect(
      container.read(playerControllerProvider).isTrackTransitioning,
      isTrue,
    );

    audioPlayer.emitDuration(null);
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(playerControllerProvider).duration,
      const Duration(minutes: 2),
    );

    audioPlayer.emitPlaying(true);
    audioPlayer.emitDuration(const Duration(minutes: 3));
    await Future<void>.delayed(Duration.zero);

    pendingLoad.complete();
    await switching;

    final state = container.read(playerControllerProvider);
    expect(state.currentIndex, 1);
    expect(state.currentTrack?.id, 'song-2');
    expect(state.requestedTrackIndex, isNull);
    expect(state.isTrackTransitioning, isFalse);
    expect(audioPlayer.lastSetQueueForceReloadCurrent, isFalse);
    expect(state.isPlaying, isTrue);
    expect(state.duration, const Duration(minutes: 3));
    expect(state.currentTrack?.duration, const Duration(minutes: 3));
    final history = await const PlayerHistoryDataSource()
        .watchHistory()
        .firstWhere(
          (items) =>
              items.any((item) => item.id == 'song-2' && item.duration == 180),
        );
    expect(history.where((item) => item.id == 'song-2').single.duration, 180);
  });

  test('currentIndex 切换时保留时长直到音频流报告新值', () async {
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 0,
      autoplay: false,
    );
    audioPlayer.emitCurrentIndex(0);
    audioPlayer.emitDuration(const Duration(minutes: 2));
    await Future<void>.delayed(Duration.zero);

    audioPlayer.emitCurrentIndex(1);
    audioPlayer.emitDuration(null);
    audioPlayer.emitDuration(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    var state = container.read(playerControllerProvider);
    expect(state.currentIndex, 1);
    expect(state.duration, const Duration(minutes: 2));

    audioPlayer.emitDuration(const Duration(minutes: 3));
    await Future<void>.delayed(Duration.zero);
    state = container.read(playerControllerProvider);
    expect(state.duration, const Duration(minutes: 3));
  });

  test('切歌加载失败时回滚 pending 展示目标', () async {
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(audioPlayer.dispose);

    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 0,
      autoplay: false,
    );
    audioPlayer.setQueueError = StateError('reload failed');

    await expectLater(controller.playAt(1), throwsStateError);

    final state = container.read(playerControllerProvider);
    expect(state.currentIndex, 0);
    expect(state.currentTrack?.id, 'song-1');
    expect(state.requestedTrackIndex, isNull);
    expect(state.isTrackTransitioning, isFalse);
    expect(state.errorMessage, 'Bad state: reload failed');
  });

  group('播放失败恢复和缓冲状态', () {
    test('播放失败事件保留类型、transition 和可重试语义', () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 0,
        autoplay: false,
      );

      audioPlayer.emitCustomEvent(<String, dynamic>{
        'type': 'playbackTransitionError',
        'transitionId': 17,
        'code': 'networkUnavailable',
        'retryable': true,
      });
      await Future<void>.delayed(Duration.zero);

      final failure = container.read(playerControllerProvider).playbackFailure;
      expect(failure, isNotNull);
      expect(failure!.transitionId, 17);
      expect(failure.code, 'networkUnavailable');
      expect(failure.retryable, isTrue);
      expect(failure.message, isNotEmpty);

      await controller.setVolume(0.5);
      expect(
        container.read(playerControllerProvider).playbackFailure?.transitionId,
        17,
      );

      audioPlayer.emitCustomEvent(<String, dynamic>{
        'type': 'playbackTransitionRecovered',
        'transitionId': 17,
      });
      await Future<void>.delayed(Duration.zero);
      expect(container.read(playerControllerProvider).playbackFailure, isNull);
    });

    test('重复播放按钮重试只强刷一次并恢复进度', () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 0,
        autoplay: false,
      );
      audioPlayer.emitPosition(Duration.zero);
      audioPlayer.emitPosition(const Duration(seconds: 42));
      audioPlayer.emitCustomEvent(<String, dynamic>{
        'type': 'playbackTransitionError',
        'transitionId': 18,
        'code': 'globalTransient',
        'retryable': true,
      });
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playerControllerProvider).position,
        const Duration(seconds: 42),
      );
      final pendingReload = Completer<void>();
      audioPlayer.setQueueCompleter = pendingReload;

      final first = controller.togglePlayPause();
      final second = controller.togglePlayPause();
      await Future<void>.delayed(Duration.zero);

      expect(audioPlayer.setQueueCallCount, 2);
      expect(audioPlayer.lastSetQueueForceReloadCurrent, isTrue);
      pendingReload.complete();
      await Future.wait(<Future<void>>[first, second]);

      expect(audioPlayer.seekPositions, <Duration>[
        const Duration(seconds: 42),
      ]);
      expect(audioPlayer.playCallCount, 1);
      expect(container.read(playerControllerProvider).playbackFailure, isNull);
    });

    test('手动重试失败时保留原可重试失败', () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 0,
        autoplay: false,
      );
      audioPlayer.emitCustomEvent(<String, dynamic>{
        'type': 'playbackTransitionError',
        'transitionId': 19,
        'code': 'globalTransient',
        'retryable': true,
      });
      await Future<void>.delayed(Duration.zero);
      audioPlayer.setQueueError = StateError('reload failed');

      await expectLater(controller.retryCurrentPlayback(), throwsStateError);

      final failure = container.read(playerControllerProvider).playbackFailure;
      expect(failure?.transitionId, 19);
      expect(failure?.retryable, isTrue);
    });

    test('缓冲位置随流更新，并在切歌和清空队列时归零', () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 0,
        autoplay: false,
      );

      audioPlayer.emitBufferedPosition(const Duration(seconds: 50));
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playerControllerProvider).bufferedPosition,
        const Duration(seconds: 50),
      );

      audioPlayer.emitCurrentIndex(1);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playerControllerProvider).bufferedPosition,
        Duration.zero,
      );

      audioPlayer.emitBufferedPosition(const Duration(seconds: 12));
      await Future<void>.delayed(Duration.zero);
      await controller.clearQueue();
      expect(
        container.read(playerControllerProvider).bufferedPosition,
        Duration.zero,
      );
    });
  });

  group('有效播放会话', () {
    test('歌词跳转恢复播放，普通跳转保持暂停', () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 0,
        autoplay: false,
      );

      await controller.seek(const Duration(seconds: 4));
      expect(audioPlayer.playCallCount, 0);

      await controller.seekFromLyric(const Duration(seconds: 8));
      expect(audioPlayer.seekPositions, <Duration>[
        const Duration(seconds: 4),
        const Duration(seconds: 8),
      ]);
      expect(audioPlayer.playCallCount, 1);

      audioPlayer.emitPlaying(true);
      await Future<void>.delayed(Duration.zero);
      await controller.seekFromLyric(const Duration(seconds: 12));
      expect(audioPlayer.playCallCount, 1);
    });

    test('playing 流建立会话，loading 保持会话，明确暂停结束会话', () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      await container.read(playerControllerProvider.notifier).initialize();

      audioPlayer.emitPlaying(true);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(playerControllerProvider).isPlaying, isTrue);
      expect(
        container.read(playerControllerProvider).isPlaybackSessionActive,
        isTrue,
      );

      audioPlayer.emitLoading(true);
      audioPlayer.emitLoading(false);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playerControllerProvider).isPlaybackSessionActive,
        isTrue,
      );

      audioPlayer.emitPlaying(false);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(playerControllerProvider).isPlaying, isFalse);
      expect(
        container.read(playerControllerProvider).isPlaybackSessionActive,
        isFalse,
      );
    });

    test('手动切歌 pending 在底层短暂停止期间保持会话', () async {
      final harness = await _createTargetPreviewHarness();

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 90, targetIndex: 1),
      );
      harness.audioPlayer.emitPlaying(false);
      await Future<void>.delayed(Duration.zero);

      var state = harness.container.read(playerControllerProvider);
      expect(state.requestedTransitionId, 90);
      expect(state.isPlaying, isFalse);
      expect(state.isPlaybackSessionActive, isTrue);

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 90, status: 'cleared'),
      );
      harness.audioPlayer.emitPlaying(false);
      await Future<void>.delayed(Duration.zero);

      state = harness.container.read(playerControllerProvider);
      expect(state.isPlaybackSessionActive, isFalse);
    });

    test('自动播放的 playAt 在装载和底层 stop 期间保持会话', () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 0,
        autoplay: false,
      );
      final pendingLoad = Completer<void>();
      audioPlayer.setQueueCompleter = pendingLoad;

      final switching = controller.playAt(1);
      await Future<void>.delayed(Duration.zero);
      audioPlayer.emitPlaying(false);
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(playerControllerProvider).isPlaybackSessionActive,
        isTrue,
      );

      pendingLoad.complete();
      await switching;
      audioPlayer.emitPlaying(false);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(playerControllerProvider).isPlaybackSessionActive,
        isFalse,
      );
    });

    test('播放中的音质切换保持会话，暂停时切换不建立会话', () async {
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
          playerPlaybackApiClientProvider.overrideWithValue(
            _FakeOnlineApiClient(handlers: <String, _SongUrlHandler>{}),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQualityQueue(),
        startIndex: 0,
        autoplay: false,
      );

      await controller.switchCurrentQualityByName('FLAC');
      expect(
        container.read(playerControllerProvider).isPlaybackSessionActive,
        isFalse,
      );

      audioPlayer.emitPlaying(true);
      await Future<void>.delayed(Duration.zero);
      final pendingSource = Completer<void>();
      audioPlayer.setSourceCompleter = pendingSource;
      final switching = controller.switchCurrentQualityByName('320k');
      await Future<void>.delayed(Duration.zero);
      audioPlayer.emitPlaying(false);
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(playerControllerProvider).isPlaybackSessionActive,
        isTrue,
      );

      pendingSource.complete();
      await switching;
    });

    test('最终播放失败和清空队列结束会话', () async {
      final harness = await _createTargetPreviewHarness();
      harness.audioPlayer.emitPlaying(true);
      await Future<void>.delayed(Duration.zero);

      harness.audioPlayer.emitCustomEvent(<String, dynamic>{
        'type': 'playbackTransitionError',
        'transitionId': 100,
        'code': 'globalTransient',
        'retryable': true,
      });
      await Future<void>.delayed(Duration.zero);
      expect(
        harness.container
            .read(playerControllerProvider)
            .isPlaybackSessionActive,
        isFalse,
      );

      harness.audioPlayer.emitPlaying(true);
      await Future<void>.delayed(Duration.zero);
      await harness.container
          .read(playerControllerProvider.notifier)
          .clearQueue();
      expect(
        harness.container
            .read(playerControllerProvider)
            .isPlaybackSessionActive,
        isFalse,
      );
      expect(harness.container.read(playerControllerProvider).queue, isEmpty);
    });

    test('播放命令失败不会留下活动会话', () async {
      final audioPlayer = _FakeAudioPlayerPort()
        ..playError = StateError('play failed');
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audioPlayer.dispose);
      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 0,
        autoplay: false,
      );

      await expectLater(controller.togglePlayPause(), throwsStateError);
      expect(
        container.read(playerControllerProvider).isPlaybackSessionActive,
        isFalse,
      );
    });
  });

  group('manualSkipTarget', () {
    test('pending 立即更新展示歌曲但不改变正式歌曲', () async {
      final harness = await _createTargetPreviewHarness();

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 10, targetIndex: 1),
      );
      await Future<void>.delayed(Duration.zero);

      final state = harness.container.read(playerControllerProvider);
      expect(state.currentIndex, 0);
      expect(state.currentTrack?.id, 'song-1');
      expect(state.requestedTrackIndex, 1);
      expect(state.requestedTrack?.id, 'song-2');
      expect(state.displayTrack?.id, 'song-2');
      expect(state.requestedTransitionId, 10);
      expect(state.isTrackTransitioning, isTrue);
    });

    test('同一 transition 可从未知目标更新为准确目标', () async {
      final harness = await _createTargetPreviewHarness();

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 11),
      );
      await Future<void>.delayed(Duration.zero);
      var state = harness.container.read(playerControllerProvider);
      expect(state.requestedTrackIndex, isNull);
      expect(state.requestedTransitionId, 11);
      expect(state.displayTrack?.id, 'song-1');

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 11, targetIndex: 2),
      );
      await Future<void>.delayed(Duration.zero);
      state = harness.container.read(playerControllerProvider);
      expect(state.requestedTrackIndex, 2);
      expect(state.displayTrack?.id, 'song-3');
    });

    test('新 transition 替换旧目标且陈旧 pending 和 clear 均被忽略', () async {
      final harness = await _createTargetPreviewHarness();

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 20, targetIndex: 1),
      );
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 21, targetIndex: 2),
      );
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 20, targetIndex: 0),
      );
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 20, status: 'cleared'),
      );
      await Future<void>.delayed(Duration.zero);

      final state = harness.container.read(playerControllerProvider);
      expect(state.requestedTransitionId, 21);
      expect(state.requestedTrackIndex, 2);
      expect(state.displayTrack?.id, 'song-3');
    });

    test('非法状态、transition、索引和歌曲身份不会污染当前目标', () async {
      final harness = await _createTargetPreviewHarness();
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 30, targetIndex: 1),
      );
      await Future<void>.delayed(Duration.zero);

      final invalidEvents = <Map<String, dynamic>>[
        _manualSkipTargetEvent(
          transitionId: 31,
          targetIndex: 2,
          status: 'loading',
        ),
        <String, dynamic>{
          ..._manualSkipTargetEvent(transitionId: 31, targetIndex: 2),
          'transitionId': '31',
        },
        _manualSkipTargetEvent(transitionId: -1, targetIndex: 2),
        _manualSkipTargetEvent(transitionId: 31, targetIndex: -1),
        _manualSkipTargetEvent(transitionId: 31, targetIndex: 99),
        <String, dynamic>{
          ..._manualSkipTargetEvent(transitionId: 31, targetIndex: 2),
          'targetTrackId': 'other-song',
        },
        <String, dynamic>{
          ..._manualSkipTargetEvent(transitionId: 31, targetIndex: 2),
          'targetTrackPlatform': 'netease',
        },
        <String, dynamic>{
          ..._manualSkipTargetEvent(transitionId: 31),
          'targetTrackId': 'song-3',
        },
      ];
      for (final event in invalidEvents) {
        harness.audioPlayer.emitCustomEvent(event);
      }
      await Future<void>.delayed(Duration.zero);

      final state = harness.container.read(playerControllerProvider);
      expect(state.requestedTransitionId, 30);
      expect(state.requestedTrackIndex, 1);
      expect(state.displayTrack?.id, 'song-2');
    });

    test('同代及更新代 clear 会回退正式歌曲并阻止同代目标复活', () async {
      final harness = await _createTargetPreviewHarness();
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 40, targetIndex: 1),
      );
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 40, status: 'cleared'),
      );
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 40, targetIndex: 2),
      );
      await Future<void>.delayed(Duration.zero);

      var state = harness.container.read(playerControllerProvider);
      expect(state.requestedTrackIndex, isNull);
      expect(state.requestedTransitionId, isNull);
      expect(state.displayTrack?.id, 'song-1');

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 41, targetIndex: 2),
      );
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 42, status: 'cleared'),
      );
      await Future<void>.delayed(Duration.zero);
      state = harness.container.read(playerControllerProvider);
      expect(state.isTrackTransitioning, isFalse);
      expect(state.displayTrack?.id, 'song-1');
    });

    test('切歌后的 queueState 应保留本地歌曲音质信息', () async {
      final harness = await _createTargetPreviewHarness();
      harness.audioPlayer.emitCustomEvent(
        _queueStateEvent(
          transitionId: 60,
          currentIndex: 0,
          manualSkipTargetActive: false,
          tracks: <Map<String, dynamic>>[
            _trackEventMap(
              const PlayerTrack(
                id: 'local-song',
                title: '本地歌曲',
                platform: 'local',
                format: 'MP3',
                bitrate: 320,
                sampleRate: 44100,
              ),
            ),
          ],
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final track = harness.container
          .read(playerControllerProvider)
          .currentTrack;
      expect(track?.platform, 'local');
      expect(track?.format, 'MP3');
      expect(track?.bitrate, 320);
      expect(track?.sampleRate, 44100);
    });

    test('活跃 queueState 保留 pending，正式提交原子更新并清理', () async {
      final harness = await _createTargetPreviewHarness();
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 50, targetIndex: 2),
      );
      await Future<void>.delayed(Duration.zero);

      harness.audioPlayer.emitCustomEvent(
        _queueStateEvent(
          transitionId: 50,
          currentIndex: 0,
          manualSkipTargetActive: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      var state = harness.container.read(playerControllerProvider);
      expect(state.currentTrack?.id, 'song-1');
      expect(state.displayTrack?.id, 'song-3');
      expect(state.isTrackTransitioning, isTrue);

      harness.audioPlayer.emitCustomEvent(
        _queueStateEvent(
          transitionId: 50,
          currentIndex: 0,
          manualSkipTargetActive: false,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      state = harness.container.read(playerControllerProvider);
      expect(state.currentTrack?.id, 'song-1');
      expect(state.displayTrack?.id, 'song-3');
      expect(state.isTrackTransitioning, isTrue);

      harness.audioPlayer.emitCustomEvent(
        _queueStateEvent(
          transitionId: 50,
          currentIndex: 2,
          manualSkipTargetActive: false,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      state = harness.container.read(playerControllerProvider);
      expect(state.currentIndex, 2);
      expect(state.currentTrack?.id, 'song-3');
      expect(state.displayTrack?.id, 'song-3');
      expect(state.requestedTransitionId, isNull);
      expect(state.isTrackTransitioning, isFalse);

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 50, targetIndex: 1),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        harness.container.read(playerControllerProvider).displayTrack?.id,
        'song-3',
      );
    });

    test('pending 期间的播放流状态在 queueState 提交后保持最新值', () async {
      final harness = await _createTargetPreviewHarness();
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 60, targetIndex: 1),
      );
      harness.audioPlayer.emitPlaying(true);
      harness.audioPlayer.emitLoading(true);
      harness.audioPlayer.emitPosition(const Duration(milliseconds: 500));
      harness.audioPlayer.emitPosition(const Duration(seconds: 18));
      harness.audioPlayer.emitDuration(const Duration(minutes: 4));
      await Future<void>.delayed(Duration.zero);

      harness.audioPlayer.emitCustomEvent(
        _queueStateEvent(
          transitionId: 60,
          currentIndex: 1,
          manualSkipTargetActive: false,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final state = harness.container.read(playerControllerProvider);
      expect(state.currentIndex, 1);
      expect(state.isPlaying, isTrue);
      expect(state.isLoading, isTrue);
      expect(state.position, const Duration(seconds: 18));
      expect(state.duration, const Duration(minutes: 4));
    });

    test('currentIndex 正式提交会清理目标并拒绝同代迟到事件', () async {
      final harness = await _createTargetPreviewHarness();
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 70, targetIndex: 1),
      );
      await Future<void>.delayed(Duration.zero);
      harness.audioPlayer.emitCurrentIndex(1);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      var state = harness.container.read(playerControllerProvider);
      expect(state.currentIndex, 1);
      expect(state.requestedTransitionId, isNull);
      expect(state.displayTrack?.id, 'song-2');

      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 70, targetIndex: 2),
      );
      await Future<void>.delayed(Duration.zero);
      state = harness.container.read(playerControllerProvider);
      expect(state.currentIndex, 1);
      expect(state.requestedTransitionId, isNull);
      expect(state.displayTrack?.id, 'song-2');
    });

    test('空队列正式快照安全清理请求目标和展示歌曲', () async {
      final harness = await _createTargetPreviewHarness();
      harness.audioPlayer.emitCustomEvent(
        _manualSkipTargetEvent(transitionId: 80, targetIndex: 1),
      );
      await Future<void>.delayed(Duration.zero);

      harness.audioPlayer.emitCustomEvent(
        _queueStateEvent(
          transitionId: 80,
          currentIndex: 0,
          manualSkipTargetActive: false,
          tracks: const <Map<String, dynamic>>[],
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final state = harness.container.read(playerControllerProvider);
      expect(state.queue, isEmpty);
      expect(state.currentIndex, 0);
      expect(state.currentTrack, isNull);
      expect(state.requestedTrack, isNull);
      expect(state.displayTrack, isNull);
      expect(state.isTrackTransitioning, isFalse);
      expect(state.isPlaybackSessionActive, isFalse);
    });
  });

  test('切换音质时应委托音频层刷新 source，而不是在 controller 重新请求链接', () async {
    final apiClient = _FakeOnlineApiClient(
      handlers: <String, _SongUrlHandler>{},
    );
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
        playerPlaybackApiClientProvider.overrideWithValue(apiClient),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQualityQueue(),
      startIndex: 0,
      autoplay: false,
    );
    await controller.switchCurrentQualityByName('FLAC');

    expect(apiClient.requests, isEmpty);
    expect(audioPlayer.setSourceCallCount, 1);
    expect(audioPlayer.lastSetSourceTrack?.url, isEmpty);
    expect(audioPlayer.lastSetSourceForcedQualityName, 'FLAC');
    expect(
      container.read(playerControllerProvider).currentSelectedQualityName,
      'FLAC',
    );
  });

  test(
    'playAt should ignore stale success from previous track switch',
    () async {
      final apiClient = _FakeOnlineApiClient(
        handlers: <String, Future<Map<String, dynamic>> Function()>{
          'song-1': () async {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            return const <String, dynamic>{
              'url': 'https://example.com/song-1.mp3',
            };
          },
        },
      );
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
          playerPlaybackApiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(playerControllerProvider.notifier);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 1,
        autoplay: false,
      );

      final staleFuture = controller.playAt(0);
      final latestFuture = controller.playAt(1);

      await Future.wait(<Future<void>>[staleFuture, latestFuture]);

      final state = container.read(playerControllerProvider);
      expect(state.currentIndex, 1);
      expect(state.currentTrack?.id, 'song-2');
      expect(state.currentTrack?.url, isEmpty);
      expect(state.errorMessage, isNull);
      expect(state.isPlaybackSessionActive, isTrue);
      expect(audioPlayer.lastQueueInitialIndex, 1);
      expect(audioPlayer.lastQueueTracks[1].id, 'song-2');
      expect(audioPlayer.lastQueueTracks[1].url, isEmpty);
    },
  );

  test(
    'replaceQueue should force sequence in radio mode and restore on exit',
    () async {
      final apiClient = _FakeOnlineApiClient(
        handlers: <String, Future<Map<String, dynamic>> Function()>{
          'song-1': () async => const <String, dynamic>{
            'url': 'https://example.com/song-1.mp3',
          },
          'song-2': () async => const <String, dynamic>{
            'url': 'https://example.com/song-2.mp3',
          },
          'song-3': () async => const <String, dynamic>{
            'url': 'https://example.com/song-3.mp3',
          },
        },
      );
      final audioPlayer = _FakeAudioPlayerPort();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWith(_TestAppConfigController.new),
          audioPlayerPortProvider.overrideWithValue(audioPlayer),
          playerPlaybackApiClientProvider.overrideWithValue(apiClient),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(playerControllerProvider.notifier);
      await controller.setPlayMode(PlayerPlayMode.shuffle);
      await controller.replaceQueue(
        _buildQueue(),
        startIndex: 0,
        autoplay: false,
        isRadioMode: true,
        currentRadioId: 'radio-1',
        currentRadioPlatform: 'qq',
        currentRadioPageIndex: 1,
      );

      var state = container.read(playerControllerProvider);
      expect(state.isRadioMode, isTrue);
      expect(state.playMode, PlayerPlayMode.sequence);
      expect(state.previousPlayModeBeforeRadio, PlayerPlayMode.shuffle);

      await controller.insertNextTrack(
        const PlayerTrack(id: 'song-3', title: '第三首', platform: 'qq'),
      );

      state = container.read(playerControllerProvider);
      expect(state.isRadioMode, isFalse);
      expect(state.playMode, PlayerPlayMode.shuffle);
      expect(state.previousPlayModeBeforeRadio, isNull);
    },
  );

  test('insertNextAndPlay 退出电台后播放模式事件不应恢复电台上下文', () async {
    final apiClient = _FakeOnlineApiClient(
      handlers: <String, Future<Map<String, dynamic>> Function()>{
        'song-1': () async => const <String, dynamic>{
          'url': 'https://example.com/song-1.mp3',
        },
        'song-2': () async => const <String, dynamic>{
          'url': 'https://example.com/song-2.mp3',
        },
        'song-3': () async => const <String, dynamic>{
          'url': 'https://example.com/song-3.mp3',
        },
      },
    );
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
        playerPlaybackApiClientProvider.overrideWithValue(apiClient),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(playerControllerProvider.notifier);
    await controller.setPlayMode(PlayerPlayMode.shuffle);
    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 0,
      autoplay: false,
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );

    await controller.insertNextAndPlay(
      const PlayerTrack(id: 'song-3', title: '第三首', platform: 'qq'),
    );

    var state = container.read(playerControllerProvider);
    expect(state.isRadioMode, isFalse);
    expect(state.playMode, PlayerPlayMode.shuffle);
    expect(audioPlayer.lastSetQueueIsRadioMode, isFalse);
    expect(audioPlayer.lastSetQueueRadioId, isNull);
    expect(audioPlayer.lastSetQueueRadioPlatform, isNull);
    expect(audioPlayer.lastSetQueueRadioPageIndex, isNull);

    await controller.cyclePlayMode();
    audioPlayer.emitCustomEvent(<String, dynamic>{
      ..._queueStateEvent(
        transitionId: 100,
        currentIndex: 1,
        manualSkipTargetActive: false,
        tracks: state.queue.map(_trackEventMap).toList(growable: false),
      ),
      'isRadioMode': audioPlayer.lastSetQueueIsRadioMode,
      'currentRadioId': audioPlayer.lastSetQueueRadioId,
      'currentRadioPlatform': audioPlayer.lastSetQueueRadioPlatform,
      'currentRadioPageIndex': audioPlayer.lastSetQueueRadioPageIndex,
    });
    await Future<void>.delayed(Duration.zero);

    state = container.read(playerControllerProvider);
    expect(state.isRadioMode, isFalse);
    expect(state.playMode, PlayerPlayMode.single);
  });

  test('radio completion on last track should append next page once', () async {
    final apiClient = _FakeOnlineApiClient(
      handlers: <String, Future<Map<String, dynamic>> Function()>{
        'song-1': () async => const <String, dynamic>{
          'url': 'https://example.com/song-1.mp3',
        },
        'song-2': () async => const <String, dynamic>{
          'url': 'https://example.com/song-2.mp3',
        },
        'song-3': () async => const <String, dynamic>{
          'url': 'https://example.com/song-3.mp3',
        },
      },
    );
    final radioApiClient = _FakeRadioApiClient(
      pages: <int, List<SongInfo>>{
        2: const <SongInfo>[
          SongInfo(
            name: '第三首',
            subtitle: '',
            id: 'song-3',
            duration: 1000,
            mvId: '',
            album: null,
            artists: <SongInfoArtistInfo>[
              SongInfoArtistInfo(id: 'a-1', name: '歌手'),
            ],
            links: <LinkInfo>[],
            platform: 'qq',
            cover: '',
          ),
        ],
      },
    );
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
        playerPlaybackApiClientProvider.overrideWithValue(apiClient),
        radioApiClientProvider.overrideWithValue(radioApiClient),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 1,
      autoplay: false,
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );

    audioPlayer.emitCompleted(true);
    audioPlayer.emitCompleted(true);
    await Future<void>.delayed(Duration.zero);

    final state = container.read(playerControllerProvider);
    expect(radioApiClient.requestedPages, <int>[2]);
    expect(state.currentRadioPageIndex, 2);
    expect(state.queue.map((track) => track.id), <String>[
      'song-1',
      'song-2',
      'song-3',
    ]);
  });

  test('replaceQueue radio mode passes radio params to audio player', () async {
    final audioPlayer = _FakeAudioPlayerPort();
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 0,
      autoplay: false,
      isRadioMode: true,
      currentRadioId: 'radio-42',
      currentRadioPlatform: 'netease',
      currentRadioPageIndex: 3,
    );

    expect(audioPlayer.lastSetQueueIsRadioMode, isTrue);
    expect(audioPlayer.lastSetQueueRadioId, 'radio-42');
    expect(audioPlayer.lastSetQueueRadioPlatform, 'netease');
    expect(audioPlayer.lastSetQueueRadioPageIndex, 3);
  });

  test('普通列表预取同步队列、分页游标及持久化，不被切歌提交覆盖', () async {
    var requests = 0;
    final handler = HeAudioHandler(
      fetchSongUrlOverride:
          ({required songId, required platform, quality, format}) async => {
            'url': 'https://example.com/$songId.mp3',
          },
      fetchSongListPageOverride: (cursor) async {
        requests++;
        expect(cursor.nextPageIndex, 2);
        return const SongListPage(
          songs: [
            SongInfo(
              id: 'page-2',
              name: '第二页',
              subtitle: '',
              duration: 180,
              mvId: '',
              album: null,
              artists: [],
              links: [],
              platform: 'qq',
              cover: '',
            ),
          ],
          hasMore: false,
        );
      },
      setAudioSourceOverride: (source, player) async => null,
      playOverride: (player) async {},
      disposeOverride: (player) async {},
    );
    addTearDown(handler.disposeHandler);
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(
          AudioHandlerPlayerAdapter(handler),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      queueSource: const PlayerQueueSource(
        routePath: '/playlist',
        queryParameters: {'id': 'a'},
        title: 'A',
        pagination: SongListPagination(
          path: '/v1/playlist/songs',
          parameters: {'id': 'a', 'platform': 'qq'},
          nextPageIndex: 2,
          pageSize: 1000,
          hasMore: true,
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final state = container.read(playerControllerProvider);
    expect(requests, 1);
    expect(state.queue, hasLength(3));
    expect(state.queueSource!.pagination!.hasMore, isFalse);
    expect(state.queueSource!.pagination!.nextPageIndex, 3);
    final saved = await const PlayerQueueDataSource().readQueue();
    expect(saved!.queue, hasLength(3));
    expect(saved.source!.pagination!.nextPageIndex, 3);
  });

  test('audio handler adapter 模式下电台预取应由 handler 执行一次', () async {
    final radioRequestPages = <int>[];
    final audioPlayer = AudioHandlerPlayerAdapter(
      HeAudioHandler(
        fetchSongUrlOverride:
            ({
              required String songId,
              required String platform,
              int? quality,
              String? format,
            }) async => <String, dynamic>{
              'url': 'https://example.com/$songId.mp3',
            },
        fetchRadioSongsOverride:
            ({
              required String id,
              required String platform,
              int pageIndex = 1,
              int pageSize = 50,
            }) async {
              radioRequestPages.add(pageIndex);
              return const <SongInfo>[];
            },
        setAudioSourceOverride: (source, player) async => null,
        playOverride: (player) async {},
        disposeOverride: (player) async {},
      ),
    );
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_TestAppConfigController.new),
        audioPlayerPortProvider.overrideWithValue(audioPlayer),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(playerControllerProvider.notifier);
    await controller.replaceQueue(
      _buildQueue(),
      startIndex: 1,
      autoplay: false,
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );

    await controller.initialize();

    expect(radioRequestPages, <int>[2]);
  });

  group('playHistoryItem treats radio history as ordinary playback', () {
    const item = PlayerHistoryItem(
      id: 'song-12',
      title: '选中的历史歌曲',
      artist: '歌手',
      album: '专辑',
      albumId: 'album-1',
      artworkUrl: '',
      url: '',
      playedAt: 1,
      platform: 'qq',
      isRadioMode: true,
      currentRadioId: 'radio-2',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 3,
    );

    for (final hasActiveRadio in [false, true]) {
      test(
        hasActiveRadio
            ? 'exits active radio and inserts the selected song into the queue'
            : 'starts only the selected song when the queue is empty',
        () async {
          final apiClient = _FakeOnlineApiClient(
            handlers: <String, Future<Map<String, dynamic>> Function()>{
              'song-1': () async => const <String, dynamic>{
                'url': 'https://example.com/song-1.mp3',
              },
              'song-10': () async => const <String, dynamic>{
                'url': 'https://example.com/song-10.mp3',
              },
              'song-12': () async => const <String, dynamic>{
                'url': 'https://example.com/song-12.mp3',
              },
            },
          );
          final radioApiClient = _FakeRadioApiClient(
            pages: <int, List<SongInfo>>{
              3: const <SongInfo>[
                SongInfo(
                  name: '历史歌一',
                  subtitle: '',
                  id: 'song-10',
                  duration: 1000,
                  mvId: '',
                  album: null,
                  artists: <SongInfoArtistInfo>[
                    SongInfoArtistInfo(id: 'a-1', name: '歌手'),
                  ],
                  links: <LinkInfo>[],
                  platform: 'qq',
                  cover: '',
                ),
              ],
            },
          );
          final audioPlayer = _FakeAudioPlayerPort();
          final container = ProviderContainer(
            overrides: [
              appConfigProvider.overrideWith(_TestAppConfigController.new),
              audioPlayerPortProvider.overrideWithValue(audioPlayer),
              playerPlaybackApiClientProvider.overrideWithValue(apiClient),
              radioApiClientProvider.overrideWithValue(radioApiClient),
            ],
          );
          addTearDown(container.dispose);

          final controller = container.read(playerControllerProvider.notifier);
          await controller.setPlayMode(PlayerPlayMode.shuffle);
          if (hasActiveRadio) {
            await controller.replaceQueue(
              _buildQueue(),
              autoplay: false,
              isRadioMode: true,
              currentRadioId: 'radio-1',
              currentRadioPlatform: 'qq',
              currentRadioPageIndex: 1,
            );
          }
          await controller.playHistoryItem(item);

          final state = container.read(playerControllerProvider);
          expect(state.currentTrack?.id, item.id);
          expect(state.currentTrack?.albumId, item.albumId);
          expect(
            state.queue.map((track) => track.id),
            hasActiveRadio ? ['song-1', item.id, 'song-2'] : [item.id],
          );
          expect(state.currentIndex, hasActiveRadio ? 1 : 0);
          expect(state.isRadioMode, isFalse);
          expect(state.currentRadioId, isNull);
          expect(state.currentRadioPlatform, isNull);
          expect(state.currentRadioPageIndex, isNull);
          expect(state.playMode, PlayerPlayMode.shuffle);
          expect(state.previousPlayModeBeforeRadio, isNull);
          expect(audioPlayer.lastQueueInitialIndex, state.currentIndex);
          expect(audioPlayer.lastQueueTracks[state.currentIndex].id, item.id);
          expect(audioPlayer.lastSetQueueIsRadioMode, isFalse);
          expect(radioApiClient.requestedPages, isEmpty);
        },
      );
    }
  });
}

List<PlayerTrack> _buildQueue() {
  return const <PlayerTrack>[
    PlayerTrack(id: 'song-1', title: '第一首', platform: 'qq'),
    PlayerTrack(
      id: 'song-2',
      title: '第二首',
      platform: 'qq',
      url: 'https://example.com/song-2.mp3',
    ),
  ];
}

List<PlayerTrack> _buildQualityQueue() {
  return const <PlayerTrack>[
    PlayerTrack(
      id: 'song-3',
      title: '第三首',
      platform: 'qq',
      links: <LinkInfo>[
        LinkInfo(
          name: '320k',
          quality: 320,
          format: 'mp3',
          size: '0',
          url: 'https://cdn.example.com/song-3-320.mp3',
        ),
        LinkInfo(
          name: 'FLAC',
          quality: 999,
          format: 'flac',
          size: '0',
          url: 'https://cdn.example.com/song-3.flac',
        ),
      ],
    ),
  ];
}

List<PlayerTrack> _buildTargetPreviewQueue() {
  return const <PlayerTrack>[
    PlayerTrack(id: 'song-1', title: '第一首', platform: 'qq'),
    PlayerTrack(id: 'song-2', title: '第二首', platform: 'qq'),
    PlayerTrack(id: 'song-3', title: '第三首', platform: 'qq'),
  ];
}

Future<({ProviderContainer container, _FakeAudioPlayerPort audioPlayer})>
_createTargetPreviewHarness() async {
  final audioPlayer = _FakeAudioPlayerPort();
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWith(_TestAppConfigController.new),
      audioPlayerPortProvider.overrideWithValue(audioPlayer),
    ],
  );
  addTearDown(container.dispose);
  addTearDown(audioPlayer.dispose);
  await container
      .read(playerControllerProvider.notifier)
      .replaceQueue(_buildTargetPreviewQueue(), startIndex: 0, autoplay: false);
  return (container: container, audioPlayer: audioPlayer);
}

Map<String, dynamic> _manualSkipTargetEvent({
  required int transitionId,
  int? targetIndex,
  String status = 'pending',
}) {
  final queue = _buildTargetPreviewQueue();
  final target =
      targetIndex == null || targetIndex < 0 || targetIndex >= queue.length
      ? null
      : queue[targetIndex];
  return <String, dynamic>{
    'type': 'manualSkipTarget',
    'transitionId': transitionId,
    'status': status,
    'targetIndex': targetIndex,
    'targetTrackId': target?.id,
    'targetTrackPlatform': target?.platform,
  };
}

Map<String, dynamic> _queueStateEvent({
  required int transitionId,
  required int currentIndex,
  required bool manualSkipTargetActive,
  List<Map<String, dynamic>>? tracks,
}) {
  return <String, dynamic>{
    'type': 'queueState',
    'transitionId': transitionId,
    'manualSkipTargetActive': manualSkipTargetActive,
    'tracks': tracks ?? _buildTargetPreviewQueue().map(_trackEventMap).toList(),
    'currentIndex': currentIndex,
  };
}

Map<String, dynamic> _trackEventMap(PlayerTrack track) {
  return <String, dynamic>{
    'id': track.id,
    'title': track.title,
    'url': track.url,
    'path': track.path,
    'durationMs': track.duration?.inMilliseconds,
    'artist': track.artist,
    'album': track.album,
    'artworkUrl': track.artworkUrl,
    'platform': track.platform,
    'format': track.format,
    'bitrate': track.bitrate,
    'sampleRate': track.sampleRate,
    'links': const <Map<String, dynamic>>[],
  };
}

class _CountingQueueDataSource extends PlayerQueueDataSource {
  int saveCount = 0;

  @override
  Future<void> saveQueue({
    required List<PlayerTrack> queue,
    required int currentIndex,
    required PlayerPlayMode playMode,
    required bool isRadioMode,
    String? currentRadioId,
    String? currentRadioPlatform,
    int? currentRadioPageIndex,
    PlayerPlayMode? previousPlayModeBeforeRadio,
    PlayerQueueSource? source,
    PlayerQueueSnapshot? previousSnapshot,
  }) {
    saveCount += 1;
    return super.saveQueue(
      queue: queue,
      currentIndex: currentIndex,
      playMode: playMode,
      isRadioMode: isRadioMode,
      currentRadioId: currentRadioId,
      currentRadioPlatform: currentRadioPlatform,
      currentRadioPageIndex: currentRadioPageIndex,
      previousPlayModeBeforeRadio: previousPlayModeBeforeRadio,
      source: source,
      previousSnapshot: previousSnapshot,
    );
  }
}

class _TestAppConfigController extends AppConfigController {
  @override
  AppConfigState build() {
    return AppConfigState.initial.copyWith(localeCode: 'zh-CN');
  }
}

class _FakeAudioPlayerPort implements AudioPlayerPort {
  final StreamController<bool> _playingController =
      StreamController<bool>.broadcast();
  final StreamController<bool> _loadingController =
      StreamController<bool>.broadcast();
  final StreamController<bool> _completedController =
      StreamController<bool>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _bufferedPositionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration?> _durationController =
      StreamController<Duration?>.broadcast();
  final StreamController<int?> _currentIndexController =
      StreamController<int?>.broadcast();
  final StreamController<dynamic> _customEventController =
      StreamController<dynamic>.broadcast();

  List<AudioTrack> lastQueueTracks = const <AudioTrack>[];
  int? lastQueueInitialIndex;
  AudioTrack? lastSetSourceTrack;
  String? lastSetSourceForcedQualityName;
  int setSourceCallCount = 0;
  bool lastSetQueueForceReloadCurrent = false;
  bool lastSetQueueDeferCurrentSource = false;
  bool lastSetQueueIsRadioMode = false;
  String? lastSetQueueRadioId;
  String? lastSetQueueRadioPlatform;
  int? lastSetQueueRadioPageIndex;
  Completer<void>? setQueueCompleter;
  Completer<void>? setSourceCompleter;
  Object? setQueueError;
  Object? setQueueErrorWhenSourceNotDeferred;
  Object? playError;
  final Completer<void> setQueueStarted = Completer<void>();
  int setQueueCallCount = 0;
  int playCallCount = 0;
  final List<Duration> seekPositions = <Duration>[];
  bool hasLoadedQueue = false;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<bool> get loadingStream => _loadingController.stream;

  @override
  Stream<bool> get completedStream => _completedController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration> get bufferedPositionStream =>
      _bufferedPositionController.stream;

  @override
  Stream<Duration?> get durationStream => _durationController.stream;

  @override
  Stream<int?> get currentIndexStream => _currentIndexController.stream;

  @override
  Stream<dynamic> get customEventStream => _customEventController.stream;

  @override
  Future<CurrentLyricStateSnapshot> getCurrentLyricState() async {
    return const CurrentLyricStateSnapshot();
  }

  @override
  Future<void> setQueue(
    List<AudioTrack> tracks, {
    int initialIndex = 0,
    bool forceReloadCurrent = false,
    bool deferCurrentSource = false,
    bool isRadioMode = false,
    String? currentRadioId,
    String? currentRadioPlatform,
    int? currentRadioPageIndex,
  }) async {
    setQueueCallCount += 1;
    hasLoadedQueue = false;
    lastQueueTracks = List<AudioTrack>.from(tracks);
    lastQueueInitialIndex = initialIndex;
    lastSetQueueForceReloadCurrent = forceReloadCurrent;
    lastSetQueueDeferCurrentSource = deferCurrentSource;
    lastSetQueueIsRadioMode = isRadioMode;
    lastSetQueueRadioId = currentRadioId;
    lastSetQueueRadioPlatform = currentRadioPlatform;
    lastSetQueueRadioPageIndex = currentRadioPageIndex;
    if (!setQueueStarted.isCompleted) {
      setQueueStarted.complete();
    }
    await setQueueCompleter?.future;
    final error = setQueueError;
    if (error != null) {
      throw error;
    }
    if (!deferCurrentSource && setQueueErrorWhenSourceNotDeferred != null) {
      throw setQueueErrorWhenSourceNotDeferred!;
    }
    hasLoadedQueue = true;
  }

  @override
  Future<void> setSource(AudioTrack track, {String? forcedQualityName}) async {
    setSourceCallCount += 1;
    lastSetSourceTrack = track;
    lastSetSourceForcedQualityName = forcedQualityName;
    lastQueueTracks = <AudioTrack>[track];
    lastQueueInitialIndex = 0;
    await setSourceCompleter?.future;
  }

  @override
  Future<void> playAt(int index) async {
    lastQueueInitialIndex = index;
  }

  @override
  Future<void> seekToNext() async {}

  @override
  Future<void> seekToPrevious() async {}

  @override
  Future<void> play() async {
    playCallCount += 1;
    final error = playError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> seek(Duration position) async {
    seekPositions.add(position);
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> setSingleLoop(bool enabled) async {}

  @override
  Future<void> setShuffle(bool enabled) async {}

  @override
  Future<void> dispose() async {
    await _playingController.close();
    await _loadingController.close();
    await _completedController.close();
    await _positionController.close();
    await _bufferedPositionController.close();
    await _durationController.close();
    await _currentIndexController.close();
    await _customEventController.close();
  }

  void emitCompleted(bool value) {
    _completedController.add(value);
  }

  void emitCurrentIndex(int? index) {
    _currentIndexController.add(index);
  }

  void emitPlaying(bool value) {
    _playingController.add(value);
  }

  void emitLoading(bool value) {
    _loadingController.add(value);
  }

  void emitPosition(Duration value) {
    _positionController.add(value);
  }

  void emitBufferedPosition(Duration value) {
    _bufferedPositionController.add(value);
  }

  void emitDuration(Duration? value) {
    _durationController.add(value);
  }

  void emitCustomEvent(Map<String, dynamic> event) {
    _customEventController.add(event);
  }
}

class _DurationHistoryDataSource extends PlayerHistoryDataSource {
  int durationUpdates = 0;

  @override
  Future<bool> updateTrackDuration(PlayerTrack track) {
    durationUpdates += 1;
    return super.updateTrackDuration(track);
  }
}

class _ReplayingStartupAudioPlayerPort extends _FakeAudioPlayerPort {
  int currentIndexListenCount = 0;
  int setShuffleCallCount = 0;

  @override
  Stream<int?> get currentIndexStream {
    currentIndexListenCount += 1;
    return Stream<int?>.value(0);
  }

  @override
  Future<void> setShuffle(bool enabled) async {
    setShuffleCallCount += 1;
    if (hasLoadedQueue) {
      return;
    }
    emitCustomEvent(<String, dynamic>{
      'type': 'queueState',
      'transitionId': setShuffleCallCount,
      'manualSkipTargetActive': false,
      'tracks': const <Map<String, dynamic>>[],
      'currentIndex': 0,
    });
  }
}

class _FakeOnlineApiClient extends OnlineApiClient {
  _FakeOnlineApiClient({required this.handlers}) : super(Dio());

  final Map<String, _SongUrlHandler> handlers;
  final List<_SongUrlRequest> requests = <_SongUrlRequest>[];

  @override
  Future<Map<String, dynamic>> fetchSongUrl({
    required String songId,
    required String platform,
    int? quality,
    String? format,
  }) {
    requests.add(
      _SongUrlRequest(
        songId: songId,
        platform: platform,
        quality: quality,
        format: format,
      ),
    );
    final handler = handlers[songId];
    if (handler == null) {
      throw StateError('缺少 $songId 的测试响应');
    }
    return handler();
  }
}

typedef _SongUrlHandler = Future<Map<String, dynamic>> Function();

class _SongUrlRequest {
  const _SongUrlRequest({
    required this.songId,
    required this.platform,
    required this.quality,
    required this.format,
  });

  final String songId;
  final String platform;
  final int? quality;
  final String? format;
}

class _HeldProgressDataSource extends PlayerProgressDataSource {
  final pending = Completer<void>();
  PlayerTrack? savedTrack;

  @override
  Future<void> saveProgress({
    required PlayerTrack track,
    required int positionMs,
    String? queueKey,
  }) {
    savedTrack ??= track;
    return pending.future;
  }
}

class _FakeRadioApiClient extends RadioApiClient {
  _FakeRadioApiClient({required this.pages}) : super(Dio());

  final Map<int, List<SongInfo>> pages;
  final List<int> requestedPages = <int>[];

  @override
  Future<List<SongInfo>> fetchSongs({
    required String id,
    required String platform,
    int pageIndex = 1,
    int pageSize = 50,
  }) async {
    requestedPages.add(pageIndex);
    return pages[pageIndex] ?? const <SongInfo>[];
  }
}

class _SourceReorderAudioPlayerPort extends _FakeAudioPlayerPort {
  int pauseCalls = 0;
  final shuffleValues = <bool>[];

  @override
  Future<void> pause() async {
    pauseCalls++;
  }

  @override
  Future<void> setShuffle(bool enabled) async {
    shuffleValues.add(enabled);
  }
}
