import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_line.dart';
import 'package:he_music_flutter/features/player/domain/song_map.dart';

void main() {
  const length = Duration(seconds: 40);

  test('plain LRC does not fill instrumental gaps and honors lyric offset', () {
    const lyrics = LyricDocument(
      offset: 1000,
      lines: [
        LyricLine(
          start: Duration(seconds: 5),
          end: Duration(seconds: 18),
          text: 'First line',
        ),
        LyricLine(start: Duration(seconds: 18), text: 'Second line'),
        LyricLine(start: Duration(seconds: 45), text: 'Outside track'),
      ],
    );
    final terrain = buildSongMapTerrain(length, lyrics: lyrics);
    expect(terrain.mode, SongMapMode.lyrics);
    expect(terrain.sections.map((section) => section.kind), [
      SongMapKind.intro,
      SongMapKind.verse,
      SongMapKind.interlude,
      SongMapKind.verse,
      SongMapKind.outro,
    ]);
    expect(terrain.sections.first.end, 4000);
    expect(terrain.sectionAt(4000)?.firstLine, 'First line');
    expect(terrain.sectionAt(11_000)?.kind, SongMapKind.interlude);
    expect(terrain.sectionAt(40_000)?.kind, SongMapKind.outro);
    expect(terrain.knots.first.x, 0);
    expect(terrain.knots.last.x, 1);
  });

  test('word-timed line keeps its actual end', () {
    const lyrics = LyricDocument(
      lines: [
        LyricLine(
          start: Duration(seconds: 2),
          text: 'Hold',
          tokens: [
            LyricToken(
              text: 'Hold',
              startOffset: Duration.zero,
              duration: Duration(seconds: 9),
            ),
          ],
        ),
      ],
    );
    final terrain = buildSongMapTerrain(length, lyrics: lyrics);
    expect(terrain.sectionAt(10_999)?.firstLine, 'Hold');
    expect(terrain.sectionAt(11_000)?.kind, SongMapKind.outro);
  });

  test('repetition only labels chorus when local energy confirms it', () {
    const lyrics = LyricDocument(
      lines: [
        LyricLine(start: Duration(seconds: 4), text: 'Sing together'),
        LyricLine(start: Duration(seconds: 7), text: 'Bright forever'),
        LyricLine(start: Duration(seconds: 20), text: 'Sing together'),
        LyricLine(start: Duration(seconds: 23), text: 'Bright forever'),
      ],
    );
    final energy = List.generate(40, (i) => i >= 4 && i < 10 ? 1.0 : 0.0);
    final online = buildSongMapTerrain(length, lyrics: lyrics, energy: energy);
    expect(online.mode, SongMapMode.full);
    expect(online.sectionAt(5000)?.kind, SongMapKind.lift);
    expect(online.sectionAt(5000)?.showLabel, isFalse);

    final local = buildSongMapTerrain(
      length,
      lyrics: lyrics,
      energy: energy,
      confirmChorusWithEnergy: true,
    );
    expect(local.sectionAt(5000)?.kind, SongMapKind.chorus);
    expect(local.sectionAt(21000)?.kind, SongMapKind.lift);
  });

  test('missing data, radio, unsupported duration and waveform-only', () {
    expect(buildSongMapTerrain(length).mode, SongMapMode.flat);
    expect(
      buildSongMapTerrain(Duration.zero, energy: [1]).mode,
      SongMapMode.flat,
    );
    expect(
      buildSongMapTerrain(const Duration(minutes: 31), energy: [1]).mode,
      SongMapMode.flat,
    );
    expect(
      buildSongMapTerrain(length, radio: true, energy: [1]).mode,
      SongMapMode.flat,
    );
    final waveform = buildSongMapTerrain(length, energy: [0, 0.1, 1, 0.1, 0]);
    expect(waveform.mode, SongMapMode.waveform);
    expect(waveform.sections, isEmpty);
    expect(waveform.knots[2].height, greaterThan(waveform.knots.first.height));
  });
}
