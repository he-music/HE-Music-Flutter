import 'dart:math';

import 'package:just_audio/just_audio.dart';

import '../../features/lyrics/domain/entities/lyric_document.dart';

/// Media-time boundaries. A missing boundary is distinct from zero clearance.
typedef VocalMargins = ({Duration intro, Duration outro});
typedef BeatGrid = ({Duration period, Duration anchor});

final _vocalText = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _credit = RegExp(
  r'^(?:作词|作曲|编曲|词|曲|制作人|混音|录音|母带|演唱|出品|监制|和声|lyrics|composer|arranger|producer)\s*[:：]|^(?:纯音乐|此歌曲为没有填词的纯音乐|instrumental)$',
  caseSensitive: false,
);

VocalMargins? analyzeVocals(LyricDocument document, Duration duration) {
  final offset = Duration(milliseconds: document.offset);
  final lines = document.lines.where((line) {
    final text = line.text.trim();
    return text.contains(_vocalText) &&
        !_credit.hasMatch(text) &&
        line.start - offset < duration;
  }).toList();
  if (lines.length < 2 || lines.last.start <= lines.first.start) return null;
  final first = lines.first;
  final last = lines.last;
  final start =
      first.start + (first.tokens.firstOrNull?.startOffset ?? Duration.zero);
  var end = last.end;
  if (last.tokens.isNotEmpty) end = last.start + last.tokens.last.endOffset;
  if (end == null || end <= last.start) {
    // Plain LRC has no final end marker. Estimate from nearby line spacing.
    final gaps = <int>[];
    for (var i = lines.length - 1; i > 0 && gaps.length < 5; i--) {
      final gap = (lines[i].start - lines[i - 1].start).inMilliseconds;
      if (gap >= 800 && gap <= 10000) gaps.add(gap);
    }
    gaps.sort();
    end =
        last.start +
        Duration(
          milliseconds: gaps.isEmpty
              ? 3500
              : gaps[gaps.length ~/ 2].clamp(1800, 5500),
        );
  }
  if (end <= offset || end <= start) return null;
  return (
    intro: start > offset ? start - offset : Duration.zero,
    outro: duration > end - offset ? duration - end + offset : Duration.zero,
  );
}

/// Track repeated low-frequency attacks in media time. Never infer tempo from
/// lyric spacing, a single spectrum, or the visualizer frame rate.
class AutoMixBeatTracker {
  final _hits = <int>[];
  double _average = 0;
  double _previous = 0;
  int? _lastFrame;
  BeatGrid? _grid;

  BeatGrid? gridAt(Duration position) {
    final grid = _grid;
    if (grid == null ||
        position < grid.anchor ||
        position - grid.anchor > grid.period * 2) {
      return null;
    }
    return grid;
  }

  void add(Duration position, VisualizerFftCapture frame) {
    final hz = frame.samplingRate > 384000
        ? frame.samplingRate / 1000
        : frame.samplingRate;
    if (hz < 8000 || frame.data.length < 4 || frame.data.length.isOdd) return;
    final bins = (180 * frame.data.length / hz).floor();
    if (bins == 0) return;
    var energy = 0.0;
    for (var i = 1; i <= bins; i++) {
      energy += frame.getMagnitude(i);
    }
    final now = position.inMilliseconds;
    final last = _lastFrame;
    if (last != null && (now < last || now - last > 250)) {
      _hits.clear();
      _grid = null;
      _average = _previous = 0;
    }
    _lastFrame = now;
    final attack =
        energy > max(5, _average * 1.65) && energy > _previous * 1.35;
    _average += (energy - _average) * .12;
    _previous = energy;
    if (!attack || (_hits.isNotEmpty && now - _hits.last < 270)) return;
    _hits.add(now);
    if (_hits.length > 8) _hits.removeAt(0);
    if (_hits.length < 6) return;
    final period = (now - _hits.first) / (_hits.length - 1);
    _grid = null;
    if (period < 300 || period > 1000) return;
    for (var i = 1; i < _hits.length; i++) {
      if ((_hits[i] - _hits.first - i * period).abs() > 55) return;
    }
    _grid = (
      period: Duration(microseconds: (period * 1000).round()),
      anchor: position,
    );
  }
}
