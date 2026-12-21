import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auto_mix_profile.dart';
import 'auto_mix_track.dart';

class MixTrackRead {
  MixTrackRead._(this.duration);

  final Duration duration;
  MixTrackProfile? _profile;
  MixTrackProfile? get profile => _profile;
  late final Future<void> done;
  MixPcmRead? _active;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    final active = _active;
    if (active != null) unawaited(active.cancel());
  }
}

class MixTrackReader {
  static const _cacheKey = 'auto_mix.track_profiles.v1';
  static const _window = Duration(seconds: 24);
  Future<void> _pending = Future.value();

  MixTrackRead schedule(AudioSource? source, Duration duration) {
    final job = MixTrackRead._(duration);
    job.done = _schedule(job, source);
    return job;
  }

  Future<void> _schedule(MixTrackRead job, AudioSource? source) async {
    try {
      // Observe playback's existing write, never queue behind a download or
      // open a stream/proxy. completedFile resolves after the final rename.
      final file = switch (source) {
        // ignore: experimental_member_use
        LockCachingAudioSource() => await source.completedFile,
        UriAudioSource(:final uri) when uri.isScheme('file') => File.fromUri(
          uri,
        ),
        _ => null,
      };
      if (file == null || job._cancelled) return;
      _pending = _pending
          .then((_) async {
            if (!job._cancelled) await _read(job, file);
          })
          .catchError((Object _) {
            // Optional analysis must not poison subsequent jobs or edge reads.
          });
      await _pending;
    } catch (_) {
      // Playback can abandon a cache write before completion.
    } finally {
      job._active = null;
    }
  }

  Future<String?> _identity(File file, Duration duration) async {
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file || stat.size <= 0) return null;
    final identity = jsonEncode([
      file.absolute.path,
      stat.size,
      stat.modified.microsecondsSinceEpoch,
      stat.changed.microsecondsSinceEpoch,
      duration.inMicroseconds,
    ]);
    return sha256.convert(utf8.encode(identity)).toString();
  }

  Future<void> _read(MixTrackRead job, File file) async {
    final duration = job.duration;
    SharedPreferences? prefs;
    var entries = <String>[];
    try {
      prefs = await SharedPreferences.getInstance();
      entries = prefs.getStringList(_cacheKey) ?? [];
    } catch (_) {
      // Storage is optional; analysis can still serve the active deck.
    }
    final key = await _identity(file, duration);
    if (key == null || job._cancelled) return;
    try {
      for (final entry in entries) {
        if (!entry.startsWith('$key:')) continue;
        if (jsonDecode(entry.substring(key.length + 1)) case [
          double? period,
          double? intro,
          double? outro,
        ]) {
          job._profile = (period: period, intro: intro, outro: outro);
          return;
        }
      }
    } on FormatException {
      // Replace a malformed entry after successful analysis.
    }

    final chunks = <Float32List>[];
    for (var start = Duration.zero; start < duration; start += _window) {
      if (job._cancelled) return;
      final end = start + _window < duration ? start + _window : duration;
      final expected = (end - start).inMicroseconds * 12000 ~/ 1000000;
      if (expected < 240) break; // Ignore a final partial 20 ms frame.
      final pcm = job._active = MixPcmRead();
      final response = await pcm.read(file.uri, start, end);
      job._active = null;
      if (job._cancelled || response == null) return;
      final (rate, samples) = response;
      if (rate != 12000 || samples.length ~/ 240 != expected ~/ 240) return;
      chunks.add(await compute(measureTrackChunk, samples));
    }
    if (job._cancelled || chunks.isEmpty) return;
    final profile = await compute(_summarize, chunks);
    if (await _identity(file, duration) != key || job._cancelled) return;
    job._profile = profile;
    if (prefs == null) return;
    entries.removeWhere((entry) => entry.startsWith('$key:'));
    entries.insert(
      0,
      '$key:${jsonEncode([profile.period, profile.intro, profile.outro])}',
    );
    await prefs.setStringList(_cacheKey, entries.take(128).toList());
  }
}

MixTrackProfile _summarize(List<Float32List> chunks) {
  final features = Float32List(
    chunks.fold<int>(0, (n, chunk) => n + chunk.length),
  );
  var offset = 0;
  for (final chunk in chunks) {
    features.setAll(offset, chunk);
    offset += chunk.length;
  }
  return buildTrackProfile(features);
}
