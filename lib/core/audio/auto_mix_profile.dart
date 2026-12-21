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
    try {
      final completed = await source.cachedFile;
      if (job.readers == 0) return null;
      final uri = completed?.uri ?? source.uri;
      // Five seconds of trim allowance. Only extend analysis on local bytes.
      final window = Duration(seconds: uri.isScheme('file') ? 35 : 21);
      final origin = tail && duration > window
          ? duration - window
          : Duration.zero;
      final response = await channel.invokeListMethod<Object?>('readMixEdge', {
        'id': job.id,
        'uri': uri.toString(),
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
  final span = samples.length >= 30 * rate ? 30 * rate : 16 * rate;
  final start = input.tail
      ? max(0, samples.length - skipped * block - span)
      : skipped * block;
  final end = input.tail
      ? samples.length - skipped * block
      : min(samples.length, start + span);
  final fft = FFT(2048);
  final frame = Float64List(2048);
  final window = List.generate(2048, (i) => 0.5 - 0.5 * cos(2 * pi * i / 2047));
  final chroma = Float64List(12);
  final flux = <double>[];
  final stride = max(1, (rate / 12000).round());
  final hop = (rate / 50).round();
  final binHz = rate / (stride * 2048);
  final magnitude = Float64List(min(1024, (4200 / binHz).ceil()));
  final previous = Float64List(magnitude.length);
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
    for (var i = 1; i < magnitude.length; i++) {
      magnitude[i] = sqrt(bins[i].x * bins[i].x + bins[i].y * bins[i].y);
      final level = log(1 + magnitude[i]);
      onset += max(0.0, level - previous[i]);
      previous[i] = level;
    }
    // The first spectrum has no predecessor; it isn't an attack.
    flux.add(flux.isEmpty ? 0 : onset / magnitude.length);

    // Only notes near the seam will sound together. Interpolate spectral
    // peaks rather than voting for every bin of a broad transient.
    final center = pos + 1024 * stride;
    if ((input.tail ? end - center : center - start) > 6 * rate) continue;
    for (
      var k = (75 / binHz).ceil();
      k * binHz < 1500 && k + 1 < magnitude.length;
      k++
    ) {
      final a = magnitude[k - 1], b = magnitude[k], c = magnitude[k + 1];
      if (b < 1 || b <= a || b <= c) continue;
      final bin = k + .5 * (a - c) / (a - 2 * b + c);
      final pitch = 69 + 12 * log(bin * binHz / 440) / ln2;
      final note = pitch.round();
      if ((pitch - note).abs() < .32) chroma[note % 12] += b;
    }
  }
  final step = hop / rate;
  final origin =
      input.origin.inMicroseconds / 1e6 + (start + 1024 * stride) / rate;
  final frames = (16 * rate - 2048 * stride) ~/ hop + 1;
  final first = input.tail ? max(0, flux.length - frames) : 0;
  final near = flux.length > frames
      ? flux.sublist(first, first + frames)
      : flux;
  final beat = _grid(near, step, origin + first * step);
  return (
    trim: Duration(microseconds: (skipped * block * 1e6 / rate).round()),
    power: mean(audible),
    hot: audible.take(8).where((p) => p >= 0.002512).length >= 6,
    fading:
        audible.length == 80 &&
        mean(audible.take(20)) < mean(audible.skip(60)) * .25,
    beat:
        beat ??
        (flux.length > frames ? _correlatedBeat(flux, step, origin) : null),
    key: _key(chroma),
  );
}

BeatGrid? _grid(List<double> flux, double hop, double origin) {
  if (flux.isEmpty) return null;
  final peak = flux.reduce(max);
  if (peak < .01) return null;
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
  return result ?? _correlatedBeat(flux, hop, origin);
}

// Syncopation can cancel the onset vote. Autocorrelation supplies a period,
// not a phase: both halves must independently agree on where the beat falls.
BeatGrid? _correlatedBeat(List<double> flux, double hop, double origin) {
  final mean = flux.reduce((a, b) => a + b) / flux.length;
  final pulse = flux.map((v) => max(0.0, v - mean)).toList();
  final energy = pulse.fold(0.0, (sum, v) => sum + v * v);
  final first = (60 / (175 * hop)).round();
  final last = (60 / (75 * hop)).round();
  double? peakLag(int low, int high) {
    final scores = Float64List(high - low + 3);
    for (var lag = low - 1; lag <= high + 1; lag++) {
      double score = 0;
      for (var i = lag; i < pulse.length; i++) {
        score += pulse[i] * pulse[i - lag];
      }
      scores[lag - low + 1] = score;
    }
    var peak = 1;
    for (var i = 2; i < scores.length - 1; i++) {
      if (scores[i] > scores[peak]) peak = i;
    }
    final left = scores[peak - 1],
        center = scores[peak],
        right = scores[peak + 1];
    if (center < .35 * energy || center <= left || center <= right) return null;
    return low + peak - 1 + (right - left) / (2 * (2 * center - left - right));
  }

  final beat = peakLag(first, last);
  if (beat == null) return null;
  // A four-beat baseline reduces cumulative drift from the 20 ms frame step.
  final bar = (beat * 4).round();
  final period = (peakLag(bar - 2, bar + 2) ?? beat * 4) * hop / 4;
  if (period < 60 / 175 ||
      period > 60 / 75 ||
      pulse.length * hop < 8 * period) {
    return null;
  }

  double? phase(int from, int to) {
    double x = 0, y = 0, weight = 0;
    for (var i = from; i < to; i++) {
      final angle = 2 * pi * i * hop / period;
      x += cos(angle) * pulse[i];
      y += sin(angle) * pulse[i];
      weight += pulse[i];
    }
    if (sqrt(x * x + y * y) <= .2 * weight) return null;
    return atan2(y, x) * period / (2 * pi);
  }

  final middle = pulse.length ~/ 2;
  final a = phase(0, middle), b = phase(middle, pulse.length);
  if (a == null || b == null) return null;
  final drift = (b - a + period / 2) % period - period / 2;
  if (drift.abs() > .055) return null;
  // Two short bursts can correlate across a long rest. Require actual attacks
  // near the inferred beats across the window, as for the onset vote.
  final anchor = a + drift / 2;
  final occupied = <int>{};
  for (var i = 0; i < pulse.length; i++) {
    final time = i * hop - anchor;
    final n = (time / period).round();
    if (pulse[i] > 0 && (time - n * period).abs() < .055) occupied.add(n);
  }
  if (occupied.length * period < .65 * pulse.length * hop) return null;
  return (
    period: Duration(microseconds: (period * 1e6).round()),
    anchor: Duration(microseconds: ((origin + anchor) * 1e6).round()),
  );
}

MixKey? _key(Float64List chroma) {
  const templates = [
    [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88],
    [6.33, 2.68, 3.52, 5.38, 2.6, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17],
  ];
  final energy = chroma.reduce((a, b) => a + b);
  if (chroma.where((v) => v > energy * .1).length < 3) return null;
  final avg = energy / 12;
  final variance = chroma.fold(0.0, (sum, v) => sum + (v - avg) * (v - avg));
  double best = 0, second = 0;
  MixKey? key;
  for (final t in templates) {
    final mean = t.reduce((a, b) => a + b) / 12;
    final norm = sqrt(
      variance * t.fold(0.0, (sum, v) => sum + (v - mean) * (v - mean)),
    );
    for (int n = 0; n < 12; n++) {
      double xy = 0;
      for (int i = 0; i < 12; i++) {
        xy += (t[i] - mean) * (chroma[(n + i) % 12] - avg);
      }
      final score = xy / norm;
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
