import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/auto_mix_profile.dart';
import 'package:he_music_flutter/core/audio/auto_mix_plan.dart';

MixProfile? _pulse(double interval, {bool tail = false}) {
  const rate = 12000;
  final data = Float32List(12 * rate);
  for (var i = rate; i < data.length - rate; i++) {
    final t = i / rate;
    final hit = (t - 1) % interval;
    data[i] = hit < .09 ? (.09 - hit) * sin(2 * pi * 220 * t) : 0;
  }
  return measureMixSamples((
    samples: data,
    rate: rate,
    origin: Duration.zero,
    tail: tail,
  ));
}

void main() {
  MixProfile? syncopated(
    double offbeat, {
    bool tail = false,
    int seconds = 16,
    int evenIntro = 0,
    bool pause = false,
    bool drift = false,
  }) {
    const rate = 12000;
    final data = Float32List(rate * seconds);
    for (var i = 0; i < data.length; i++) {
      final time = i / rate;
      if (pause && time >= 2 && time < 14) continue;
      final t = (time - .17 - (drift && time >= 8 ? .125 : 0)) % .5;
      final hit = t % .25;
      data[i] =
          (time < evenIntro || t < .25 ? 1 : offbeat) *
          exp(-hit * 70) *
          cos(2 * pi * 160 * hit);
    }
    return measureMixSamples((
      samples: data,
      rate: rate,
      origin: tail ? const Duration(milliseconds: 137130) : Duration.zero,
      tail: tail,
    ));
  }

  test('syncopation preserves the phase in absolute media time', () {
    for (final tail in [false, true]) {
      final grid = syncopated(.36, tail: tail)?.beat;
      expect(grid?.period.inMilliseconds, closeTo(500, 3));
      final delta = grid!.anchor.inMilliseconds - (tail ? 137130 : 0) - 170;
      expect((delta + 250) % 500 - 250, closeTo(0, 60));
    }
  });

  test('equally strong subdivisions have no unambiguous beat phase', () {
    expect(syncopated(1)?.beat, isNull);
  });

  test('sparse or drifting attacks do not justify a tempo lock', () {
    expect(syncopated(.36, pause: true)?.beat, isNull);
    expect(syncopated(.36, drift: true)?.beat, isNull);
  });

  test('a longer local window can resolve ambiguous subdivisions', () {
    expect(syncopated(.36, evenIntro: 6)?.beat, isNull);
    final long = syncopated(.36, evenIntro: 6, seconds: 30);
    expect(long?.beat?.period.inMilliseconds, closeTo(500, 3));
  });

  test('measures independent tempos and uses the trimmed incoming cue', () {
    final tail = _pulse(.5, tail: true)!;
    final head = _pulse(.48)!;
    expect(tail.beat?.period.inMilliseconds, closeTo(500, 3));
    expect(head.beat?.period.inMilliseconds, closeTo(480, 3));
    expect(head.trim, const Duration(milliseconds: 950));
    expect(tail.trim, greaterThan(const Duration(seconds: 1)));
    final plan = planAutoMix(
      outgoingDuration: const Duration(seconds: 12),
      incomingDuration: const Duration(seconds: 12),
      speed: 1.25,
      tail: tail,
      head: head,
    );
    expect(plan.rate, closeTo(.96, .01));
    expect(plan.seek, head.trim);
    expect(plan.trim, tail.trim);
    final period = tail.beat!.period;
    final remaining =
        plan.trim + plan.overlap - const Duration(milliseconds: 250);
    expect(mixPhaseAligned(plan, period, remaining, plan.seek), isFalse);
    expect(
      mixPhaseAligned(
        plan,
        period,
        remaining,
        plan.seek + const Duration(milliseconds: 240),
      ),
      isTrue,
    );
    expect(plan.curve, MixCurve.bassSwap);
    final phase =
        ((const Duration(seconds: 12) -
                    plan.trim -
                    plan.overlap -
                    tail.beat!.anchor)
                .inMicroseconds +
            (head.beat!.anchor - plan.seek).inMicroseconds / plan.rate) /
        tail.beat!.period.inMicroseconds;
    expect(phase, closeTo(phase.round(), .001));
  });

  test('only the chord near the transition determines the mix key', () {
    const rate = 12000;
    final data = Float32List(rate * 30);
    const major = [261.63, 329.63, 392.0];
    const minor = [293.66, 349.23, 440.0];
    for (var i = 0; i < data.length; i++) {
      final chord = i < 8 * rate ? major : minor;
      for (var note = 0; note < chord.length; note++) {
        data[i] +=
            (note == 0 ? .2 : .105) * sin(2 * pi * chord[note] * i / rate);
      }
    }
    MixKey? key(bool tail) => measureMixSamples((
      samples: data,
      rate: rate,
      origin: Duration.zero,
      tail: tail,
    ))?.key;
    expect(key(false), (tonic: 0, minor: false));
    expect(key(true), (tonic: 2, minor: true));
  });

  test('classifies a C major profile and rejects silent PCM', () {
    const rate = 12000;
    final samples = Float32List(rate * 6);
    MixProfile? measure() => measureMixSamples((
      samples: samples,
      rate: rate,
      origin: Duration.zero,
      tail: false,
    ));
    expect(measure(), isNull);
    const strengths = [
      6.35,
      2.23,
      3.48,
      2.33,
      4.38,
      4.09,
      2.52,
      5.19,
      2.39,
      3.66,
      2.29,
      2.88,
    ];
    for (int i = 0; i < samples.length; i++) {
      for (var note = 0; note < 12; note++) {
        final hz = 440 * pow(2, (note + 3) / 12);
        samples[i] += strengths[note] * .01 * sin(2 * pi * hz * i / rate);
      }
    }
    expect(measure()?.key, (tonic: 0, minor: false));
  });
}
