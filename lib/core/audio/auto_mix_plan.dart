import 'dart:math';

import 'auto_mix_analysis.dart';
import 'auto_mix_profile.dart';
import 'auto_mix_track.dart';

enum MixCurve {
  blend,
  bassSwap,
  naturalTail;

  // Equal-power gains use this position instead of raw playback progress.
  double position(double t) => switch (this) {
    blend => t,
    naturalTail => t * t,
    bassSwap =>
      t < .375
          ? t / .75
          : t > .625
          ? 1 - (1 - t) / .75
          : .5,
  };
}

typedef AutoMixPlan = ({
  Duration overlap,
  MixCurve curve,
  Duration? syncPeriod,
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

const _phaseToleranceUs = 90000;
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
  return min(phase, period.inMicroseconds - phase) <= _phaseToleranceUs;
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
  MixTrackProfile? outgoingProfile,
  MixTrackProfile? incomingProfile,
}) {
  final trim = tail?.trim ?? Duration.zero;
  final silence = head?.trim ?? Duration.zero;
  var seek = silence;
  final end = outgoingDuration - trim;
  final grid = tail?.beat ?? beats;
  final incoming = head?.beat;
  final weakEntry = head != null && head.fading && !head.hot;
  final naturalTail = tail?.fading == true && weakEntry;
  var rate = 1.0;
  var scale = _keyScale(tail?.key, head?.key);
  Duration? syncPeriod;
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
      syncPeriod = grid.period;
    }
  }
  if (tail != null && head != null && tail.power > 0 && head.power > 0) {
    final step = (10 * log(tail.power / head.power) / ln10).abs();
    scale *= 1 + min(step, 12) / 12 * .4;
    if (head.hot && grid != null) {
      scale *= .6;
    } else if (naturalTail) {
      scale *= 1.4;
    }
  }
  final minimum = minimumMixOverlap * speed;
  // A missed lock restores normal speed. Reserve enough incoming media
  // for either outcome before choosing the overlap or moving the cue.
  final budgetRate = max(1.0, rate);
  var room = max(
    (((intro ?? Duration.zero) - silence).inMicroseconds / budgetRate).floor(),
    ((outro ?? Duration.zero) - trim).inMicroseconds,
  );
  var ceiling = min(
    (maximumMixOverlap * speed).inMicroseconds,
    min(
      end.inMicroseconds ~/ 4,
      ((incomingDuration - silence).inMicroseconds / budgetRate).floor(),
    ),
  );
  // Structure is not a vocal timestamp. Only shorten a lyric-free plan with
  // the nearer of the two structural boundaries.
  if (intro == null && outro == null) {
    final start = incomingProfile?.intro;
    final endRoom = outgoingProfile?.outro;
    room = min(
      start == null
          ? ceiling
          : ((start * 1e6 - silence.inMicroseconds) / budgetRate).floor(),
      endRoom == null ? ceiling : (endRoom * 1e6).floor() - trim.inMicroseconds,
    );
  }
  if (room >= minimum.inMicroseconds) ceiling = min(ceiling, room);
  if (intro != null &&
      outro != null &&
      room < minimum.inMicroseconds &&
      ceiling >= minimum.inMicroseconds) {
    return (
      overlap: minimum,
      curve: MixCurve.blend,
      syncPeriod: null,
      rate: 1.0,
      seek: seek,
      trim: trim,
    );
  }

  scale = max(.25, scale);
  var overlap = min(ceiling, (5000000 * speed * scale).round());
  final wholePeriod = outgoingProfile?.period;
  final period =
      grid?.period.inMicroseconds ??
      (wholePeriod == null ? null : (wholePeriod * 1e6).round());
  if (period != null) {
    // Whole-track tempo can size a phrase, but cannot establish a beat phase.
    final beatsWanted = grid == null ? 16 * min(scale, 1.0) : 32 * scale;
    final wanted = min((beatsWanted * period).round(), ceiling);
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
    int alignedOverlap(Duration cue) {
      if (grid == null) return min(count * period, ceiling);
      final entry = syncPeriod == null
          ? 0
          : (incoming!.anchor - cue).inMicroseconds / rate;
      final phase =
          ((end - grid.anchor).inMicroseconds + entry.round()) % period;
      final length =
          count * period + (phase > period / 2 ? phase - period : phase);
      return length > ceiling ? length - period : length;
    }

    overlap = alignedOverlap(silence);
    // Leave audible intros intact. Only a weak pickup clearly off the beat
    // can move, and never at the cost of the planned instrumental window.
    if (syncPeriod != null && weakEntry) {
      final beat = incoming!.period.inMicroseconds;
      final offset = (incoming.anchor - silence).inMicroseconds % beat;
      final cue = silence + Duration(microseconds: offset);
      final adjusted = alignedOverlap(cue);
      final requiredEnd =
          cue + Duration(microseconds: (adjusted * budgetRate).ceil());
      if (min(offset, beat - offset) > _phaseToleranceUs &&
          adjusted >= minimum.inMicroseconds &&
          requiredEnd <= incomingDuration &&
          (intro == null || requiredEnd <= intro)) {
        seek = cue;
        overlap = adjusted;
      }
    }
  }
  if (overlap < minimum.inMicroseconds) {
    return (
      overlap: Duration.zero,
      curve: MixCurve.blend,
      syncPeriod: null,
      rate: 1.0,
      seek: Duration.zero,
      trim: Duration.zero,
    );
  }
  return (
    overlap: Duration(microseconds: overlap),
    curve: naturalTail
        ? MixCurve.naturalTail
        : grid != null || tail != null || head != null
        ? MixCurve.bassSwap
        : MixCurve.blend,
    syncPeriod: syncPeriod,
    rate: rate,
    seek: seek,
    trim: trim,
  );
}
