import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/playback_audio_info.dart';

void main() {
  test('normalizes source codec, sample rate and declared bitrate', () {
    expect(
      playbackAudioInfoFromAndroid((
        sampleMimeType: 'audio/mp4a-latm',
        sampleRate: 44100,
        averageBitrate: 255800,
      )),
      (
        codec: 'AAC',
        sampleRateHz: 44100,
        bitrateKbps: 256,
        approximateBitrate: false,
      ),
    );
  });

  test('leaves missing bitrate and unknown codecs absent', () {
    expect(
      playbackAudioInfoFromAndroid((
        sampleMimeType: 'audio/unknown',
        sampleRate: 48000,
        averageBitrate: null,
      )),
      (
        codec: null,
        sampleRateHz: 48000,
        bitrateKbps: null,
        approximateBitrate: false,
      ),
    );
    expect(
      playbackAudioInfoFromAndroid((
        sampleMimeType: 'audio/unknown',
        sampleRate: null,
        averageBitrate: null,
      )),
      isNull,
    );
  });
}
