import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import 'auto_mix_profile.dart';

typedef _FileVersion = (Uri, Duration, int, DateTime, DateTime);
typedef _PcmWindow = ({
  int rate,
  Float32List samples,
  int startBin,
  int endBin,
  int durationMs,
  int binCount,
});

class SongMapEnergyReader {
  final _cache = <_FileVersion, List<double>>{};

  SongMapEnergyRead start() => SongMapEnergyRead._(_cache);
}

class SongMapEnergyRead {
  SongMapEnergyRead._(this._cache);

  final Map<_FileVersion, List<double>> _cache;
  MixPcmRead? _active;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    final active = _active;
    if (active != null) unawaited(active.cancel());
  }

  /// Analyze PCM in short windows, keeping only the mean power of each bin.
  Future<List<double>> read(Uri uri, Duration duration) async {
    final total = duration.inMilliseconds;
    if (!uri.isScheme('file') || total <= 0 || total > 30 * 60 * 1000) {
      return const [];
    }
    try {
      final file = File.fromUri(uri);
      final stat = await file.stat();
      if (_cancelled || stat.type != FileSystemEntityType.file) return const [];
      final key = (uri, duration, stat.size, stat.modified, stat.changed);
      final cached = _cache.remove(key);
      if (cached != null) {
        _cache[key] = cached;
        return cached;
      }

      final count = (total / 500).ceil().clamp(1, 480);
      final perRead = math.max(1, 20000 * count ~/ total);
      int boundary(int bin) => (total * bin / count).round();
      final energy = <double>[];
      for (var from = 0; from < count && !_cancelled; from += perRead) {
        final to = math.min(from + perRead, count);
        final reader = _active = MixPcmRead();
        final start = boundary(from);
        final end = boundary(to);
        final pcm = await reader.read(
          uri,
          Duration(milliseconds: start),
          Duration(milliseconds: end),
        );
        _active = null;
        if (_cancelled || pcm == null) return const [];
        final (rate, samples) = pcm;
        if (rate <= 0 ||
            samples.isEmpty ||
            samples.length < (end - start - 1000) * rate / 1000) {
          return const [];
        }
        energy.addAll(
          await compute(_meanPower, (
            rate: rate,
            samples: samples,
            startBin: from,
            endBin: to,
            durationMs: total,
            binCount: count,
          )),
        );
      }

      final after = await file.stat();
      if (_cancelled ||
          (uri, duration, after.size, after.modified, after.changed) != key) {
        return const [];
      }
      final result = List<double>.unmodifiable(energy);
      _cache[key] = result;
      if (_cache.length > 24) _cache.remove(_cache.keys.first);
      return result;
    } catch (_) {
      // Unreadable formats/files and unsupported playback backends keep lyrics terrain.
      return const [];
    } finally {
      _active = null;
    }
  }
}

List<double> _meanPower(_PcmWindow window) {
  final (:rate, :samples, :startBin, :endBin, :durationMs, :binCount) = window;
  int edge(int bin) => (durationMs * bin / binCount).round();
  final origin = edge(startBin);
  int sampleAt(int bin) =>
      ((edge(bin) - origin) * rate / 1000).round().clamp(0, samples.length);
  return [
    for (var bin = startBin; bin < endBin; bin++)
      _binPower(samples, sampleAt(bin), sampleAt(bin + 1)),
  ];
}

double _binPower(Float32List samples, int start, int end) {
  var sum = 0.0;
  for (var i = start; i < end; i++) {
    sum += samples[i] * samples[i];
  }
  return sum / math.max(1, end - start);
}
