// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/decrypting_audio_source.dart';
import 'package:just_audio/just_audio.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

import 'native_audio_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late HttpServer origin;
  late Directory temporary;
  late List<int> plaintext;
  late List<int> encrypted;
  late bool ignoreRange;
  late int fetches;
  late int slowOriginPrefix;
  late String? upstreamRange;
  late String? userAgent;
  late HttpOverrides? previousHttpOverrides;
  late Completer<void> finishSlowOrigin;
  final sources = <DecryptingAudioSource>[];

  setUp(() async {
    previousHttpOverrides = HttpOverrides.current;
    HttpOverrides.global = _RealHttpOverrides();
    temporary = await Directory.systemTemp.createTemp('audio_stream_test_');
    plaintext = List.generate(150003, (index) => index % 251);
    encrypted = List.generate(
      plaintext.length,
      (index) => (plaintext[index] + [3, 7, 11][index % 3]) & 255,
    );
    ignoreRange = false;
    fetches = 0;
    slowOriginPrefix = 4096;
    upstreamRange = null;
    finishSlowOrigin = Completer<void>();
    origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin.listen((request) async {
      try {
        fetches++;
        userAgent = request.headers.value(HttpHeaders.userAgentHeader);
        final response = request.response;
        response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        final rawRange = request.headers.value(HttpHeaders.rangeHeader);
        upstreamRange = rawRange;
        if (request.uri.path == '/slow') {
          response.contentLength = encrypted.length;
          response.bufferOutput = false;
          response.add(encrypted.sublist(0, slowOriginPrefix));
          await response.flush();
          await finishSlowOrigin.future;
          response.add(encrypted.sublist(slowOriginPrefix));
          await response.close();
          return;
        }
        if (request.uri.path == '/unknown-length') {
          response.add(encrypted);
        } else if (request.uri.path == '/bad') {
          response.statusCode = HttpStatus.partialContent;
          response.headers.set(HttpHeaders.contentRangeHeader, 'bytes invalid');
          response.contentLength = 1;
          response.add([0]);
        } else if (request.uri.path == '/truncated') {
          final socket = await response.detachSocket(writeHeaders: false);
          socket.add(
            ascii.encode(
              'HTTP/1.1 200 OK\r\nContent-Length: 20\r\nConnection: close\r\n\r\n',
            ),
          );
          socket.add([1, 2]);
          await socket.flush();
          await socket.close();
          return;
        } else if (rawRange != null && !ignoreRange) {
          final parts = rawRange.substring(6).split('-');
          final start = int.parse(parts[0]);
          final end = parts[1].isEmpty
              ? encrypted.length
              : int.parse(parts[1]) + 1;
          if (start >= encrypted.length) {
            response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          } else {
            response.statusCode = HttpStatus.partialContent;
            response.headers.set(
              HttpHeaders.contentRangeHeader,
              'bytes $start-${end - 1}/${encrypted.length}',
            );
            final truncated = request.uri.path == '/truncated-range';
            if (truncated ||
                request.uri.path == '/chunked-range' && start > 0) {
              response.headers.chunkedTransferEncoding = true;
            } else {
              response.contentLength = end - start;
            }
            response.add(encrypted.sublist(start, truncated ? end - 1 : end));
          }
        } else {
          response.contentLength = encrypted.length;
          for (var offset = 0; offset < encrypted.length; offset += 777) {
            response.add(
              encrypted.sublist(
                offset,
                (offset + 777).clamp(0, encrypted.length),
              ),
            );
          }
        }
        await response.close();
      } catch (_) {
        // A cancellation test deliberately closes the CDN connection early.
      }
    });
  });

  tearDown(() async {
    if (!finishSlowOrigin.isCompleted) finishSlowOrigin.complete();
    for (final source in sources) {
      await source.dispose();
    }
    sources.clear();
    await origin.close(force: true);
    if (await temporary.exists()) await temporary.delete(recursive: true);
    HttpOverrides.global = previousHttpOverrides;
  });

  DecryptingAudioSource create({
    String path = '/audio',
    String? parameters,
    String format = 'mp3',
  }) {
    final source = DecryptingAudioSource(
      url: 'http://127.0.0.1:${origin.port}$path',
      audioParams: parameters ?? _parameters(),
      format: format,
      temporaryDirectory: temporary,
    );
    sources.add(source);
    return source;
  }

  test('is a StreamAudioSource and fetches CDN only when requested', () async {
    final source = create();
    expect(source, isA<StreamAudioSource>());
    expect(fetches, 0);
    final response = await source.request();
    expect(response.sourceLength, plaintext.length);
    expect(response.contentLength, plaintext.length);
    expect(response.offset, isNull);
    expect(response.contentType, 'audio/mpeg');
    expect(await _bytes(response), plaintext);
    expect(userAgent, 'test-audio-agent');
    expect(await temporary.list().toList(), isEmpty);
  });

  test(
    'nonzero request decrypts actual upstream offsets and exclusive end',
    () async {
      final response = await create().request(65531, 131080);
      expect(response.offset, 65531);
      expect(response.contentLength, 131080 - 65531);
      expect(response.sourceLength, plaintext.length);
      expect(await _bytes(response), plaintext.sublist(65531, 131080));
    },
  );

  test(
    'first plaintext bytes arrive before the aggregation buffer fills',
    () async {
      final response = await create(path: '/slow').request();
      final first = await response.stream.first.timeout(
        const Duration(seconds: 2),
      );
      expect(first, isNotEmpty);
      expect(first, plaintext.sublist(0, first.length));
      expect(first.length, lessThanOrEqualTo(4096));
      expect(finishSlowOrigin.isCompleted, isFalse);
    },
  );
  test(
    'zero-based native range request retains offset and total length',
    () async {
      final response = await create().request(0, 42);
      expect(response.offset, 0);
      expect(await _bytes(response), plaintext.sublist(0, 42));
    },
  );

  test(
    'ignored Range returns full plaintext with no partial response offset',
    () async {
      ignoreRange = true;
      final response = await create().request(70001);
      expect(response.rangeRequestsSupported, isFalse);
      expect(response.offset, isNull);
      expect(response.contentLength, plaintext.length);
      expect(await _bytes(response), plaintext);
    },
  );

  test('invalid ranges fail before making a CDN request', () async {
    final source = create();
    for (final (start, end) in [(-1, 2), (4, 4), (4, 3), (1 << 41, null)]) {
      await expectLater(source.request(start, end), throwsFormatException);
    }
    expect(fetches, 0);
  });

  test(
    'invalid upstream metadata fails without leaking source details',
    () async {
      await expectLater(create(path: '/bad').request(), throwsFormatException);
    },
  );

  test('truncated CDN body fails the returned stream', () async {
    final response = await create(path: '/truncated').request();
    await expectLater(_bytes(response), throwsFormatException);
  });

  test('truncated chunked range fails the returned stream', () async {
    final response = await create(path: '/truncated-range').request(9, 25);
    await expectLater(_bytes(response), throwsFormatException);
  });

  test(
    'released source rejects reads while another source remains usable',
    () async {
      final old = create();
      final active = create();
      await old.dispose();
      await old.dispose();
      await expectLater(old.request(), throwsStateError);
      expect(fetches, 0);
      expect(await _bytes(await active.request()), plaintext);
    },
  );

  test(
    'dispose releases responses returned without any stream subscription',
    () async {
      final source = create();
      final response = await source.request();
      await source.dispose();
      await expectLater(_bytes(response), throwsFormatException);
    },
  );

  test(
    'stream cancellation releases a request slot and leaves source usable',
    () async {
      final source = create();
      for (var i = 0; i < 6; i++) {
        final response = await source.request();
        await response.stream.listen((_) {}).cancel();
      }
      expect(
        await _bytes(await source.request(9, 21)),
        plaintext.sublist(9, 21),
      );
    },
  );

  test(
    'faststart sample requests return plaintext ranges without staging files',
    () async {
      final vector = _sampleVector();
      encrypted = _hex(vector['input'] as String);
      final expected = _hex(vector['output'] as String);
      final source = create(
        parameters: vector['parameters'] as String,
        format: 'm4a',
      );
      final responses = await Future.wait([
        source.request(0, 32),
        source.request(expected.length - 23),
      ]);
      expect(await _bytes(responses[0]), expected.sublist(0, 32));
      expect(
        await _bytes(responses[1]),
        expected.sublist(expected.length - 23),
      );
      expect(fetches, 2);
      expect(upstreamRange, isNull);
      expect(await temporary.list().toList(), isEmpty);
    },
  );

  test(
    'faststart sample request yields audio while CDN still has a tail',
    () async {
      final vector = _sampleVector();
      encrypted = _hex(vector['input'] as String);
      final expected = _hex(vector['output'] as String);
      final mdat = _boxOffset(encrypted, 'mdat') + 8;
      slowOriginPrefix = mdat + 20;
      final source = create(
        path: '/slow',
        parameters: vector['parameters'] as String,
        format: 'm4a',
      );
      final stream = await source.request().timeout(const Duration(seconds: 2));
      final iterator = StreamIterator(stream.stream);
      final decoded = <int>[];
      try {
        while (decoded.length <= mdat) {
          expect(
            await iterator.moveNext().timeout(const Duration(seconds: 2)),
            isTrue,
          );
          decoded.addAll(iterator.current);
        }
        expect(decoded, expected.sublist(0, decoded.length));
        expect(finishSlowOrigin.isCompleted, isFalse);
        finishSlowOrigin.complete();
        while (await iterator.moveNext()) {
          decoded.addAll(iterator.current);
        }
      } finally {
        await iterator.cancel();
      }
      expect(decoded, expected);
      expect(fetches, 1);
      expect(await temporary.list().toList(), isEmpty);
    },
  );

  test(
    'faststart seek stops at the requested end without waiting for CDN',
    () async {
      final vector = _sampleVector();
      encrypted = _hex(vector['input'] as String);
      final expected = _hex(vector['output'] as String);
      final begin = _boxOffset(encrypted, 'mdat') + 12;
      final end = begin + 9;
      slowOriginPrefix = end;
      final source = create(
        path: '/slow',
        parameters: vector['parameters'] as String,
        format: 'm4a',
      );
      final range = await source.request(begin, end);
      expect(range.rangeRequestsSupported, isTrue);
      expect(range.offset, begin);
      expect(range.sourceLength, encrypted.length);
      expect(range.contentLength, end - begin);
      expect(
        await _bytes(range).timeout(const Duration(seconds: 2)),
        expected.sublist(begin, end),
      );
      expect(finishSlowOrigin.isCompleted, isFalse);
      expect(upstreamRange, isNull);
    },
  );

  test(
    'unknown sample length returns a full response without claiming Range',
    () async {
      final vector = _sampleVector();
      encrypted = _hex(vector['input'] as String);
      final source = create(
        path: '/unknown-length',
        parameters: vector['parameters'] as String,
        format: 'm4a',
      );
      final stream = await source.request(10, 15);
      expect(stream.rangeRequestsSupported, isFalse);
      expect(stream.contentLength, isNull);
      expect(stream.offset, isNull);
      expect(await _bytes(stream), _hex(vector['output'] as String));
    },
  );

  test(
    'non-faststart fallback reconstructs and reuses the decoded file',
    () async {
      final vector = _sampleVector();
      encrypted = _moveMoovAfterMdat(_hex(vector['input'] as String));
      final expected = _moveMoovAfterMdat(_hex(vector['output'] as String));
      final source = create(
        parameters: vector['parameters'] as String,
        format: 'm4a',
      );
      expect(
        await _bytes(await source.request(0, 32)),
        expected.sublist(0, 32),
      );
      expect(await _bytes(await source.request()), expected);
      expect(fetches, 1);
      final files = await temporary
          .list(recursive: true)
          .where((entry) => entry is File)
          .toList();
      expect(files, hasLength(1));
      expect(files.single.path, endsWith('audio.m4a'));
      await source.dispose();
      expect(await temporary.list().toList(), isEmpty);
    },
  );

  test('sample decoding failure never returns ciphertext', () async {
    final vector = _sampleVector();
    encrypted = utf8.encode('invalid encrypted MP4');
    final source = create(
      parameters: vector['parameters'] as String,
      format: 'm4a',
    );
    await expectLater(source.request(), throwsFormatException);
    await source.dispose();
    expect(await temporary.list().toList(), isEmpty);
  });

  test(
    'native proxy reports a truncated unknown-length SampleCTR body',
    () async {
      final vector = _sampleVector();
      encrypted = _hex(vector['input'] as String);
      encrypted.removeLast();
      final original = JustAudioPlatform.instance;
      final native = NativeAudioTestPlatform();
      JustAudioPlatform.instance = native;
      const channel = MethodChannel('com.ryanheise.audio_session');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      final player = AudioPlayer(handleAudioSessionActivation: false);
      final client = HttpClient();
      final source = create(
        path: '/unknown-length',
        parameters: vector['parameters'] as String,
        format: 'm4a',
      );
      try {
        await player.setAudioSource(source);
        final message =
            (native.current.lastLoad!.audioSourceMessage
                        as ConcatenatingAudioSourceMessage)
                    .children
                    .single
                as ProgressiveAudioSourceMessage;
        final response = await (await client.getUrl(
          Uri.parse(message.uri),
        )).close();
        expect(response.statusCode, HttpStatus.ok);
        await expectLater(
          response.drain<void>().timeout(const Duration(seconds: 2)),
          throwsA(isA<HttpException>()),
        );
      } finally {
        client.close(force: true);
        await player.dispose();
        await source.dispose();
        JustAudioPlatform.instance = original;
        messenger.setMockMethodCallHandler(channel, null);
      }
    },
  );

  for (final (cacheEnabled, samples, chunkedSeek) in [
    (false, false, false),
    (true, false, false),
    (false, true, false),
    (true, true, false),
    (false, false, true),
  ]) {
    test(
      'one native proxy and playable Range with '
      'cache=$cacheEnabled sample=$samples chunkedSeek=$chunkedSeek',
      () async {
        final sample = samples ? _sampleVector() : null;
        if (sample != null) encrypted = _hex(sample['input'] as String);
        final expected = sample == null
            ? plaintext
            : _hex(sample['output'] as String);
        final format = samples ? 'm4a' : 'mp3';
        final previous = JustAudioPlatform.instance;
        final platform = NativeAudioTestPlatform();
        JustAudioPlatform.instance = platform;
        const channel = MethodChannel('com.ryanheise.audio_session');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (_) async => null);
        final player = AudioPlayer(handleAudioSessionActivation: false);
        final client = HttpClient();
        final upstream = create(
          path: chunkedSeek ? '/chunked-range' : '/audio',
          parameters: sample?['parameters'] as String?,
          format: format,
        );
        final AudioSource playback = cacheEnabled
            ? LockCachingAudioSource(
                Uri.parse('https://unused.invalid/audio'),
                cacheFile: File('${temporary.path}/native.$format'),
                streamSource: upstream,
              )
            : upstream;
        try {
          await player.setAudioSource(playback);
          expect(player.debugProxyHandlerCount, 1);
          final message =
              (platform.current.lastLoad!.audioSourceMessage
                          as ConcatenatingAudioSourceMessage)
                      .children
                      .single
                  as ProgressiveAudioSourceMessage;
          final proxy = Uri.parse(message.uri);
          expect(proxy.host, '127.0.0.1');
          final request = await client.getUrl(proxy);
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-');
          final response = await request.close();
          final bytes = await response.fold<List<int>>(
            [],
            (all, chunk) => all..addAll(chunk),
          );
          expect(bytes, expected);
          expect(fetches, 1);
          expect(player.debugProxyHandlerCount, 1);
          if (playback is LockCachingAudioSource) {
            expect(
              await (await playback.completedFile).readAsBytes(),
              expected,
            );
          }
          final start = sample == null ? 9 : _boxOffset(expected, 'mdat') + 16;
          final end = start + 16;
          final seek = await client.getUrl(proxy);
          seek.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-${end - 1}');
          final sought = await seek.close();
          expect(sought.statusCode, HttpStatus.partialContent);
          expect(sought.contentLength, end - start);
          expect(
            sought.headers.value(HttpHeaders.contentRangeHeader),
            'bytes $start-${end - 1}/${expected.length}',
          );
          expect(
            await sought.fold<List<int>>(
              [],
              (all, chunk) => all..addAll(chunk),
            ),
            expected.sublist(start, end),
          );
          expect(fetches, cacheEnabled ? 1 : 2);
          await player.setAudioSources([], preload: false);
          await player.releaseAudioSource(playback);
          await upstream.dispose();
          expect(player.debugProxyHandlerCount, 0);
        } finally {
          client.close(force: true);
          await player.dispose();
          await upstream.dispose();
          JustAudioPlatform.instance = previous;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        }
      },
    );
  }
  for (final samples in [false, true]) {
    test(
      'caching source consumes plaintext directly for sample=$samples',
      () async {
        final vector = samples ? _sampleVector() : null;
        if (vector != null) encrypted = _hex(vector['input'] as String);
        final expected = vector == null
            ? plaintext
            : _hex(vector['output'] as String);
        final source = create(
          parameters: vector?['parameters'] as String?,
          format: samples ? 'm4a' : 'mp3',
        );
        final file = File(
          '${temporary.path}/cached.${samples ? 'm4a' : 'mp3'}',
        );
        final caching = LockCachingAudioSource(
          // This address is deliberately unusable: direct-source caching must
          // never make an HTTP request to its compatibility URI.
          Uri.parse('https://unused.invalid/audio'),
          streamSource: source,
          cacheFile: file,
        );
        try {
          expect(await _bytes(await caching.request()), expected);
          await caching.completedFile;
          expect(await file.readAsBytes(), expected);
          expect(fetches, 1);
        } finally {
          await caching.cancelDownload();
          await source.dispose();
        }
      },
    );
  }
}

class _RealHttpOverrides extends HttpOverrides {}

Future<List<int>> _bytes(StreamAudioResponse response) =>
    response.stream.fold<List<int>>([], (all, chunk) => all..addAll(chunk));

Map<String, dynamic> _sampleVector() =>
    (jsonDecode(
              File(
                'test/core/audio/decrypt/fixtures/go_vectors.json',
              ).readAsStringSync(),
            )
            as List)
        .cast<Map<String, dynamic>>()
        .firstWhere(
          (vector) => vector['ivSize'] == 16 && vector['subsamples'] == true,
        );

List<int> _hex(String value) => [
  for (var index = 0; index < value.length; index += 2)
    int.parse(value.substring(index, index + 2), radix: 16),
];

int _boxOffset(List<int> bytes, String kind) =>
    latin1.decode(bytes).indexOf(kind) - 4;

List<int> _moveMoovAfterMdat(List<int> bytes) {
  final moov = _boxOffset(bytes, 'moov');
  final mdat = _boxOffset(bytes, 'mdat');
  return [
    ...bytes.sublist(0, moov),
    ...bytes.sublist(mdat),
    ...bytes.sublist(moov, mdat),
  ];
}

String _parameters() => base64Url
    .encode(
      utf8.encode(
        jsonEncode({
          'v': 1,
          'kind': 1,
          'key': base64.encode([3, 7, 11]),
          'user_agent': 'test-audio-agent',
        }),
      ),
    )
    .replaceAll('=', '');
