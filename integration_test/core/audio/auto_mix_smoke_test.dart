import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_playback_engine.dart';
import 'package:he_music_flutter/core/audio/audio_player_factory.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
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

  for (final engine in AppPlaybackEngine.values) {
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
        final first = await File(
          '${directory.path}/first.wav',
        ).writeAsBytes(wave);
        final second = await File(
          '${directory.path}/second.wav',
        ).writeAsBytes(wave);
        final outgoing = createHeAudioPlayer();
        late AudioPlayer incoming;
        final handler = HeAudioHandler(
          player: outgoing,
          createAutoMixPlayer: () => incoming = createHeAudioPlayer(),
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
        await handler.mediaItem
            .firstWhere((item) => item?.id == 'second')
            .timeout(const Duration(seconds: 20));

        expect(outgoing.playing, isTrue);
        expect(incoming.playing, isTrue);
        await incoming.volumeStream
            .firstWhere((volume) => volume > 0 && volume < 1)
            .timeout(const Duration(seconds: 8));
        await incoming.volumeStream
            .firstWhere((volume) => volume == 1)
            .timeout(const Duration(seconds: 8));
        expect(handler.mediaItem.value?.id, 'second');
        expect(incoming.playing, isTrue);
      },
    );
  }
}
