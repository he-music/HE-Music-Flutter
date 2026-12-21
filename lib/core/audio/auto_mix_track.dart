import 'dart:math';
import 'dart:typed_data';

/// All values are seconds. No beat origin is inferred from a whole-track tempo.
typedef MixTrackProfile = ({double? period, double? intro, double? outro});

const _fps = 50;
const _frame = 12000 ~/ _fps;
const _bands = 3;

// Two nested block means split each 12 kHz frame into three power envelopes.
// The residuals and slow mean sum to the original power; no PCM is retained.
Float32List measureTrackChunk(Float32List samples) {
  final frames = samples.length ~/ _frame;
  final features = Float32List(frames * _bands);
  for (var frame = 0; frame < frames; frame++) {
    double power = 0, fast = 0, slow = 0;
    final end = (frame + 1) * _frame;
    for (var p = frame * _frame; p < end; p += 24) {
      double total = 0;
      for (var j = p; j < p + 24; j += 4) {
        final a = samples[j],
            b = samples[j + 1],
            c = samples[j + 2],
            d = samples[j + 3];
        final sum = a + b + c + d;
        power += a * a + b * b + c * c + d * d;
        fast += sum * sum / 4;
        total += sum;
      }
      slow += total * total / 24;
    }
    final index = frame * _bands;
    features[index] = slow / _frame;
    features[index + 1] = max(0.0, fast - slow) / _frame;
    features[index + 2] = max(0.0, power - fast) / _frame;
  }
  return features;
}

double _correlation(List<double> pulse, int lag) {
  double sum = 0;
  for (var i = lag; i < pulse.length; i++) {
    sum += pulse[i] * pulse[i - lag];
  }
  return sum;
}

double? pulsePeriod(List<double> pulse, double hop) {
  final energy = pulse.fold(0.0, (sum, v) => sum + v * v);
  final first = (60 / (175 * hop)).round();
  final last = (60 / (75 * hop)).round();
  double? peakLag(int low, int high) {
    final scores = Float64List(high - low + 3);
    for (var lag = low - 1; lag <= high + 1; lag++) {
      scores[lag - low + 1] = _correlation(pulse, lag);
    }
    var peak = 1;
    for (var i = 2; i < scores.length - 1; i++) {
      if (scores[i] > scores[peak]) peak = i;
    }
    final left = scores[peak - 1],
        center = scores[peak],
        right = scores[peak + 1];
    if (center < .35 * energy || center <= left || center <= right) return null;
    return low + peak - 1 + (right - left) / (2 * (2 * center - left - right));
  }

  final beat = peakLag(first, last);
  if (beat == null) return null;
  // A four-beat baseline reduces cumulative drift from the 20 ms frame step.
  final bar = (beat * 4).round();
  final period = (peakLag(bar - 2, bar + 2) ?? beat * 4) * hop / 4;
  if (period < 60 / 175 ||
      period > 60 / 75 ||
      pulse.length * hop < 8 * period) {
    return null;
  }
  return period;
}

// Score the one-, two- and four-beat lags together. An isolated offbeat
// peak is poor evidence for choosing a whole-track phrase length.
double? _sectionPeriod(Float32List section) {
  final mean = section.reduce((a, b) => a + b) / section.length;
  final pulse = section.map((v) => max(0.0, v - mean)).toList();
  final energy = _correlation(pulse, 0);
  if (energy == 0) return null;
  final first = (4 * _fps * 60 / 175).ceil();
  final last = (4 * _fps * 60 / 75).floor();
  final scores = Float64List(last + 1);
  for (var lag = first ~/ 4; lag <= last; lag++) {
    scores[lag] = _correlation(pulse, lag) / (pulse.length - lag);
  }
  double at(double lag) {
    final i = lag.floor();
    return scores[i] + (lag - i) * (scores[i + 1] - scores[i]);
  }

  double best = 0, total = 0;
  var bar = 0;
  for (var i = first; i <= last; i++) {
    final strength = at(i / 4) + .7 * at(i / 2) + .5 * scores[i];
    total += strength;
    if (strength > best) {
      best = strength;
      bar = i;
    }
  }
  if (best <= 1.35 * total / (last - first + 1) ||
      best * pulse.length < .35 * energy) {
    return null;
  }
  // Reject sparse spikes: effective support must cover roughly a third of
  // the expected attacks, even when the autocorrelation peak is high.
  final sum = pulse.reduce((a, b) => a + b);
  if (sum * sum / energy < 4 * pulse.length / (3 * bar)) return null;
  return bar / (4 * _fps);
}

// Reject both sparse evidence and conflicting tempos, rather than averaging
// different sections into a tempo that doesn't describe either one.
double? _stablePeriod(Float32List onsets) {
  final count = onsets.length ~/ (20 * _fps);
  if (count < 2) return null;
  final votes = <double>[];
  for (var i = 0; i < count; i++) {
    final section = Float32List.sublistView(
      onsets,
      i * onsets.length ~/ count,
      (i + 1) * onsets.length ~/ count,
    );
    final period = _sectionPeriod(section);
    if (period != null) votes.add(period);
  }
  if (votes.length <= count / 2) return null;
  votes.sort();
  final median = votes[votes.length ~/ 2];
  final agree = votes.where((v) => (v - median).abs() <= median * .02).length;
  return agree > count / 2 && agree >= votes.length * .75 ? median : null;
}

MixTrackProfile buildTrackProfile(Float32List features) {
  final frames = features.length ~/ _bands;
  final onsets = Float32List(frames);
  final seconds = frames ~/ _fps;
  final levels = Float64List(seconds * _bands);
  for (var frame = 0; frame < frames; frame++) {
    final second = frame ~/ _fps;
    for (var band = 0; band < _bands; band++) {
      final index = frame * _bands + band;
      final power = features[index];
      if (second < seconds) levels[second * _bands + band] += power;
      if (frame > 0) {
        onsets[frame] += max(0.0, sqrt(power) - sqrt(features[index - _bands]));
      }
    }
    // Suppress small level fluctuations from framing a sustained tone.
    final index = frame * _bands;
    final power = features[index] + features[index + 1] + features[index + 2];
    if (onsets[frame] < sqrt(power) * .1) onsets[frame] = 0;
  }
  double energy(int s) =>
      levels[s * _bands] + levels[s * _bands + 1] + levels[s * _bands + 2];
  double peak = 0;
  for (var s = 0; s < seconds; s++) {
    peak = max(peak, energy(s));
  }
  // Require a sustained 6 dB step or a redistribution of band power.
  // This is a structural cue, never a vocal timestamp or a seek target.
  bool changed(int before, int after) {
    final a = energy(before), b = energy(after);
    if (min(a, b) <= peak * 1e-4) return false;
    if (max(a, b) >= 4 * min(a, b)) return true;
    double distance = 0;
    for (var band = 0; band < _bands; band++) {
      distance +=
          (levels[before * _bands + band] / a -
                  levels[after * _bands + band] / b)
              .abs();
    }
    return distance >= .7;
  }

  double? boundary(bool tail) {
    for (var s = 3; s <= min(30, seconds - 3); s++) {
      final edge = tail ? seconds - s : s;
      if (changed(edge - 1, edge) &&
          !changed(edge - 2, edge - 1) &&
          !changed(edge, edge + 1) &&
          changed(edge - 2, edge + 1) &&
          changed(edge - 3, edge + 2)) {
        return s.toDouble();
      }
    }
    return null;
  }

  return (
    period: _stablePeriod(onsets),
    intro: boundary(false),
    outro: boundary(true),
  );
}
