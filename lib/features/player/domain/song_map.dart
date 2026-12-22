import 'dart:math' as math;

import '../../lyrics/domain/entities/lyric_document.dart';

const songMapMaximumDuration = Duration(minutes: 30);

enum SongMapKind { intro, verse, lift, chorus, interlude, outro }

enum SongMapMode { flat, lyrics, waveform, full }

typedef SongMapSection = ({
  int start,
  int end,
  SongMapKind kind,
  String? firstLine,
  bool showLabel,
});

typedef _LyricSpan = ({int start, int end, String text});
typedef SongMapKnot = ({double x, double height});

class SongMapTerrain {
  const SongMapTerrain._(this.mode, this.sections, this.knots);

  final SongMapMode mode;
  final List<SongMapSection> sections;
  final List<SongMapKnot> knots;

  SongMapSection? sectionAt(int milliseconds) {
    for (final section in sections) {
      if (milliseconds < section.end) return section;
    }
    return sections.lastOrNull;
  }
}

SongMapTerrain buildSongMapTerrain(
  Duration duration, {
  LyricDocument? lyrics,
  List<double> energy = const [],
  bool radio = false,
  bool confirmChorusWithEnergy = false,
}) {
  if (radio || duration <= Duration.zero || duration > songMapMaximumDuration) {
    return _flatTerrain;
  }
  final total = duration.inMilliseconds;
  if (total == 0) return _flatTerrain;
  final spans = _lyricSpans(lyrics, total);
  final power = _normalize(energy);
  if (spans.isEmpty) {
    if (power.isEmpty) return _flatTerrain;
    return SongMapTerrain._(SongMapMode.waveform, const [], [
      for (var i = 0; i <= power.length; i++)
        (
          x: i / power.length,
          height: 0.12 + 0.68 * power[math.min(i, power.length - 1)],
        ),
    ]);
  }

  final paragraphs = _paragraphs(spans);
  final repeats = _repeatedParagraphs(paragraphs);
  final peaks = confirmChorusWithEnergy
      ? _energyPeaks(power, total)
      : const <(int, int)>[];
  final sections = <SongMapSection>[];
  final densities = <double?>[];
  void add(
    int start,
    int end,
    SongMapKind kind, {
    String? firstLine,
    double? density,
    bool showLabel = true,
  }) {
    if (end <= start) return;
    sections.add((
      start: start,
      end: end,
      kind: kind,
      firstLine: firstLine,
      showLabel: showLabel,
    ));
    densities.add(density);
  }

  if (spans.first.start >= 900) add(0, spans.first.start, SongMapKind.intro);
  for (var i = 0; i < paragraphs.length; i++) {
    final paragraph = paragraphs[i];
    final last = i == paragraphs.length - 1;
    final start = sections.lastOrNull?.end ?? 0;
    final boundary = last ? total : paragraphs[i + 1].first.start;
    final sungEnd = paragraph.last.end.clamp(start, boundary);
    final splitGap =
        boundary - sungEnd >= (last ? 2800 : 4200) && sungEnd > start;
    final sungStart = paragraph.first.start;
    final sungLength = math.max(1, sungEnd - sungStart);
    final density =
        paragraph.fold<int>(0, (sum, line) => sum + line.text.runes.length) /
        math.max(1, sungLength / 1000);
    final repeated = repeats.contains(i);
    final chorus =
        repeated &&
        peaks.any(
          (peak) =>
              math.min(sungEnd, peak.$2) - math.max(sungStart, peak.$1) >=
              math.max(1200, sungLength * 0.3),
        );
    final punctuation = paragraph.fold<int>(
      0,
      (sum, line) => sum + _emphasis.allMatches(line.text).length,
    );
    final wordCount = paragraph.fold<int>(
      0,
      (sum, line) => sum + _words.allMatches(line.text).length,
    );
    final lifted =
        sungLength > 3500 &&
        wordCount > 3 &&
        (punctuation >= 2 || wordCount / (sungLength / 1000) > 2.5);
    final kind = chorus
        ? SongMapKind.chorus
        : repeated || lifted
        ? SongMapKind.lift
        : last && paragraphs.length >= 3 && !splitGap
        ? SongMapKind.outro
        : SongMapKind.verse;
    add(
      start,
      splitGap ? sungEnd : boundary,
      kind,
      firstLine: paragraph.first.text,
      density: density,
      showLabel: !repeated || chorus,
    );
    if (splitGap) {
      add(sungEnd, boundary, last ? SongMapKind.outro : SongMapKind.interlude);
    }
  }
  final sung = densities.whereType<double>();
  final mean =
      sung.fold<double>(0, (sum, density) => sum + density) /
      math.max(1, sung.length);
  final knots = <SongMapKnot>[];
  for (var i = 0; i < sections.length; i++) {
    final section = sections[i];
    final (left, center, right) = _levels[section.kind]!;
    final start = section.start / total;
    final end = section.end / total;
    final densityRelief = mean == 0
        ? 0
        : ((densities[i] ?? mean) / mean - 1).clamp(-1, 1) * 0.1;
    final relief =
        (center * (1 + densityRelief) + 0.07 * _meanPower(power, start, end))
            .clamp(0.0, 1.0);
    knots.add((
      x: start,
      height: i == 0 ? left : (_levels[sections[i - 1].kind]!.$3 + left) / 2,
    ));
    knots.add((x: (start + end) / 2, height: relief));
    if (i == sections.length - 1) knots.add((x: end, height: right));
  }
  return SongMapTerrain._(
    power.isEmpty ? SongMapMode.lyrics : SongMapMode.full,
    sections,
    knots,
  );
}

const _flatTerrain = SongMapTerrain._(SongMapMode.flat, [], [
  (x: 0.0, height: 0.0),
  (x: 1.0, height: 0.0),
]);
const _levels = {
  SongMapKind.intro: (0.12, 0.19, 0.25),
  SongMapKind.verse: (0.30, 0.48, 0.30),
  SongMapKind.lift: (0.37, 0.64, 0.37),
  SongMapKind.chorus: (0.54, 0.96, 0.54),
  SongMapKind.interlude: (0.21, 0.06, 0.21),
  SongMapKind.outro: (0.36, 0.24, 0.08),
};
final _emphasis = RegExp(r'[!?！？…]');
final _words = RegExp(r'[\p{L}\p{N}]+', unicode: true);
final _nonWord = RegExp(r'[^\p{L}\p{N}]', unicode: true);

List<_LyricSpan> _lyricSpans(LyricDocument? document, int total) {
  if (document == null) return [];
  final lines =
      document.lines.where((line) => line.text.trim().isNotEmpty).toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  final result = <_LyricSpan>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final text = line.text.trim();
    final start = line.start.inMilliseconds - document.offset;
    final guessed = math.min(5500, 1800 + text.runes.length * 120);
    final tokenEnd = line.tokens.fold<Duration>(
      Duration.zero,
      (end, token) => token.endOffset > end ? token.endOffset : end,
    );
    final timedEnd = tokenEnd > Duration.zero ? line.start + tokenEnd : null;
    final ends = [if (line.end != null) line.end!, ?timedEnd];
    final declaredEnd = ends.isEmpty
        ? start + guessed
        : ends.reduce((a, b) => a > b ? a : b).inMilliseconds - document.offset;
    // Plain LRC's end is usually synthesized from the next timestamp. Do not
    // turn a long instrumental gap into a single sustained lyric line.
    final end = line.hasWordTiming
        ? declaredEnd
        : math.min(declaredEnd, start + guessed);
    final next = i + 1 < lines.length
        ? lines[i + 1].start.inMilliseconds - document.offset
        : total;
    final clippedEnd = math.min(total, math.min(end, next));
    if (clippedEnd <= math.max(0, start)) continue;
    result.add((start: math.max(0, start), end: clippedEnd, text: text));
  }
  return result;
}

List<List<_LyricSpan>> _paragraphs(List<_LyricSpan> spans) {
  final gaps = [
    for (var i = 1; i < spans.length; i++)
      if (spans[i].start > spans[i - 1].end) spans[i].start - spans[i - 1].end,
  ]..sort();
  final median = gaps.isEmpty
      ? 500
      : (gaps[(gaps.length - 1) ~/ 2] + gaps[gaps.length ~/ 2]) / 2;
  final threshold = (median * 2.5).clamp(1250, 3500);
  final result = <List<_LyricSpan>>[];
  void split(List<_LyricSpan> block) {
    if (block.length <= 1 ||
        (block.length <= 6 && block.last.end - block.first.start <= 18000)) {
      result.add(block);
      return;
    }
    // Prefer the biggest nearby gap; a tie goes to the middle.
    var cut = block.length ~/ 2;
    for (var i = 1; i < block.length; i++) {
      final gap = block[i].start - block[i - 1].end;
      final best = block[cut].start - block[cut - 1].end;
      if (gap > best) cut = i;
    }
    split(block.sublist(0, cut));
    split(block.sublist(cut));
  }

  var start = 0;
  for (var i = 1; i < spans.length; i++) {
    if (spans[i].start - spans[i - 1].end >= threshold) {
      split(spans.sublist(start, i));
      start = i;
    }
  }
  split(spans.sublist(start));
  return result;
}

Set<int> _repeatedParagraphs(List<List<_LyricSpan>> paragraphs) {
  final firstByText = <String, int>{};
  final repeated = <int>{};
  for (var i = 0; i < paragraphs.length; i++) {
    final lines = paragraphs[i];
    final parts = lines
        .map((line) => line.text.toLowerCase().replaceAll(_nonWord, ''))
        .toList();
    if (parts.toSet().length < 2 ||
        parts.any((part) => part.runes.length < 3)) {
      continue;
    }
    final first = firstByText.putIfAbsent(parts.join(':'), () => i);
    if (first != i && lines.first.start - paragraphs[first].last.end >= 6000) {
      repeated.addAll([first, i]);
    }
  }
  return repeated;
}

List<double> _normalize(List<double> energy) {
  if (energy.isEmpty) return const [];
  final values = energy
      .map((value) => value.isFinite ? math.sqrt(math.max(0, value)) : 0.0)
      .toList();
  final sorted = values.toList()..sort();
  final floor = sorted[(sorted.length * 0.1).floor()];
  final peak = sorted[((sorted.length - 1) * 0.95).ceil()];
  if (peak <= floor) return List.filled(values.length, 0);
  return values
      .map((value) => ((value - floor) / (peak - floor)).clamp(0.0, 1.0))
      .toList();
}

List<(int, int)> _energyPeaks(List<double> power, int duration) {
  final peaks = <(int, int)>[];
  if (power.isEmpty) return peaks;
  final window = duration / power.length;
  int? start;
  for (var i = 0; i <= power.length; i++) {
    if (i < power.length && power[i] >= 0.72) {
      start ??= i;
    } else if (start != null) {
      if (i - start >= 2 && (i - start) * window >= 1200) {
        peaks.add(((start * window).round(), (i * window).round()));
      }
      start = null;
    }
  }
  return peaks;
}

double _meanPower(List<double> power, double start, double end) {
  if (power.isEmpty) return 0;
  final from = (start * (power.length - 1)).floor();
  final to = (end * (power.length - 1)).ceil();
  return power.sublist(from, to + 1).reduce((a, b) => a + b) / (to - from + 1);
}
