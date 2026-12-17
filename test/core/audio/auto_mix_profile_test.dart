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
    expect(plan.cutBass, isTrue);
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
