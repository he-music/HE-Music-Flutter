import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/core/audio/audio_handler_player_adapter.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/auto_mix_profile.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_line.dart';
import 'package:he_music_flutter/features/lyrics/presentation/providers/lyrics_providers.dart';
import 'package:he_music_flutter/features/player/domain/entities/player_track.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_audio_provider.dart';
import 'package:he_music_flutter/features/player/presentation/providers/player_providers.dart';
import 'package:just_audio/just_audio.dart';
// The fake implements the same protocol as the vendored Dart player.
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_audio_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NativeAudioTestPlatform platform;
  late HeAudioHandler handler;

  setUp(() {
    final original = JustAudioPlatform.instance;
    platform = NativeAudioTestPlatform();
    JustAudioPlatform.instance = platform;
    const channel = MethodChannel('com.ryanheise.audio_session');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() {
      JustAudioPlatform.instance = original;
      messenger.setMockMethodCallHandler(channel, null);
    });
  });

  void createHandler({
    bool enabled = true,
    bool failIncoming = false,
    HeAudioHandlerFetchLyrics? lyrics,
  }) {
    AudioPlayer createPlayer() => AudioPlayer(
      handleAudioSessionActivation: false,
      handleInterruptions: false,
    );
    final first = createPlayer();
    handler = HeAudioHandler(
      player: first,
      playOverride: failIncoming
          ? (p) => identical(p, first)
                ? p.play()
                : Future.error(StateError('start failed'))
          : null,
      fetchLyricsOverride: lyrics,
      createAutoMixPlayer: createPlayer,
      initialConfig: AppConfigState.initial.copyWith(enableAutoMix: enabled),
    );
    addTearDown(handler.disposeHandler);
  }

  Future<NativeAudioTestPlayer> playQueue({
    bool enabled = true,
    bool failIncoming = false,
    HeAudioHandlerFetchLyrics? lyrics,
  }) async {
    createHandler(enabled: enabled, failIncoming: failIncoming, lyrics: lyrics);
    await handler.setQueueData(_tracks);
    await handler.play();
    return platform.current;
  }

  test('the preloaded auto mix deck inherits audio session policy', () async {
    final first = AudioPlayer(
      handleAudioSessionActivation: false,
      handleInterruptions: false,
    );
    final incoming = Completer<AudioPlayer>();
    handler = HeAudioHandler(
      player: first,
      createAutoMixPlayer: () {
        final next = AudioPlayer(handleInterruptions: false);
        incoming.complete(next);
        return next;
      },
      initialConfig: AppConfigState.initial.copyWith(enableAutoMix: true),
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_tracks);
    await handler.play();

    final outgoing = platform.current;
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 155)));
    final next = await incoming.future.timeout(const Duration(seconds: 3));
    expect(next.handleAudioSessionActivation, isFalse);
    expect(handler.mediaItem.value?.id, _tracks.first.id);
  });

  test('a failed silent start leaves the first track audible', () async {
    final outgoing = await playQueue(failIncoming: true);
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 178)));
    await _until(() => !identical(platform.current, outgoing));
    await _until(
      () =>
          platform.players.length == 1 ||
          handler.mediaItem.value?.id == 'second',
    );
    expect(handler.mediaItem.value?.id, 'first');
    expect(outgoing.disposed, isFalse);
    expect(outgoing.volume, 1);
    expect(handler.playbackState.value.playing, isTrue);
  });

  test('shared edge is cancelled only after the last deck leaves', () async {
    final cache = MixProfileCache();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final requests = <Object>[];
    final cancelled = <Object>[];
    final pending = Completer<void>();
    messenger.setMockMethodCallHandler(MixProfileCache.channel, (call) async {
      if (call.method == 'readMixEdge') {
        requests.add(call.arguments['id'] ?? 'missing');
        await pending.future;
      } else if (call.method == 'cancelMixEdge') {
        cancelled.add(call.arguments['id']);
        pending.complete();
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(MixProfileCache.channel, null),
    );
    final players = [AudioPlayer(), AudioPlayer()];
    for (final player in players) {
      await player.setUrl('https://example.org/a.mp3', preload: false);
    }
    final results = [
      for (final p in players)
        cache.read(p, const Duration(minutes: 2), true, 1, 0),
    ];
    await _until(() => requests.isNotEmpty);
    expect(requests, hasLength(1));
    await players.first.dispose();
    expect(cancelled, isEmpty);
    await players.last.dispose();
    await _until(() => cancelled.isNotEmpty);
    expect(cancelled, requests);
    expect(await Future.wait(results), [null, null]);
  });

  test(
    'a short vocal handoff survives an update just inside the 800 ms window',
    () async {
      final outgoing = await playQueue(
        lyrics: ({required trackId, platform, localPath}) async =>
            const LyricDocument(
              lines: [
                LyricLine(start: Duration.zero, text: 'First'),
                LyricLine(start: Duration(seconds: 179), text: 'Last'),
              ],
            ),
      );
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 155)),
      );
      await _until(() => platform.players.length == 2);
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 177)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(handler.mediaItem.value?.id, 'first');
      outgoing.events.add(
        outgoing.event(position: const Duration(milliseconds: 179320)),
      );
      await _until(() => handler.mediaItem.value?.id == 'second');
    },
  );

  test('long same-album songs prefetch and hand off at double speed', () async {
    platform.duration = const Duration(minutes: 10);
    final outgoing = await playQueue();
    await handler.setSpeedValue(2);
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 550)));
    await _until(
      () => platform.players.length == 2 && platform.current.speed == 2,
    );
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 593)));
    await _until(() => handler.mediaItem.value?.id == _tracks[1].id);
    expect(platform.current.speed, 2);
  });

  test('late entry with failed analysis still overlaps', () async {
    final outgoing = await playQueue(
      lyrics: ({required trackId, platform, localPath}) async =>
          throw StateError('lyrics unavailable'),
    );
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 178)));
    await _until(() => handler.mediaItem.value?.id == _tracks[1].id);
    expect(outgoing.disposed, isFalse);
  });

  test(
    'without a tempo, long vocal margins leave the default fade intact',
    () async {
      final outgoing = await playQueue(
        lyrics: ({required trackId, platform, localPath}) async =>
            const LyricDocument(
              lines: [
                LyricLine(start: Duration(seconds: 12), text: 'First line'),
                LyricLine(start: Duration(seconds: 160), text: 'Last line'),
              ],
            ),
      );
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 155)),
      );
      await _until(() => platform.players.length == 2);
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 173)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(handler.mediaItem.value?.id, _tracks.first.id);
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 175)),
      );
      await _until(() => handler.mediaItem.value?.id == _tracks[1].id);
      expect(outgoing.disposed, isFalse);
    },
  );

  test(
    'slow playback protects the wall-clock sleep deadline and loop mode',
    () async {
      final outgoing = await playQueue();
      await handler.setSpeedValue(.5);
      await handler.setSleepTimer(
        const Duration(seconds: 5),
        stopAfterCurrent: true,
      );
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 176)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(platform.players.length, 1);
      await handler.setSingleLoopMode(true);
      await handler.cancelSleepTimer();
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 179)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(platform.players.length, 1);
      expect(handler.mediaItem.value?.id, _tracks.first.id);
    },
  );

  test(
    'pending lyric analysis cannot hold or resurrect a canceled deck',
    () async {
      final next = Completer<LyricDocument>();
      var pending = false;
      final outgoing = await playQueue(
        lyrics: ({required trackId, platform, localPath}) async {
          if (trackId == 'first') return const LyricDocument.empty();
          pending = true;
          return next.future;
        },
      );
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 155)),
      );
      await _until(() => pending);
      final incoming = platform.current;
      await handler.pause();
      await _until(() => incoming.disposed);
      next.complete(const LyricDocument.empty());
      await Future<void>.delayed(Duration.zero);
      expect(platform.players.values.single, same(outgoing));
      expect(handler.mediaItem.value?.id, _tracks.first.id);
    },
  );

  test('preloads, crossfades and moves existing progress listeners', () async {
    final outgoing = await playQueue();
    final positions = <Duration>[];
    final subscription = handler.positionStream.listen(positions.add);
    addTearDown(subscription.cancel);

    outgoing.events.add(outgoing.event(position: const Duration(seconds: 155)));
    await _until(
      () => platform.players.length == 2 && platform.current.volume == 0,
    );
    final incoming = platform.current;
    expect(handler.mediaItem.value?.id, _tracks.first.id);

    outgoing.events.add(
      outgoing.event(position: const Duration(milliseconds: 176100)),
    );
    await _until(() => handler.mediaItem.value?.id == _tracks[1].id);
    expect(outgoing.disposed, isFalse);
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 178)));
    incoming.events.add(incoming.event(position: const Duration(seconds: 2)));
    await _until(() => incoming.volume > 0 && outgoing.volume < 1);
    await _until(
      () => positions.isNotEmpty && positions.last < const Duration(seconds: 5),
    );

    outgoing.events.add(
      outgoing.event(
        position: const Duration(minutes: 3),
        state: ProcessingStateMessage.completed,
      ),
    );
    await _until(() => outgoing.disposed && incoming.volume == 1);
    expect(handler.mediaItem.value?.id, _tracks[1].id);
  });

  test('auto mix publishes the incoming playhead even past 800 ms', () async {
    SharedPreferences.setMockInitialValues({});
    createHandler(
      lyrics: ({required trackId, platform, localPath}) async =>
          const LyricDocument.empty(),
    );
    final adapter = AudioHandlerPlayerAdapter(handler);
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWith(_AutoMixTestConfig.new),
        audioPlayerPortProvider.overrideWithValue(adapter),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(playerControllerProvider.notifier)
        .replaceQueue(
          [
            for (final track in _tracks)
              PlayerTrack(
                id: track.id,
                title: track.title,
                path: track.path,
                platform: 'local',
              ),
          ],
          startIndex: 0,
          autoplay: true,
        );

    const cue = Duration(milliseconds: 1200);
    const later = Duration(seconds: 4);
    final outgoing = platform.current;
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 155)));
    await _until(
      () => platform.players.length == 2 && platform.current.volume == 0,
    );
    final incoming = platform.current..mutedStartPosition = cue;
    outgoing.events.add(
      outgoing.event(position: const Duration(milliseconds: 176100)),
    );
    await _until(
      () => container.read(playerControllerProvider).currentIndex == 1,
    );
    await _until(() => incoming.volume > 0);
    outgoing.events.add(
      outgoing.event(
        position: const Duration(minutes: 3),
        state: ProcessingStateMessage.completed,
      ),
    );
    await _until(() => outgoing.disposed && incoming.volume == 1);
    expect(container.read(playerControllerProvider).isPlaying, isTrue);
    expect(
      container.read(lyricPositionProvider).inMilliseconds,
      inInclusiveRange(cue.inMilliseconds, later.inMilliseconds),
    );

    incoming.events.add(incoming.event(position: later));
    await _until(() => container.read(lyricPositionProvider) >= later);
    final state = container.read(playerControllerProvider);
    expect(state.position, container.read(lyricPositionProvider));
    expect(state.position, lessThan(const Duration(seconds: 5)));
  });

  test(
    'pause releases the preloaded player and preserves the current track',
    () async {
      final outgoing = await playQueue();
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 155)),
      );
      await _until(
        () => platform.players.length == 2 && platform.current.volume == 0,
      );
      final incoming = platform.current;

      await handler.pause();

      await _until(() => incoming.disposed);
      expect(handler.mediaItem.value?.id, _tracks.first.id);
      expect(handler.playbackState.value.playing, isFalse);
      expect(outgoing.volume, 1);
    },
  );

  test('failed preload falls back to the normal completion path', () async {
    final outgoing = await playQueue();
    var attempts = 0;
    platform.beforeLoad = (_) async {
      attempts += 1;
      throw StateError('failed to load standby player');
    };
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 155)));
    await _until(() => attempts == 1 && platform.players.length == 1);
    expect(handler.mediaItem.value?.id, _tracks.first.id);

    outgoing.events.add(
      outgoing.event(
        position: const Duration(minutes: 3),
        state: ProcessingStateMessage.completed,
      ),
    );
    await _until(() => handler.mediaItem.value?.id == _tracks[1].id);
    expect(platform.players.length, 1);
  });

  test(
    'manual skip discards the preload and starts at the beginning',
    () async {
      final outgoing = await playQueue();
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 155)),
      );
      await _until(
        () => platform.players.length == 2 && platform.current.volume == 0,
      );
      final incoming = platform.current;

      await handler.playIndex(1);

      await _until(() => incoming.disposed);
      expect(handler.mediaItem.value?.id, _tracks[1].id);
      expect(platform.players.values.single, same(outgoing));
      expect(outgoing.volume, 1);
    },
  );

  test('AutoMix off loads the next song only after completion', () async {
    final outgoing = await playQueue(enabled: false);
    final position = handler.positionStream.firstWhere(
      (position) => position >= const Duration(seconds: 155),
    );
    outgoing.events.add(outgoing.event(position: const Duration(seconds: 155)));
    await position.timeout(const Duration(seconds: 2));
    expect(platform.players.values.single, same(outgoing));

    outgoing.events.add(
      outgoing.event(
        position: const Duration(minutes: 3),
        state: ProcessingStateMessage.completed,
      ),
    );
    await _until(() => handler.mediaItem.value?.id == _tracks[1].id);
    expect(platform.players.values.single, same(outgoing));
  });
}

class _AutoMixTestConfig extends AppConfigController {
  @override
  AppConfigState build() =>
      AppConfigState.initial.copyWith(enableAutoMix: true);
}

const _tracks = [
  AudioTrack(
    id: 'first',
    title: 'First',
    album: 'Same album',
    url: '',
    path: '/tmp/auto-mix-first.mp3',
  ),
  AudioTrack(
    id: 'second',
    title: 'Second',
    album: 'Same album',
    url: '',
    path: '/tmp/auto-mix-second.mp3',
  ),
];

Future<void> _until(bool Function() ready) async {
  final timeout = Stopwatch()..start();
  while (!ready() && timeout.elapsed < const Duration(seconds: 2)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ready(), isTrue);
}
