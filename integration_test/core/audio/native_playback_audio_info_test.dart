// Exercise the same just_audio loopback transport used by stream sources.
// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native formats belong to the watched source and deck', (
    _,
  ) async {
    const wave = String.fromEnvironment('NATIVE_AUDIO_INFO_WAV');
    const m4a = String.fromEnvironment('NATIVE_AUDIO_INFO_M4A');
    expect(wave, isNotEmpty, reason: 'pass the vendored silence.wav as base64');
    expect(m4a, isNotEmpty, reason: 'pass the vendored silence.m4a as base64');

    final firstDeck = AudioPlayer();
    final secondDeck = AudioPlayer();
    addTearDown(firstDeck.dispose);
    addTearDown(secondDeck.dispose);
    final pcm = _FixtureSource(wave, 'audio/wav');
    final preloadedAac = _FixtureSource(m4a, 'audio/mp4');
    final replacementAac = _FixtureSource(m4a, 'audio/mp4');

    await firstDeck.setAudioSource(pcm);
    await secondDeck.setAudioSource(preloadedAac);
    final current = StreamIterator(firstDeck.watchNativeAudioTrackFormat(pcm));
    addTearDown(current.cancel);
    const timeout = Duration(seconds: 5);
    do {
      expect(await current.moveNext().timeout(timeout), isTrue);
    } while (current.current == null);
    expect(current.current?.sampleMimeType, 'audio/raw');
    expect(current.current?.sampleRate, 8000);
    if (Platform.isAndroid) {
      expect(current.current?.bitrate, 128000);
      expect(current.current?.approximateBitrate, isFalse);
    } else {
      // AVPlayer may not provide a data rate for HTTP audio tracks.
      expect(
        current.current?.approximateBitrate,
        current.current?.bitrate != null,
      );
    }

    final preloaded = await secondDeck
        .watchNativeAudioTrackFormat(preloadedAac)
        .firstWhere((format) => format != null)
        .timeout(timeout);
    expect(preloaded?.sampleMimeType, 'audio/mp4a-latm');
    expect(preloaded?.sampleRate, 8000);
    if (!Platform.isAndroid) {
      expect(preloaded?.approximateBitrate, preloaded?.bitrate != null);
    }

    await firstDeck.setAudioSource(replacementAac);
    expect(await current.moveNext().timeout(timeout), isTrue);
    expect(current.current, isNull);
    await current.cancel();
    final replacement = await firstDeck
        .watchNativeAudioTrackFormat(replacementAac)
        .firstWhere((format) => format != null)
        .timeout(timeout);
    expect(replacement?.sampleMimeType, 'audio/mp4a-latm');
    final wrongSource = await firstDeck
        .watchNativeAudioTrackFormat(preloadedAac)
        .first
        .timeout(timeout);
    expect(wrongSource, isNull);

    final previousPlayerId = firstDeck.platformPlayerId;
    await firstDeck.stop();
    await firstDeck.load();
    expect(firstDeck.platformPlayerId, isNot(previousPlayerId));
    final reloaded = await firstDeck
        .watchNativeAudioTrackFormat(replacementAac)
        .firstWhere((format) => format != null)
        .timeout(timeout);
    expect(reloaded, replacement);
  }, skip: !(Platform.isAndroid || Platform.isIOS || Platform.isMacOS));
}

// Use the player's loopback HTTP proxy with the existing silent fixtures.
class _FixtureSource extends StreamAudioSource {
  _FixtureSource(String fixture, this.contentType)
    : bytes = base64Decode(fixture);

  final List<int> bytes;
  final String contentType;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final data = bytes.sublist(start ?? 0, end ?? bytes.length);
    return StreamAudioResponse(
      sourceLength: start == null ? null : bytes.length,
      contentLength: data.length,
      offset: start,
      contentType: contentType,
      stream: Stream.value(data),
    );
  }
}
