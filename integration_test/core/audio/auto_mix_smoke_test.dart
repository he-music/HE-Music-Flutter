import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_playback_engine.dart';
import 'package:he_music_flutter/core/audio/audio_player_factory.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/auto_mix_profile.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/core/audio/mpv_audio_platform.dart';
import 'package:he_music_flutter/core/audio/mpv_equalizer_settings.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';
// The test restores the platform registered by the native plugin.
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

import '../../support/cache_harness_origin.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mix reads average both channels after seeking', (_) async {
    final dir = await Directory.systemTemp.createTemp('mix-stereo');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File(
      '${dir.path}/right.wav',
    ).writeAsBytes(cacheHarnessWave(seconds: 2, rightOnly: true));
    final pcm = await MixPcmRead().read(
      file.uri,
      const Duration(seconds: 1),
      const Duration(seconds: 2),
    );
    final (rate, samples) = pcm!;
    expect(rate, 12000);
    expect(samples, hasLength(rate));
    final peak = samples.reduce((a, b) => a > b ? a : b);
    expect(peak, closeTo(3000 / 32768 / 2, 0.003));
  });

  testWidgets('native HTTP scans stop at the per-edge byte budget', (_) async {
    final dir = await Directory.systemTemp.createTemp('mix-budget');
    addTearDown(() => dir.delete(recursive: true));
    final server = CacheHarnessOrigin(
      evidence: File('${dir.path}/stats'),
      chunkDelay: Duration.zero,
      bytes: cacheHarnessWave(seconds: 200),
    );
    await server.start();
    addTearDown(server.close);
    // Deliberately request more PCM than a normal edge to exercise the
    // native limit independently of the planner's 21-second window.
    await MixPcmRead().read(
      server.base.resolve('/audio/demo'),
      Duration.zero,
      const Duration(seconds: 200),
    );
    expect(server.counts['range'], 64);
  });

  testWidgets('disposing the last deck cancels a shared range read', (_) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await server.close(force: true);
    });
    const rounds = 20;
    final opened = List.generate(rounds, (_) => Completer<void>());
    final closed = List.generate(rounds, (_) => Completer<void>());
    final ranges = <String?>[];
    server.listen((r) async {
      final round = ranges.length;
      ranges.add(r.headers.value(HttpHeaders.rangeHeader));
      final socket = await r.response.detachSocket(writeHeaders: false);
      socket.listen(
        (_) {},
        onDone: () {
          socket.destroy();
          closed[round].complete();
        },
      );
      opened[round].complete();
    });
    final profiles = MixProfileCache();
    for (var round = 0; round < rounds; round++) {
      final player = createHeAudioPlayer();
      try {
        await player.setUrl(
          'http://127.0.0.1:${server.port}/demo.wav',
          preload: false,
        );
        final jobs = List.generate(
          2,
          (_) =>
              profiles.read(player, const Duration(seconds: 30), false, 0, 0),
        );
        await opened[round].future.timeout(const Duration(seconds: 5));
        await player.dispose();
        await closed[round].future.timeout(const Duration(seconds: 5));
        expect(await Future.wait(jobs), [null, null]);
      } finally {
        await player.dispose();
      }
    }
    expect(ranges, List.filled(rounds, 'bytes=0-262143'));
  });

  for (final engine in AppPlaybackEngine.values) {
    testWidgets('${engine.name} reads the head and tail of an HTTP track', (
      _,
    ) async {
      if (engine == AppPlaybackEngine.mpv) {
        final previous = JustAudioPlatform.instance;
        MpvAudioPlatform.register(equalizer: MpvEqualizerSettings.off);
        addTearDown(() => JustAudioPlatform.instance = previous);
      }
      final dir = await Directory.systemTemp.createTemp('mix-origin');
      addTearDown(() => dir.delete(recursive: true));
      final server = CacheHarnessOrigin(
        evidence: File('${dir.path}/stats'),
        chunkDelay: Duration.zero,
      );
      await server.start();
      addTearDown(server.close);
      final player = createHeAudioPlayer();
      addTearDown(player.dispose);
      await player.setUrl(server.base.resolve('/audio/demo').toString());
      final profiles = MixProfileCache();
      for (final tail in [false, true]) {
        final edge = await profiles.read(
          player,
          const Duration(seconds: 30),
          tail,
          0,
          0,
        );
        expect(edge?.power, greaterThan(0));
        expect(
          await profiles.read(player, const Duration(seconds: 30), tail, 0, 0),
          same(edge),
        );
      }
    });
    testWidgets(
      '${engine.name} players overlap and hand off to the next track',
      (_) async {
        if (engine == AppPlaybackEngine.mpv) {
          final nativePlatform = JustAudioPlatform.instance;
          MpvAudioPlatform.register(equalizer: MpvEqualizerSettings.off);
          addTearDown(() => JustAudioPlatform.instance = nativePlatform);
        }
        final directory = await Directory.systemTemp.createTemp('auto-mix');
        addTearDown(() => directory.delete(recursive: true));
        final wave = cacheHarnessWave(seconds: 12);
        // 120 BPM followed by 125 BPM with 500 ms leading silence.
        for (int i = 0; i < 12 * 44100; i++) {
          if (i % 22050 >= 3969) wave.fillRange(44 + i * 2, 46 + i * 2, 0);
        }
        final first = await File(
          '${directory.path}/first.wav',
        ).writeAsBytes(wave);
        final nextWave = cacheHarnessWave(seconds: 12);
        for (int i = 0; i < 12 * 44100; i++) {
          if (i < 22050 || (i - 22050) % 21168 >= 3969) {
            nextWave.fillRange(44 + i * 2, 46 + i * 2, 0);
          }
        }
        final second = await File(
          '${directory.path}/second.wav',
        ).writeAsBytes(nextWave);
        final outgoing = createHeAudioPlayer();
        final candidates = <AudioPlayer>[];
        final handler = HeAudioHandler(
          player: outgoing,
          createAutoMixPlayer: () {
            final player = createHeAudioPlayer();
            candidates.add(player);
            return player;
          },
          initialConfig: AppConfigState.initial.copyWith(enableAutoMix: true),
          fetchLyricsOverride:
              ({required trackId, platform, localPath}) async =>
                  const LyricDocument.empty(),
        );
        addTearDown(handler.disposeHandler);
        await handler.setQueueData([
          AudioTrack(id: 'first', title: 'First', url: first.uri.toString()),
          AudioTrack(id: 'second', title: 'Second', url: second.uri.toString()),
        ]);
        await handler.play();
        final analysis = MixProfileCache();
        final tail = await analysis.read(
          outgoing,
          const Duration(seconds: 12),
          true,
          0,
          0,
        );
        expect(tail?.power, greaterThan(0));
        await handler.mediaItem
            .firstWhere((item) => item?.id == 'second')
            .timeout(const Duration(seconds: 20));

        // A canceled preload can be replaced before the handoff. Keep the deck
        // playing the second track even when the next preload begins.
        final incoming = candidates.singleWhere((player) => player.playing);
        expect(outgoing.playing, isTrue);
        expect(incoming.playing, isTrue);
        expect(incoming.speed, closeTo(.96, .01));
        expect(
          incoming.position,
          greaterThanOrEqualTo(const Duration(milliseconds: 400)),
        );
        final head = await analysis.read(
          incoming,
          const Duration(seconds: 12),
          false,
          0,
          0,
        );
        expect(head?.trim, const Duration(milliseconds: 450));
        await incoming.volumeStream
            .firstWhere((volume) => volume > 0 && volume < 1)
            .timeout(const Duration(seconds: 8));
        await incoming.volumeStream
            .firstWhere((volume) => volume == 1)
            .timeout(const Duration(seconds: 8));
        expect(handler.mediaItem.value?.id, 'second');
        expect(incoming.playing, isTrue);
        expect(incoming.speed, 1);
      },
    );
  }
}
