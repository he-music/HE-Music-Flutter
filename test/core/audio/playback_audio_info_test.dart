import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/playback_audio_info.dart';

void main() {
  test('normalizes source codec, sample rate and declared bitrate', () {
    expect(
      playbackAudioInfoFromNative((
        sampleMimeType: 'audio/mp4a-latm',
        sampleRate: 44100,
        bitrate: 255800,
        approximateBitrate: false,
      )),
      (
        codec: 'AAC',
        sampleRateHz: 44100,
        bitrateKbps: 256,
        approximateBitrate: false,
      ),
    );
  });

  test('retains the estimated bitrate marker when a bitrate is shown', () {
    final info = playbackAudioInfoFromNative((
      sampleMimeType: 'audio/raw',
      sampleRate: 8000,
      bitrate: 128000,
      approximateBitrate: true,
    ));
    expect(info?.bitrateKbps, 128);
    expect(info?.approximateBitrate, isTrue);
  });

  test('leaves missing bitrate and unknown codecs absent', () {
    expect(
      playbackAudioInfoFromNative((
        sampleMimeType: 'audio/unknown',
        sampleRate: 48000,
        bitrate: null,
        approximateBitrate: true,
      )),
      (
        codec: null,
        sampleRateHz: 48000,
        bitrateKbps: null,
        approximateBitrate: false,
      ),
    );
    expect(
      playbackAudioInfoFromNative((
        sampleMimeType: 'audio/unknown',
        sampleRate: null,
        bitrate: null,
        approximateBitrate: false,
      )),
      isNull,
    );
  });
}
