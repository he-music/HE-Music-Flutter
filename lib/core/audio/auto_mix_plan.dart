import 'dart:math';

import 'auto_mix_analysis.dart';
import 'auto_mix_profile.dart';

typedef AutoMixPlan = ({
  Duration overlap,
  bool cutBass,
  double rate,
  Duration seek,
  Duration trim,
});

double _keyScale(MixKey? a, MixKey? b) {
  if (a == null || b == null) return 1;
  final interval = (b.tonic - a.tonic) % 12;
  if (a.minor == b.minor) {
    if (const [0, 5, 7].contains(interval)) return 1;
    if (interval == 2 || interval == 10) return .85;
  } else {
    if (interval == (a.minor ? 3 : 9)) return 1;
    if (interval == 0) return .85;
  }
  return const [1, 6, 11].contains(interval) ? 0.4 : 0.7;
}

const minimumMixOverlap = Duration(milliseconds: 800);
const maximumMixOverlap = Duration(seconds: 25);

// Compare both playheads at the same instant, accounting for the time the
// incoming deck has already spent playing silently at the sync rate.
bool mixPhaseAligned(
  AutoMixPlan plan,
  Duration period,
  Duration remaining,
  Duration incoming,
) {
  final error =
      (plan.overlap + plan.trim - remaining).inMicroseconds -
      (incoming - plan.seek).inMicroseconds / plan.rate;
  final phase = error % period.inMicroseconds;
  return min(phase, period.inMicroseconds - phase) <= 90000;
}

/// Playback speed converts wall-clock defaults to media time. A beat grid
/// already measures media time, so the number of beats stays unchanged.
AutoMixPlan planAutoMix({
  required Duration outgoingDuration,
  required Duration incomingDuration,
  required double speed,
  Duration? outro,
  Duration? intro,
  BeatGrid? beats,
  MixProfile? tail,
  MixProfile? head,
}) {
  final trim = tail?.trim ?? Duration.zero;
  final seek = head?.trim ?? Duration.zero;
  final end = outgoingDuration - trim;
  final grid = tail?.beat ?? beats;
  final incoming = head?.beat;
  var rate = 1.0;
  var scale = _keyScale(tail?.key, head?.key);
  var locked = false;
  if (grid != null && incoming != null) {
    final raw = grid.period.inMicroseconds / incoming.period.inMicroseconds;
    final ratio = raw / pow(2, (log(raw) / ln2).round());
    final delta = (ratio - 1).abs();
    scale *= delta < .015
        ? 1.3
        : delta <= .0594
        ? 1.2
        : delta <= .12
        ? 1.1
        : delta <= .25
        ? 0.6
        : 0.5;
    if (delta <= .12) {
      rate = 1 / ratio;
      locked = true;
    }
  }
  if (tail != null && head != null && tail.power > 0 && head.power > 0) {
    final step = (10 * log(tail.power / head.power) / ln10).abs();
    scale *= 1 + min(step, 12) / 12 * .4;
    if (head.hot && grid != null) {
      scale *= .6;
    } else if (tail.fading && head.fading) {
      scale *= 1.4;
    }
  }
  final minimum = minimumMixOverlap * speed;
  final room = max(
    (((intro ?? Duration.zero) - seek).inMicroseconds / rate).round(),
    ((outro ?? Duration.zero) - trim).inMicroseconds,
  );
  var ceiling = min(
    (maximumMixOverlap * speed).inMicroseconds,
    min(
      end.inMicroseconds ~/ 4,
      ((incomingDuration - seek).inMicroseconds / rate).floor(),
    ),
  );
  if (room >= minimum.inMicroseconds) ceiling = min(ceiling, room);
  if (intro != null &&
      outro != null &&
      room < minimum.inMicroseconds &&
      ceiling >= minimum.inMicroseconds) {
    return (
      overlap: minimum,
      cutBass: false,
      rate: 1.0,
      seek: seek,
      trim: trim,
    );
  }

  scale = max(.25, scale);
  var overlap = min(ceiling, (5000000 * speed * scale).round());
  if (grid != null) {
    final period = grid.period.inMicroseconds;
    final entry = locked ? (incoming!.anchor - seek).inMicroseconds / rate : 0;
    final phase = ((end - grid.anchor).inMicroseconds + entry.round()) % period;
    final wanted = min((32 * period * scale).round(), ceiling);
    int unitFor(num count) => count >= 16
        ? 16
        : count >= 4
        ? 4
        : 1;
    final unit = unitFor(wanted / period);
    var count = max(1, (wanted / (unit * period)).round() * unit);
    while (count * period > ceiling && count > 1) {
      count -= unitFor(count - unitFor(count));
    }
    overlap = count * period + (phase > period / 2 ? phase - period : phase);
    if (overlap > ceiling) overlap -= period;
  }
  if (overlap < minimum.inMicroseconds) {
    return (
      overlap: Duration.zero,
      cutBass: false,
      rate: 1.0,
      seek: Duration.zero,
      trim: Duration.zero,
    );
  }
  return (
    overlap: Duration(microseconds: overlap),
    cutBass: grid != null || tail != null || head != null,
    rate: rate,
    seek: seek,
    trim: trim,
  );
}
