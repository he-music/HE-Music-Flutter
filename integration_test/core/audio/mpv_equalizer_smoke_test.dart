import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/mpv_audio_platform.dart';
import 'package:he_music_flutter/core/audio/mpv_equalizer_settings.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'actual MPV keeps EQ changes through seek and track replacement',
    (_) async {
      mpv.MpvAudioKit.ensureInitialized();
      final directory = await Directory.systemTemp.createTemp('he-music-eq-');
      addTearDown(() => directory.delete(recursive: true));
      final first = await _writeTone(directory, 'first.wav', 125);
      final second = await _writeTone(directory, 'second.wav', 250);
      final native = mpv.Player();
      final settings = MpvEqualizerSettings.off
          .withEnabled(true)
          .withPreset(MpvEqualizerPreset.bass);
      final platform = MpvAudioPlatform.withPlayer(
        () => native,
        equalizer: settings,
      );
      addTearDown(() => platform.disposeAllPlayers(DisposeAllPlayersRequest()));
      final player = await platform.init(InitRequest(id: 'eq-smoke'));
      await native.setMute(true);

      Future<void> load(File file) => player
          .load(
            LoadRequest(
              audioSourceMessage: ProgressiveAudioSourceMessage(
                id: file.path,
                uri: file.uri.toString(),
              ),
            ),
          )
          .timeout(const Duration(seconds: 15));

      await load(first);
      final initialFilters = await native.getRawProperty('af');
      expect(initialFilters, contains('gain=%5%5.500'));
      expect(initialFilters, contains('gain=%5%4.250'));
      expect(initialFilters, contains('precision=f64'));
      unawaited(player.play(PlayRequest()));
      await native.stream.position
          .firstWhere((position) => position > Duration.zero)
          .timeout(const Duration(seconds: 5));

      final deepBass = settings.withPreset(MpvEqualizerPreset.deepBass);
      await platform.setEqualizer(deepBass);
      expect(await native.getRawProperty('af'), contains('gain=%5%7.500'));

      await platform.setEqualizer(deepBass.withGain(0, -6));
      await player.seek(SeekRequest(position: const Duration(seconds: 1)));
      expect(await native.getRawProperty('af'), contains('gain=%6%-6.000'));
      await load(second);
      expect(await native.getRawProperty('af'), contains('gain=%6%-6.000'));

      await platform.setEqualizer(settings.withEnabled(false));
      expect(await native.getRawPropertyNode('af'), isEmpty);
      await player.pause(PauseRequest());
    },
  );
}

Future<File> _writeTone(Directory directory, String name, int frequency) {
  const sampleRate = 44100;
  const sampleCount = 5 * sampleRate;
  final wav = ByteData(44 + 2 * sampleCount)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, 36 + 2 * sampleCount, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // fmt
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // Mono
    ..setUint32(24, sampleRate, Endian.little)
    ..setUint32(28, sampleRate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, 2 * sampleCount, Endian.little);
  for (var i = 0; i < sampleCount; i++) {
    final sample = (8192 * math.sin(2 * math.pi * frequency * i / sampleRate))
        .round();
    wav.setInt16(44 + 2 * i, sample, Endian.little);
  }
  return File('${directory.path}/$name').writeAsBytes(wav.buffer.asUint8List());
}
