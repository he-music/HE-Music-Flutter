import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/auto_mix_plan.dart';
import 'package:he_music_flutter/core/audio/auto_mix_track.dart';

const rate = 12000;
Float32List song(double Function(double) periodAt) {
  final data = Float32List(rate * 60);
  for (var i = 0; i < data.length; i++) {
    final t = i / rate;
    final p = periodAt(t);
    data[i] = (p == 0 ? .03 : exp(-(t % p) * 35)) * sin(2 * pi * 150 * t);
  }
  return data;
}

void main() {
  test(
    'whole frame chunks preserve features without padding the final partial frame',
    () {
      final pcm = Float32List.sublistView(song((_) => .5), 0, 60 * rate - 13);
      final all = measureTrackChunk(pcm);
      const split = rate * 19;
      final a = measureTrackChunk(Float32List.sublistView(pcm, 0, split));
      final b = measureTrackChunk(Float32List.sublistView(pcm, split));
      expect(all.length, 3 * (60 * 50 - 1));
      expect([...a, ...b], all);
    },
  );

  test('a stable body can establish tempo through a quiet intro and outro', () {
    final result = buildTrackProfile(
      measureTrackChunk(song((t) => t < 12 || t >= 48 ? 0 : .5)),
    );
    expect(result.period, closeTo(.5, .0005));
    expect(result.intro, 12);
    expect(result.outro, 12);
  });

  test(
    'a tempo change, silence and isolated spikes are not a stable pulse',
    () {
      final changing = song((t) => t < 30 ? .4 : .6);
      expect(buildTrackProfile(measureTrackChunk(changing)).period, isNull);
      final pcm = Float32List(rate * 60)..[12 * rate] = 1;
      expect(buildTrackProfile(measureTrackChunk(pcm)), (
        period: null,
        intro: null,
        outro: null,
      ));
      expect(
        buildTrackProfile(
          measureTrackChunk(Float32List.sublistView(changing, 0, 10 * rate)),
        ).period,
        isNull,
      );
    },
  );

  test(
    'tonal frame variation, sparse attacks and alternating levels are not sections or beats',
    () {
      final tone = Float32List(60 * rate);
      final alternating = Float32List(60 * rate);
      for (var i = 0; i < tone.length; i++) {
        tone[i] = sin(2 * pi * 441 * i / rate);
        alternating[i] =
            ((i ~/ rate).isEven ? 1 : .1) * sin(2 * pi * 150 * i / rate);
      }
      for (final pcm in [tone, song((t) => t % 20 < 1 ? .5 : 0), alternating]) {
        expect(buildTrackProfile(measureTrackChunk(pcm)), (
          period: null,
          intro: null,
          outro: null,
        ));
      }
    },
  );

  test('a measured local grid outranks the global period', () {
    const edge = (
      trim: Duration.zero,
      power: .1,
      hot: false,
      fading: false,
      key: null,
      beat: (period: Duration(milliseconds: 500), anchor: Duration.zero),
    );
    final plan = planAutoMix(
      outgoingDuration: const Duration(minutes: 3),
      incomingDuration: const Duration(minutes: 3),
      speed: 1,
      tail: edge,
      head: edge,
      outgoingProfile: (period: .7, intro: null, outro: null),
    );
    expect(plan.overlap, const Duration(seconds: 24));
    expect(plan.syncPeriod, edge.beat.period);
  });

  test(
    'whole-track tempo suggests length, never phase, seek or playback rate',
    () {
      const profile = (period: .5, intro: null, outro: null);
      AutoMixPlan plan({double? intro, Duration? lyric}) => planAutoMix(
        outgoingDuration: const Duration(minutes: 3),
        incomingDuration: const Duration(minutes: 3),
        speed: 1,
        incomingProfile: (period: .5, intro: intro, outro: null),
        outgoingProfile: profile,
        intro: lyric,
      );
      final result = plan();
      expect(result.overlap, const Duration(seconds: 8));
      expect(result.rate, 1);
      expect(result.seek, Duration.zero);
      expect(result.syncPeriod, isNull);
      expect(plan(intro: 4).overlap, const Duration(seconds: 4));
      expect(
        plan(intro: 3, lyric: const Duration(seconds: 6)).overlap,
        const Duration(seconds: 6),
      );
    },
  );
}
