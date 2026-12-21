import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/auto_mix_analysis.dart';
import 'package:he_music_flutter/core/audio/auto_mix_plan.dart';
import 'package:he_music_flutter/core/audio/auto_mix_profile.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_line.dart';
import 'package:just_audio/just_audio.dart';

void main() {
  const duration = Duration(minutes: 3);
  AutoMixPlan plan({
    double speed = 1,
    Duration? intro,
    Duration? outro,
    BeatGrid? beats,
  }) => planAutoMix(
    outgoingDuration: duration,
    incomingDuration: duration,
    speed: speed,
    intro: intro,
    outro: outro,
    beats: beats,
  );

  const pulse = (period: Duration(milliseconds: 500), anchor: Duration.zero);
  const silence = Duration(milliseconds: 300);
  MixProfile edge({
    BeatGrid? grid = pulse,
    bool hot = false,
    bool fading = false,
    Duration trim = Duration.zero,
  }) =>
      (trim: trim, power: .1, hot: hot, fading: fading, beat: grid, key: null);

  AutoMixPlan pickup({
    BeatGrid? outgoing = pulse,
    int period = 500,
    int anchor = 2500,
    bool hot = false,
    bool fading = true,
    Duration? intro,
    Duration? outro,
  }) => planAutoMix(
    outgoingDuration: duration,
    incomingDuration: duration,
    speed: 1,
    intro: intro,
    outro: outro,
    beats: outgoing,
    head: edge(
      trim: silence,
      hot: hot,
      fading: fading,
      grid: (
        period: Duration(milliseconds: period),
        anchor: Duration(milliseconds: anchor),
      ),
    ),
  );

  test('only a weak, off-beat pickup can advance less than one beat', () {
    final transition = pickup();
    expect(transition.seek, const Duration(milliseconds: 500));
    expect(transition.syncPeriod, pulse.period);
    expect(transition.rate, 1);
    expect(transition.overlap.inMilliseconds % 500, 0);
    expect(pickup(hot: true).seek, silence);
    expect(pickup(fading: false).seek, silence);
    expect(pickup(outgoing: null).seek, silence);
    expect(pickup(period: 640).syncPeriod, isNull);
    expect(pickup(period: 640).seek, silence);
    expect(pickup(anchor: 2340).seek, silence);
    expect(pickup(anchor: 2280).seek, silence);
    expect(pickup(anchor: 2300).seek, silence);
  });

  test(
    'pickup cannot consume the vocal boundary or enable a short beat cut',
    () {
      const intro = Duration(milliseconds: 2350);
      final bounded = pickup(intro: intro);
      expect(bounded.seek, silence);
      expect(bounded.seek + bounded.overlap, lessThanOrEqualTo(intro));
      final short = pickup(intro: Duration.zero, outro: Duration.zero);
      expect(short.seek, silence);
      expect(short.overlap, minimumMixOverlap);
      expect(short.syncPeriod, isNull);
      expect(short.curve, MixCurve.blend);
    },
  );

  test(
    'a slower incoming deck can lose lock without exceeding available media',
    () {
      const limit = Duration(milliseconds: 2450);
      for (final lyrics in [false, true]) {
        final transition = planAutoMix(
          outgoingDuration: duration,
          incomingDuration: lyrics ? duration : limit,
          speed: 1,
          intro: lyrics ? limit : null,
          beats: pulse,
          head: edge(
            trim: silence,
            fading: true,
            grid: (
              period: const Duration(milliseconds: 480),
              anchor: const Duration(milliseconds: 2420),
            ),
          ),
        );
        expect(transition.rate, closeTo(.96, 1e-9));
        expect(transition.seek, silence);
        expect(transition.seek + transition.overlap, lessThanOrEqualTo(limit));
      }
    },
  );

  test('a fading tail alone cannot suppress a strong incoming attack', () {
    for (final head in [null, edge(), edge(fading: true, hot: true)]) {
      final transition = planAutoMix(
        outgoingDuration: duration,
        incomingDuration: duration,
        speed: 1,
        tail: edge(fading: true),
        head: head,
      );
      expect(transition.curve, MixCurve.bassSwap);
    }
    final withoutGrid = planAutoMix(
      outgoingDuration: duration,
      incomingDuration: duration,
      speed: 1,
      tail: edge(grid: null, fading: true),
      head: edge(grid: null, fading: true, hot: true),
    );
    expect(withoutGrid.curve, MixCurve.bassSwap);
    expect(withoutGrid.overlap, const Duration(seconds: 5));
  });

  test('equal tempo still needs phase validation at the actual cue', () {
    final transition = pickup();
    final period = transition.syncPeriod!;
    final remaining = transition.overlap - const Duration(milliseconds: 200);
    expect(
      mixPhaseAligned(transition, period, remaining, transition.seek),
      isFalse,
    );
    expect(
      mixPhaseAligned(
        transition,
        period,
        remaining,
        transition.seek + const Duration(milliseconds: 200),
      ),
      isTrue,
    );
    expect(
      mixPhaseAligned(transition, period, remaining - period, transition.seek),
      isFalse,
    );
  });

  test('rate follows incoming media time in both directions', () {
    for (final ms in [480, 520]) {
      final transition = pickup(period: ms, anchor: 300 + ms * 4 + 200);
      expect(transition.rate, closeTo(ms / 500, 1e-9));
      expect(transition.seek, const Duration(milliseconds: 500));
      expect(transition.overlap.inMilliseconds % 500, 0);
    }
  });

  test(
    'bass handoff holds equal gains; a fading tail rides a quadratic curve',
    () {
      final swap = pickup().curve;
      expect(swap, MixCurve.bassSwap);
      expect(swap.position(.1875), .25);
      for (final t in [.375, .45, .5, .55, .625]) {
        expect(swap.position(t), .5);
      }
      expect(swap.position(.8125), .75);
      final tail = planAutoMix(
        outgoingDuration: duration,
        incomingDuration: duration,
        speed: 1,
        tail: edge(fading: true),
        head: edge(fading: true),
      );
      expect(tail.curve, MixCurve.naturalTail);
      expect(tail.curve.position(.5), .25);
      expect(plan().curve.position(.4), .4);
      for (final curve in MixCurve.values) {
        expect(curve.position(0), 0);
        expect(curve.position(1), 1);
      }
    },
  );

  test('one instrumental window can cover the entire transition', () {
    expect(
      plan(
        intro: const Duration(seconds: 2),
        outro: const Duration(seconds: 3),
      ).overlap,
      const Duration(seconds: 3),
    );
    expect(
      plan(outro: const Duration(seconds: 3)).overlap,
      const Duration(seconds: 3),
    );
    expect(plan(intro: duration).overlap, const Duration(seconds: 5));
    expect(plan().overlap, const Duration(seconds: 5));
    expect(plan(speed: .5).overlap, const Duration(milliseconds: 2500));
    expect(
      plan(outro: Duration.zero, intro: Duration.zero).overlap,
      const Duration(milliseconds: 800),
    );
  });

  test(
    'quarter-track and actual available incoming audio constrain the fade',
    () {
      for (final incoming in [true, false]) {
        const short = Duration(seconds: 10);
        final result = planAutoMix(
          outgoingDuration: incoming ? duration : short,
          incomingDuration: incoming ? short : duration,
          speed: 1,
        );
        expect(
          result.overlap,
          incoming
              ? const Duration(seconds: 5)
              : const Duration(milliseconds: 2500),
        );
      }
    },
  );

  test(
    '32 beats shorten to phrases, bars and beats within the longer window',
    () {
      const grid = (period: Duration(milliseconds: 500), anchor: Duration.zero);
      expect(plan(beats: grid).overlap, const Duration(seconds: 16));
      const slow = (
        period: Duration(microseconds: 781250),
        anchor: Duration(seconds: 155),
      );
      expect(plan(beats: slow).overlap, const Duration(seconds: 25));
      final shifted = plan(beats: (period: slow.period, anchor: Duration.zero));
      expect(shifted.overlap, const Duration(microseconds: 24531250));
      expect(
        (duration - shifted.overlap).inMicroseconds %
            slow.period.inMicroseconds,
        0,
      );
      expect(
        plan(beats: slow, speed: .5).overlap,
        const Duration(milliseconds: 12500),
      );
      expect(
        plan(
          beats: grid,
          intro: const Duration(seconds: 2),
          outro: const Duration(seconds: 15),
        ).overlap,
        const Duration(seconds: 8),
      );
      expect(
        plan(beats: grid, intro: const Duration(seconds: 6)).overlap,
        const Duration(seconds: 6),
      );
      expect(
        plan(beats: grid, intro: const Duration(milliseconds: 1500)).overlap,
        const Duration(milliseconds: 1500),
      );
      expect(
        plan(
          beats: (period: const Duration(seconds: 1), anchor: Duration.zero),
        ).overlap,
        const Duration(seconds: 16),
      );
    },
  );

  test('token boundaries and lyric correction exclude credits', () {
    const lyrics = LyricDocument(
      offset: 500,
      lines: [
        LyricLine(start: Duration.zero, text: '作词：作者'),
        LyricLine(start: Duration(seconds: 5), text: 'Verse'),
        LyricLine(
          start: Duration(seconds: 170),
          text: 'End',
          tokens: [
            LyricToken(
              text: 'End',
              startOffset: Duration(seconds: 1),
              duration: Duration(seconds: 2),
            ),
          ],
        ),
        LyricLine(start: Duration(seconds: 179), text: '混音：作者'),
      ],
    );
    expect(analyzeVocals(lyrics, duration), (
      intro: const Duration(milliseconds: 4500),
      outro: const Duration(milliseconds: 7500),
    ));
  });

  test('plain lyrics use recent spacing and reject missing timestamps', () {
    const lyrics = LyricDocument(
      lines: [
        LyricLine(start: Duration(seconds: 170), text: 'Verse'),
        LyricLine(start: Duration(seconds: 174), text: 'End'),
      ],
    );
    expect(analyzeVocals(lyrics, duration)?.outro, const Duration(seconds: 2));
    expect(analyzeVocals(const LyricDocument.empty(), duration), isNull);
  });

  test(
    'only stable, recent bass attacks enable phase-aligned bass handoff',
    () {
      final tracker = AutoMixBeatTracker();
      for (var ms = 0; ms <= 3100; ms += 50) {
        final data = Int8List(1024);
        if (ms % 500 == 100) data[4] = 70;
        final position = Duration(milliseconds: ms);
        tracker.add(
          position,
          VisualizerFftCapture(samplingRate: 44100, data: data),
        );
        if (ms < 2600) expect(tracker.gridAt(position), isNull);
      }
      final beats = tracker.gridAt(const Duration(milliseconds: 3200));
      expect(beats?.period, const Duration(milliseconds: 500));
      final transition = plan(beats: beats);
      expect(transition.curve, MixCurve.bassSwap);
      expect(
        (duration - transition.overlap - beats!.anchor).inMilliseconds % 500,
        0,
      );
      expect(tracker.gridAt(const Duration(seconds: 5)), isNull);
    },
  );
}
