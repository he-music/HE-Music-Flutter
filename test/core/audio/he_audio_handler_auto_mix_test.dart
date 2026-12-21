import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/core/audio/audio_handler_player_adapter.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/auto_mix_plan.dart';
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

  for (final failSeek in [false, true]) {
    test(
      failSeek
          ? 'failed cue keeps the outgoing deck audible'
          : 'analyzed silence is sought once during preload, not at handoff',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(MixProfileCache.channel, (
          call,
        ) async {
          if (call.method != 'readMixEdge' || call.arguments['startUs'] != 0) {
            return null;
          }
          const rate = 12000;
          final samples = Float32List(5 * rate)..fillRange(rate, 5 * rate, .1);
          return [rate, samples];
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(MixProfileCache.channel, null),
        );
        final incoming = _CuePlayer(failSeek);
        handler = HeAudioHandler(
          player: AudioPlayer(
            handleAudioSessionActivation: false,
            handleInterruptions: false,
          ),
          createAutoMixPlayer: () => incoming,
          initialConfig: AppConfigState.initial.copyWith(enableAutoMix: true),
        );
        addTearDown(handler.disposeHandler);
        await handler.setQueueData(_tracks);
        await handler.play();
        final outgoing = platform.current;
        outgoing.events.add(
          outgoing.event(position: const Duration(seconds: 155)),
        );
        await _until(() => incoming.seeks.isNotEmpty);
        expect(incoming.seeks.single, const Duration(milliseconds: 950));
        expect(handler.mediaItem.value?.id, 'first');
        outgoing.events.add(
          outgoing.event(position: const Duration(seconds: 176)),
        );
        if (failSeek) {
          await _until(() => platform.players.length == 1);
          expect(platform.players.values.single, same(outgoing));
          expect(handler.mediaItem.value?.id, 'first');
          expect(outgoing.volume, 1);
        } else {
          await _until(() => handler.mediaItem.value?.id == 'second');
        }
        expect(incoming.seeks, hasLength(1));
      },
    );
  }

  for (final (interval, missed, rejectReset, description) in [
    (
      .5,
      false,
      false,
      'aligned native decks hold equal gains throughout the bass swap',
    ),
    (.5, true, false, 'equal BPM but late native start drops the bass swap'),
    (
      .48,
      false,
      true,
      'handoff restores speed and retries a rejected bass reset',
    ),
    (.48, true, false, 'a late native start drops the slower rate immediately'),
  ]) {
    test(description, () async {
      const rate = 12000;
      const duration = Duration(minutes: 3);
      Float32List pulses(double period) {
        final samples = Float32List(35 * rate);
        for (var i = rate; i < samples.length - rate; i++) {
          final hit = (i / rate - 1) % period;
          if (hit < .09) samples[i] = (.09 - hit) * sin(2 * pi * 220 * hit);
        }
        return samples;
      }

      final head = pulses(interval);
      final tailSamples = pulses(.5);
      MixProfile? profile(bool tail) => measureMixSamples((
        rate: rate,
        samples: tail ? tailSamples : head,
        tail: tail,
        origin: tail ? const Duration(seconds: 145) : Duration.zero,
      ));
      final plan = planAutoMix(
        outgoingDuration: duration,
        incomingDuration: duration,
        speed: 1,
        tail: profile(true),
        head: profile(false),
      );
      expect(plan.syncPeriod, isNotNull);
      expect(plan.rate, closeTo(interval / .5, .01));
      final start = duration - plan.trim - plan.overlap;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        MixProfileCache.channel,
        (call) async => call.method == 'readMixEdge'
            ? [rate, call.arguments['startUs'] == 0 ? head : tailSamples]
            : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(MixProfileCache.channel, null),
      );
      final incoming = _CuePlayer(false);
      final first = AudioPlayer(
        handleAudioSessionActivation: false,
        handleInterruptions: false,
      );
      handler = HeAudioHandler(
        player: first,
        createAutoMixPlayer: () => incoming,
        positionOverride: (player) =>
            identical(player, first) ? start : player.position,
        initialConfig: AppConfigState.initial.copyWith(enableAutoMix: true),
      );
      addTearDown(handler.disposeHandler);
      await handler.setQueueData(_tracks);
      await handler.play();
      final outgoing = platform.current;
      outgoing.events.add(
        outgoing.event(position: const Duration(seconds: 151)),
      );
      await _until(() => incoming.seeks.isNotEmpty);
      final next = platform.current;
      next.mutedStartPosition =
          plan.seek +
          (missed ? const Duration(milliseconds: 250) : Duration.zero);
      final bass = MethodChannel('com.ryanheise.just_audio.methods.${next.id}');
      final cuts = <double>[];
      messenger.setMockMethodCallHandler(bass, (call) async {
        if (call.method == 'setMixBass') {
          final double db = call.arguments['db'];
          final failReset = rejectReset && db == 0 && !cuts.contains(0);
          cuts.add(db);
          if (failReset) throw MissingPluginException();
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(bass, null));
      outgoing.events.add(outgoing.event(position: start));
      await _until(() => handler.mediaItem.value?.id == 'second');
      expect(cuts, missed ? isEmpty : [24.0]);
      expect(next.speed, missed ? 1 : plan.rate);
      outgoing.events.add(outgoing.event(position: start + plan.overlap * .4));
      await _until(() => next.volume > 0);
      if (missed) {
        expect(next.volume, lessThan(.65));
      } else {
        expect(next.volume, closeTo(sqrt1_2, .001));
        outgoing.events.add(
          outgoing.event(position: start + plan.overlap * .6),
        );
        await _until(() => cuts.length > 1);
        expect(next.volume, closeTo(sqrt1_2, .001));
        expect(outgoing.volume, closeTo(sqrt1_2, .001));
        outgoing.events.add(
          outgoing.event(position: start + plan.overlap * .7),
        );
        await _until(() => cuts.last == 0);
      }
      outgoing.events.add(outgoing.event(position: duration));
      await _until(() => outgoing.disposed && next.speed == 1);
      if (!missed) {
        expect(cuts.where((db) => db == 0), hasLength(rejectReset ? 2 : 1));
      }
    });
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

  for (final (url, seconds) in [
    ('file:///tmp/edge.mp3', 35),
    ('https://example.org/edge.mp3', 21),
  ]) {
    test('reads $seconds seconds at each edge of $url', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final windows = <(String, int, int)>[];
      messenger.setMockMethodCallHandler(MixProfileCache.channel, (call) async {
        if (call.method == 'readMixEdge') {
          final args = call.arguments;
          windows.add((args['uri'], args['startUs'], args['endUs']));
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(MixProfileCache.channel, null),
      );
      final player = AudioPlayer();
      addTearDown(player.dispose);
      await player.setUrl(url, preload: false);
      final cache = MixProfileCache();
      const duration = Duration(minutes: 2);
      final window = Duration(seconds: seconds);
      await cache.read(player, duration, false, 1, 0);
      await cache.read(player, duration, true, 1, 0);
      expect(windows, [
        (url, 0, window.inMicroseconds),
        (url, (duration - window).inMicroseconds, duration.inMicroseconds),
      ]);
    });
  }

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

  for (final action in ['pause', 'skip', 'disable', 'handoff']) {
    test('a pending local profile never blocks playback or $action', () async {
      SharedPreferences.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp('mix-playback');
      addTearDown(() => directory.delete(recursive: true));
      final file = await File('${directory.path}/local.mp3').writeAsBytes([1]);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final pending = Completer<void>();
      int? profileId;
      final cancelled = <int>[];
      var edgeReads = 0;
      messenger.setMockMethodCallHandler(MixProfileCache.channel, (call) async {
        final args = call.arguments;
        if (call.method == 'cancelMixEdge') {
          cancelled.add(args['id']);
          pending.complete();
        } else if (args['endUs'] == 24000000) {
          profileId = args['id'];
          await pending.future;
        } else {
          edgeReads++;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(MixProfileCache.channel, null),
      );
      createHandler();
      await handler.setQueueData([
        AudioTrack(id: 'first', title: 'Local', url: '', path: file.path),
        _tracks.last,
      ]);
      await handler.play();
      await _until(() => profileId != null);
      expect(platform.players, hasLength(1));
      expect(edgeReads, 0);
      switch (action) {
        case 'pause':
          await handler.seek(const Duration(seconds: 15));
          await handler.setSpeedValue(1.2);
          expect(cancelled, isEmpty);
          await handler.pause();
        case 'skip':
          await handler.skipToNext();
        case 'disable':
          final config = await loadHeAudioHandlerRuntimeConfig(
            initialConfig: AppConfigState.initial,
          );
          await handler.syncConfig(
            apiBaseUrl: config.apiBaseUrl,
            authToken: config.authToken,
            wifiQualityPreference: config.wifiQualityPreference,
            cellularQualityPreference: config.cellularQualityPreference,
            lastSelectedQualityName: config.lastSelectedQualityName,
            enableDesktopLyric: config.enableDesktopLyric,
            enableDesktopLyricLock: config.enableDesktopLyricLock,
            lyricHighlightMode: config.lyricHighlightMode,
            lyricHighlightPresetColorValue:
                config.lyricHighlightPresetColorValue,
            lyricHighlightCustomColorValue:
                config.lyricHighlightCustomColorValue,
            lyricFontPresetIndex: config.lyricFontPresetIndex,
            enableWordByWordLyric: config.enableWordByWordLyric,
            enableAutoMix: false,
          );
        case 'handoff':
          final outgoing = platform.current;
          outgoing.events.add(
            outgoing.event(position: const Duration(seconds: 155)),
          );
          await _until(() => edgeReads == 2);
          outgoing.events.add(
            outgoing.event(position: const Duration(seconds: 178)),
          );
          await _until(() => handler.mediaItem.value?.id == 'second');
      }
      await _until(() => cancelled.isNotEmpty);
      expect(cancelled, [profileId]);
    });
  }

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

class _CuePlayer extends AudioPlayer {
  _CuePlayer(this.failSeek)
    : super(handleAudioSessionActivation: false, handleInterruptions: false);
  final bool failSeek;
  final seeks = <Duration?>[];

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    seeks.add(position);
    if (failSeek) throw StateError('seek failed');
    await super.seek(position, index: index);
  }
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
