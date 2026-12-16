import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:just_audio/just_audio.dart';
// The fake implements the same protocol as the vendored Dart player.
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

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

  Future<NativeAudioTestPlayer> playQueue({bool enabled = true}) async {
    AudioPlayer createPlayer() => AudioPlayer(
      handleAudioSessionActivation: false,
      handleInterruptions: false,
    );
    handler = HeAudioHandler(
      player: createPlayer(),
      createAutoMixPlayer: createPlayer,
      initialConfig: AppConfigState.initial.copyWith(enableAutoMix: enabled),
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_tracks);
    await handler.play();
    return platform.current;
  }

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

const _tracks = [
  AudioTrack(
    id: 'first',
    title: 'First',
    url: '',
    path: '/tmp/auto-mix-first.mp3',
  ),
  AudioTrack(
    id: 'second',
    title: 'Second',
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
