import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/audio_spectrum_frame.dart';
import 'package:he_music_flutter/core/audio/audio_spectrum_projector.dart';
import 'package:he_music_flutter/core/audio/mpv_visualizer_fft.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

void main() {
  test('silence and very low broadband bins do not fill the spectrum', () {
    expect(_project(_tone(0)).bands, everyElement(0));

    // -70 dB in every bin is quiet even with high-frequency compensation.
    final frame = _tone(0);
    frame.bins.fillRange(0, frame.bins.length, 0.30);
    expect(_project(frame).bands, everyElement(0));
  });

  test('a louder tone raises its frequency bands, not the entire ring', () {
    final quiet = _project(_tone(0.03)).bands;
    final loud = _project(_tone(0.3)).bands;
    final ranges = buildAudioSpectrumBinRanges(
      mpvVisualizerSpectrumSettings.fftSize ~/ 2 + 1,
    );
    final toneBand = ranges.indexWhere(
      (range) => range.start <= _toneBin && range.end > _toneBin,
    );

    expect(quiet[toneBand], greaterThan(0));
    expect(loud[toneBand], greaterThan(quiet[toneBand] + 0.3));
    expect(loud.where((value) => value > 0.1).length, lessThan(5));
  });
}

const _toneBin = 40;

mpv.FftFrame _tone(double amplitude) {
  const settings = mpvVisualizerSpectrumSettings;
  final processor = mpv.BandProcessor(settings);
  final samples = Float32List.fromList(
    List<double>.generate(
      settings.fftSize * 2,
      (i) =>
          amplitude * math.sin(2 * math.pi * _toneBin * i / settings.fftSize),
    ),
  );
  return processor.process(
    mpv.PcmFrame(
      samples: samples,
      timestamp: Duration.zero,
      sampleRate: 48000,
      channels: 1,
    ),
  )!;
}

AudioSpectrumFrame _project(mpv.FftFrame frame) {
  final message = encodeMpvVisualizerFft(frame);
  final capture = VisualizerFftCapture(
    samplingRate: message.samplingRate,
    data: Int8List.view(message.data.buffer),
  );
  return const AudioSpectrumProjector().project(
    binCount: capture.length,
    magnitudeAt: capture.getMagnitude,
  );
}
