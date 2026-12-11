import 'dart:math' as math;
import 'dart:typed_data';

import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

// Do not clip strong bins at mpv's visualizer default of -30 dB. The app's
// own projector controls the visible dynamic range after converting to linear.
const mpvVisualizerSpectrumSettings = mpv.SpectrumSettings(maxDb: 0);

VisualizerFftCaptureMessage encodeMpvVisualizerFft(mpv.FftFrame frame) {
  final minDb = mpvVisualizerSpectrumSettings.minDb;
  final dbRange = mpvVisualizerSpectrumSettings.maxDb - minDb;
  // Match the existing projector's byte-amplitude scale without treating
  // normalized dB values as linear amplitudes. The gain places -48 to -18 dB
  // in its visible range before high-frequency compensation.
  const linearGain = 1024.0;
  final data = Uint8List(frame.bins.length * 2);
  for (var i = 1; i < frame.bins.length; i++) {
    final value = frame.bins[i];
    if (!value.isFinite || value <= 0) continue;
    final db = minDb + value.clamp(0.0, 1.0) * dbRange;
    final linear = math.pow(10, db / 20) * linearGain;
    // mpv omits Nyquist; the packed FFT layout reserves data[1] for it.
    data[i * 2] = linear.round().clamp(0, 127);
  }
  return VisualizerFftCaptureMessage(
    samplingRate: frame.sampleRate,
    data: data,
  );
}
