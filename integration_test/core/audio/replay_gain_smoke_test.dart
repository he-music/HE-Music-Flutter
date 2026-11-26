import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/core/audio/audio_handler_player_adapter.dart';
import 'package:he_music_flutter/core/audio/audio_player_factory.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';

import '../../support/cache_harness_origin.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native player keeps state and uses each source’s ReplayGain', (
    _,
  ) async {
    final directory = await Directory.systemTemp.createTemp('replay-gain');
    addTearDown(() => directory.delete(recursive: true));
    final wave = cacheHarnessWave(seconds: 6);
    final resolved = await File(
      '${directory.path}/remote.wav',
    ).writeAsBytes(wave);
    final local = await File('${directory.path}/local.wav').writeAsBytes(wave);
    final player = createHeAudioPlayer();
    final handler = HeAudioHandler(
      player: player,
      initialConfig: AppConfigState.initial,
      fetchSongUrlOverride:
          ({required songId, required platform, quality, format}) async => {
            'url': resolved.uri.toString(),
            'replay_gain': {'track_gain_db': -20},
          },
      fetchLyricsOverride: ({required trackId, platform, localPath}) async =>
          const LyricDocument.empty(),
    );
    addTearDown(handler.disposeHandler);
    final adapter = AudioHandlerPlayerAdapter(handler);
    await handler.setVolumeValue(0.4);
    await handler.setQueueData([
      const AudioTrack(id: 'remote', title: 'remote', url: '', platform: 'qq'),
      AudioTrack(id: 'local', title: 'local', url: local.uri.toString()),
    ]);
    await handler.play();
    await player.playerStateStream
        .firstWhere(
          (state) =>
              state.playing && state.processingState == ProcessingState.ready,
        )
        .timeout(const Duration(seconds: 10));
    final source = player.audioSource;

    final enabled = AppConfigState.initial.copyWith(enableReplayGain: true);
    await adapter.syncConfig(enabled);
    expect(player.volume, closeTo(0.04, 1e-9));
    expect(player.audioSource, same(source));
    expect(player.playing, isTrue);

    await handler.pause();
    await adapter.syncConfig(AppConfigState.initial);
    expect(player.volume, 0.4);
    await adapter.syncConfig(enabled);
    expect(player.playing, isFalse);
    await handler.playIndex(1);
    expect(player.volume, 0.4);
    expect(player.duration, greaterThan(Duration.zero));
  });
}
