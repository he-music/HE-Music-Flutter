import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:fftea/fftea.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import 'auto_mix_analysis.dart';

typedef MixKey = ({int tonic, bool minor});
typedef MixSamples = ({
  Float32List samples,
  int rate,
  Duration origin,
  bool tail,
});
typedef MixProfile = ({
  Duration trim,
  double power,
  bool hot,
  bool fading,
  BeatGrid? beat,
  MixKey? key,
});

typedef _EdgeKey = (Uri, Duration, bool, int, int);

class _EdgeRead {
  static int next = 0;
  final id = ++next;
  int readers = 0;
  late final Future<MixProfile?> result;
}

class MixProfileCache {
  final _edges = <_EdgeKey, MixProfile>{};
  final _pending = <_EdgeKey, _EdgeRead>{};
  static const channel = MethodChannel('com.ryanheise.just_audio.methods');

  Future<MixProfile?> read(
    AudioPlayer player,
    Duration duration,
    bool tail,
    int session,
    int permission, {
    Future<void>? cancelled,
  }) async {
    final source = player.analysisResource;
    if (source == null) return null;
    final key = (source.uri, duration, tail, session, permission);
    final hit = _edges.remove(key);
    if (hit != null) return _edges[key] = hit;
    final job = _pending.putIfAbsent(key, () {
      final entry = _EdgeRead();
      entry.result = _analyze(key, entry, source).whenComplete(() {
        if (identical(_pending[key], entry)) _pending.remove(key);
      });
      return entry;
    });
    job.readers++;
    final detached = Completer<MixProfile?>();
    void release() {
      if (detached.isCompleted) return;
      detached.complete(null);
      if (--job.readers == 0 && identical(_pending[key], job)) {
        _pending.remove(key);
        unawaited(_cancel(job.id));
      }
    }

    final sub = player.sequenceStateStream.listen((_) {
      if (player.analysisResource?.uri != source.uri) release();
    }, onDone: release);
    try {
      return await Future.any([
        job.result,
        detached.future,
        if (cancelled != null) cancelled.then<MixProfile?>((_) => null),
      ]);
    } finally {
      release();
      await sub.cancel();
    }
  }

  Future<void> _cancel(int id) async {
    try {
      await channel.invokeMethod<void>('cancelMixEdge', {'id': id});
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  Future<MixProfile?> _analyze(
    _EdgeKey key,
    _EdgeRead job,
    AudioAnalysisResource source,
  ) async {
    final (_, duration, tail, _, _) = key;
    const window = Duration(seconds: 21);
    final origin = tail && duration > window
        ? duration - window
        : Duration.zero;
    try {
      final completed = await source.cachedFile;
      if (job.readers == 0) return null;
      final response = await channel.invokeListMethod<Object?>('readMixEdge', {
        'id': job.id,
        'uri': (completed?.uri ?? source.uri).toString(),
        'headers': source.headers ?? <String, String>{},
        'startUs': origin.inMicroseconds,
        'endUs': (tail || duration < window ? duration : window).inMicroseconds,
      });
      if (response case [int rate, Float32List samples]) {
        if (job.readers == 0) return null;
        final edge = await compute(measureMixSamples, (
          rate: rate,
          samples: samples,
          tail: tail,
          origin: origin,
        ));
        if (edge != null && job.readers != 0) {
          _edges[key] = edge;
          if (_edges.length > 128) _edges.remove(_edges.keys.first);
          return edge;
        }
      }
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
    return null;
  }
}

// Energy and musical features use the same audible origin. Never retain PCM.
MixProfile? measureMixSamples(MixSamples input) {
  final samples = input.samples;
  final rate = input.rate;
  final block = (rate / 20).round();
  if (block <= 0 || samples.length < block) return null;
  double energy(int i) {
    final start = input.tail ? samples.length - (i + 1) * block : i * block;
    double sum = 0;
    for (var j = start; j < start + block; j++) {
      sum += samples[j] * samples[j];
    }
    return sum / block;
  }

  final powers = List.generate(min(180, samples.length ~/ block), energy);
  final active = powers.indexWhere((v) => v > 0.00000316227766);
  if (active < 0 || active >= 100) return null;
  final skipped = active >= 4 ? active - 1 : 0;
  final audible = powers.skip(skipped).take(80).toList();
  double mean(Iterable<double> levels) =>
      levels.reduce((a, b) => a + b) / levels.length;
  final start = input.tail
      ? max(0, samples.length - skipped * block - 16 * rate)
      : skipped * block;
  final end = input.tail
      ? samples.length - skipped * block
      : min(samples.length, start + 16 * rate);
  final fft = FFT(2048);
  final frame = Float64List(2048);
  final window = List.generate(2048, (i) => 0.5 - 0.5 * cos(2 * pi * i / 2047));
  final chroma = Float64List(12);
  final previous = Float64List(256);
  final flux = <double>[];
  final stride = max(1, (rate / 12000).round());
  final hop = (rate / 50).round();
  for (var pos = start; pos + 2048 * stride <= end; pos += hop) {
    for (var i = 0; i < 2048; i++) {
      double sum = 0;
      for (var k = 0; k < stride; k++) {
        sum += samples[pos + i * stride + k];
      }
      frame[i] = sum * window[i] / stride;
    }
    final bins = fft.realFft(frame);
    double onset = 0;
    for (var i = 1; i < 1024; i++) {
      final freq = i * rate / (stride * 2048);
      if (freq > 4000) break;
      final mag = sqrt(bins[i].x * bins[i].x + bins[i].y * bins[i].y);
      if (i < previous.length) {
        onset += max(0.0, mag - previous[i]);
        previous[i] = mag;
      }
      if (freq >= 65) {
        final note = (69 + 12 * log(freq / 440) / ln2).round();
        chroma[note % 12] += mag;
      }
    }
    flux.add(onset);
  }
  return (
    trim: Duration(microseconds: (skipped * block * 1e6 / rate).round()),
    power: mean(audible),
    hot: audible.take(8).where((p) => p >= 0.002512).length >= 6,
    fading:
        audible.length == 80 &&
        mean(audible.take(20)) < mean(audible.skip(60)) * .25,
    beat: _grid(
      flux,
      hop / rate,
      input.origin.inMicroseconds / 1e6 + (start + 1024 * stride) / rate,
    ),
    key: _key(chroma),
  );
}

BeatGrid? _grid(List<double> flux, double hop, double origin) {
  if (flux.isEmpty) return null;
  final peak = flux.reduce(max);
  final hits = [
    for (int i = 2; i < flux.length - 1; i++)
      if (flux[i] >= peak * .18 &&
          flux[i] > flux[i - 1] &&
          flux[i] >= flux[i + 1])
        i,
  ];
  if (hits.length < 8) return null;
  final weight = hits.fold(0.0, (sum, i) => sum + flux[i]);
  double best = 0;
  BeatGrid? result;
  for (double bpm = 75; bpm <= 175; bpm += .25) {
    final period = 60 / bpm;
    double x = 0, y = 0;
    for (final i in hits) {
      final a = 2 * pi * i * hop / period;
      x += cos(a) * flux[i];
      y += sin(a) * flux[i];
    }
    final strength = sqrt(x * x + y * y) / weight;
    if (strength < .62) continue;
    final phase = atan2(y, x) * period / (2 * pi);
    final occupied = <int>{};
    for (final i in hits) {
      final n = ((i * hop - phase) / period).round();
      if ((i * hop - phase - n * period).abs() < .055) occupied.add(n);
    }
    final coverage =
        occupied.length /
        (((hits.last - hits.first) * hop / period).floor() + 1);
    final score = strength * min(1.0, coverage);
    if (coverage < .65 || score <= best) continue;
    best = score;
    result = (
      period: Duration(microseconds: (period * 1e6).round()),
      anchor: Duration(microseconds: ((origin + phase) * 1e6).round()),
    );
  }
  return result;
}

MixKey? _key(Float64List chroma) {
  const templates = [
    [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88],
    [6.33, 2.68, 3.52, 5.38, 2.6, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17],
  ];
  final avg = chroma.reduce((a, b) => a + b) / 12;
  double best = 0, second = 0;
  MixKey? key;
  for (final t in templates) {
    final mean = t.reduce((a, b) => a + b) / 12;
    for (int n = 0; n < 12; n++) {
      double xy = 0, xx = 0, yy = 0;
      for (int i = 0; i < 12; i++) {
        final x = t[i] - mean, y = chroma[(n + i) % 12] - avg;
        xy += x * y;
        xx += x * x;
        yy += y * y;
      }
      if (yy == 0) return null;
      final score = xy / sqrt(xx * yy);
      if (score > best) {
        second = best;
        best = score;
        key = (tonic: n, minor: t == templates.last);
      } else {
        second = max(second, score);
      }
    }
  }
  return best >= .65 && best - second >= .08 ? key : null;
}
