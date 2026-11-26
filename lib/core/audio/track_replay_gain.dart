import 'dart:math' as math;

/// Server-supplied gain for one resolved audio representation (target −18 LUFS).
final class TrackReplayGain {
  const TrackReplayGain._(this.gainDb, this.peak);

  static TrackReplayGain? tryParse(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final gain = value['track_gain_db'];
    if (gain is! num || !gain.isFinite || gain.abs() > 60) return null;
    final peak = value['track_peak'];
    // Match the web client's plausibility bounds. Peaks above full scale can
    // still be meaningful, for example after decoding a lossy stream.
    return TrackReplayGain._(
      gain.toDouble(),
      peak is num && peak.isFinite && peak > 0 && peak <= 10
          ? peak.toDouble()
          : null,
    );
  }

  final double gainDb;
  final double? peak;

  double get safeGainDb {
    final linearPeak = peak;
    return linearPeak == null
        ? math.min(gainDb, 0)
        : math.min(gainDb, -20 * math.log(linearPeak) / math.ln10);
  }

  double get scale => math.pow(10, safeGainDb / 20).toDouble();

  Map<String, Object> toJson() => {
    'track_gain_db': gainDb,
    'track_peak': ?peak,
  };
}
