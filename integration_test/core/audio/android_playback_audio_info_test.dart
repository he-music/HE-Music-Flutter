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

  testWidgets('Media3 reports formats only for the watched source and deck', (
    _,
  ) async {
    const wave = String.fromEnvironment('ANDROID_AUDIO_INFO_WAV');
    const m4a = String.fromEnvironment('ANDROID_AUDIO_INFO_M4A');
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
    final current = StreamIterator(firstDeck.watchAndroidAudioTrackFormat(pcm));
    addTearDown(current.cancel);
    const timeout = Duration(seconds: 5);
    expect(await current.moveNext().timeout(timeout), isTrue);
    expect(current.current?.sampleMimeType, 'audio/raw');
    expect(current.current?.sampleRate, 8000);
    expect(current.current?.averageBitrate, 128000);

    final preloaded = await secondDeck
        .watchAndroidAudioTrackFormat(preloadedAac)
        .first
        .timeout(timeout);
    expect(preloaded?.sampleMimeType, 'audio/mp4a-latm');
    expect(preloaded?.sampleRate, 8000);

    await firstDeck.setAudioSource(replacementAac);
    expect(await current.moveNext().timeout(timeout), isTrue);
    expect(current.current, isNull);
    await current.cancel();
    final wrongSource = await firstDeck
        .watchAndroidAudioTrackFormat(preloadedAac)
        .first
        .timeout(timeout);
    expect(wrongSource, isNull);
    final replacement = await firstDeck
        .watchAndroidAudioTrackFormat(replacementAac)
        .first
        .timeout(timeout);
    expect(replacement?.sampleMimeType, 'audio/mp4a-latm');

    final previousPlayerId = firstDeck.platformPlayerId;
    await firstDeck.stop();
    await firstDeck.load();
    expect(firstDeck.platformPlayerId, isNot(previousPlayerId));
    final reloaded = await firstDeck
        .watchAndroidAudioTrackFormat(replacementAac)
        .first
        .timeout(timeout);
    expect(reloaded, replacement);
  }, skip: !Platform.isAndroid);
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
