// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/auto_mix_profile.dart';
import 'package:he_music_flutter/core/audio/auto_mix_track.dart';
import 'package:he_music_flutter/core/audio/auto_mix_track_reader.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const duration = Duration(milliseconds: 50513);
  late File file;
  late AudioSource source;
  late List<MethodCall> calls;
  late MixTrackReader reader;

  Float32List samples(int start, int end) {
    final pcm = Float32List((end - start) * 12000 ~/ 1000000);
    for (var i = 0; i < pcm.length; i++) {
      final position = start * 12000 ~/ 1000000 + i;
      if (position % 6000 < 600) pcm[i] = 0.8;
    }
    return pcm;
  }

  Object decode(MethodCall call) {
    final args = call.arguments;
    return [12000, samples(args['startUs'], args['endUs'])];
  }

  void mock(Future<Object?> Function(MethodCall) respond) {
    messenger.setMockMethodCallHandler(MixProfileCache.channel, (call) {
      calls.add(call);
      return respond(call);
    });
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('mix-reader');
    file = await File('${directory.path}/track.mp3').writeAsBytes([1]);
    source = AudioSource.file(file.path);
    calls = [];
    reader = MixTrackReader();
    mock((call) async => decode(call));
    addTearDown(() async {
      messenger.setMockMethodCallHandler(MixProfileCache.channel, null);
      await directory.delete(recursive: true);
    });
  });

  test(
    'contiguous windows reproduce whole-track features, then reuse a private cache',
    () async {
      final first = reader.schedule(source, duration);
      final duplicate = reader.schedule(source, duration);
      await Future.wait([first.done, duplicate.done]);
      expect(calls.map((c) => (c.arguments['startUs'], c.arguments['endUs'])), [
        (0, 24000000),
        (24000000, 48000000),
        (48000000, 50513000),
      ]);
      final expected = buildTrackProfile(
        measureTrackChunk(samples(0, duration.inMicroseconds)),
      );
      expect(first.profile, expected);
      expect(duplicate.profile, expected);
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(prefs.getKeys().single)!.single;
      expect(stored, isNot(contains(file.path)));
      expect(stored.length, lessThan(160));
      final restored = MixTrackReader().schedule(source, duration);
      await restored.done;
      expect(restored.profile, expected);
      expect(calls, hasLength(3));
      await file.setLastModified(DateTime(2010));
      await reader.schedule(source, duration).done;
      expect(calls, hasLength(6));
    },
  );

  test(
    'no network read, pending downloads do not block completed local bytes',
    () async {
      final uri = Uri.parse('https://example.org/song?token=secret');
      await reader.schedule(AudioSource.uri(uri), duration).done;
      final pending = LockCachingAudioSource(
        uri,
        cacheFile: File('${file.path}.new'),
      );
      final waiting = reader.schedule(pending, duration);
      final cached = LockCachingAudioSource(uri, cacheFile: file);
      final job = reader.schedule(cached, duration);
      await job.done;
      expect(job.profile, isNotNull);
      expect(calls, hasLength(3));
      for (final call in calls) {
        expect(call.arguments['uri'], file.uri.toString());
        expect(call.arguments['headers'], isEmpty);
      }
      await pending.cancelDownload();
      await waiting.done;
      expect(waiting.profile, isNull);
      expect(calls, hasLength(3));
    },
  );

  test(
    'cancels the native read, skips queued work and ignores late PCM',
    () async {
      final started = Completer<void>();
      final released = Completer<void>();
      mock((call) async {
        if (call.method == 'cancelMixEdge') {
          released.complete();
          return null;
        }
        started.complete();
        await released.future;
        return decode(call);
      });
      final active = reader.schedule(source, duration);
      final queued = reader.schedule(source, duration);
      await started.future;
      queued.cancel();
      active.cancel();
      await Future.wait([active.done, queued.done]);
      expect(calls.map((c) => c.method), ['readMixEdge', 'cancelMixEdge']);
      expect(calls.first.arguments['id'], calls.last.arguments['id']);
      expect(active.profile, isNull);
      expect(queued.profile, isNull);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    },
  );

  test('drops the oldest entry at the versioned cache limit', () async {
    const key = 'auto_mix.track_profiles.v1';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, List.generate(128, (i) => 'entry$i'));
    await reader.schedule(source, duration).done;
    final entries = prefs.getStringList(key)!;
    expect(entries, hasLength(128));
    expect(entries.last, 'entry126');
    expect(entries.first, matches(RegExp(r'^[0-9a-f]{64}:')));
  });

  test('a replacement during decoding cannot publish stale features', () async {
    mock((call) async {
      if (calls.length == 2) await file.writeAsBytes([2, 3]);
      return decode(call);
    });
    final job = reader.schedule(source, duration);
    await job.done;
    expect(job.profile, isNull);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test(
    'a short decode and a native exception do not poison subsequent jobs',
    () async {
      mock((call) async {
        if (calls.length == 2) return [12000, Float32List(240)];
        if (calls.length == 3) throw PlatformException(code: 'codec');
        return decode(call);
      });
      for (var i = 0; i < 2; i++) {
        final failed = reader.schedule(source, duration);
        await failed.done;
        expect(failed.profile, isNull);
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      }
      final retry = reader.schedule(source, duration);
      await retry.done;
      expect(retry.profile, isNotNull);
      expect(calls, hasLength(6));
    },
  );
}
