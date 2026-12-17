import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/auto_mix_analysis.dart';
import 'package:he_music_flutter/core/audio/auto_mix_plan.dart';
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
      expect(transition.cutBass, isTrue);
      expect(
        (duration - transition.overlap - beats!.anchor).inMilliseconds % 500,
        0,
      );
      expect(tracker.gridAt(const Duration(seconds: 5)), isNull);
    },
  );
}
