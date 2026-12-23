import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/audio_cache_bootstrap.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/core/audio/cache/audio_cache_disk_capacity_port.dart';
import 'package:he_music_flutter/core/audio/cache/audio_cache_entry.dart';
import 'package:he_music_flutter/core/audio/cache/audio_cache_policy.dart';
import 'package:he_music_flutter/core/audio/cache/file_audio_cache_store.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/features/online/data/datasources/online_platform_cache_data_source.dart';
import 'package:he_music_flutter/features/online/domain/entities/online_platform.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/audio/cache/cache_test_support.dart';
import '../core/audio/cache/phase4_cache_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bootstrap waits for persistence but does not await reconcile',
    () async {
      final configGate = Completer<AppConfigState>();
      final rootGate = Completer<Directory>();
      final directory = await Directory.systemTemp.createTemp(
        'cache-bootstrap-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final config = AppConfigState.initial.copyWith(
        enablePlaybackAudioCache: false,
        enableCellularAudioCache: true,
        audioCacheLimitBytes: AudioCachePolicy.limits.first,
      );
      final source = RecordingCacheConfigDataSource(
        config,
        hydration: configGate,
      );
      final store = FileAudioCacheStore(
        capacity: FakeCapacity(),
        applicationCacheDirectory: () => rootGate.future,
      );
      addTearDown(store.dispose);
      var creations = 0;
      final preparing = prepareAudioBootstrap(
        platform: TargetPlatform.android,
        dataSource: source,
        createStore: () {
          creations++;
          return store;
        },
      );
      await Future<void>.delayed(Duration.zero);
      expect(creations, 0);
      configGate.complete(config);
      final audio = await preparing.timeout(const Duration(seconds: 1));
      expect(creations, 1);
      expect(audio.runtime!.store, same(store));
      expect(audio.runtime!.policy.enabled, isFalse);
      expect(audio.runtime!.policy.allowCellular, isTrue);
      expect(audio.runtime!.policy.limitBytes, AudioCachePolicy.limits.first);
      expect(audio.runtime!.readHealth, AudioCacheReadHealth.initializing);
      var lookupFinished = false;
      final lookup = audio.runtime!.lookupAndPin(cacheKey()).then((result) {
        lookupFinished = true;
        return result;
      });
      await Future<void>.delayed(Duration.zero);
      expect(lookupFinished, isFalse);
      rootGate.complete(directory);
      expect(await lookup, isNull);
      expect(audio.runtime!.readHealth, AudioCacheReadHealth.ready);
      final handlerConfig = await loadHeAudioHandlerRuntimeConfig(
        dataSource: source,
        initialConfig: audio.config,
      );
      expect(
        handlerConfig.wifiQualityPreference,
        config.wifiOnlineAudioQualityPreference,
      );
      expect(source.loads, 1);
    },
  );

  test(
    'bootstrap restores mapped formats after an access token refresh',
    () async {
      SharedPreferences.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp(
        'cache-bootstrap-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
      const capacityChannel = MethodChannel('com.hemusic/audio_cache_capacity');
      messenger.setMockMethodCallHandler(
        pathChannel,
        (_) async => directory.path,
      );
      messenger.setMockMethodCallHandler(
        capacityChannel,
        (_) async => AudioCachePolicy.physicalFloorBytes + 100000,
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(pathChannel, null);
        messenger.setMockMethodCallHandler(capacityChannel, null);
      });

      const baseUrl = 'https://example.test';
      final config = AppConfigState.initial.copyWith(
        apiBaseUrl: baseUrl,
        authToken: 'initial-token',
      );
      final source = RecordingCacheConfigDataSource(config);
      final key = cacheKey(platform: 'platform-from-api', format: 'wrapped');
      final audio = await prepareAudioBootstrap(
        platform: TargetPlatform.macOS,
        dataSource: source,
      );
      final store = audio.runtime!.store as FileAudioCacheStore;
      addTearDown(store.dispose);
      expect(await store.lookupAndPin(key), isNull);

      await const OnlinePlatformCacheDataSource().writeAudioFormatMappings(
        baseUrl,
        [
          OnlinePlatform.fromMap({
            'id': key.platform,
            'name': 'API platform',
            'audio_formats': [
              {'format': 'wrapped', 'output_format': 'flac'},
            ],
          }),
        ],
      );
      final lease = (await admit(store, key: key, format: 'flac'))!;
      await File(lease.path).writeAsBytes(List.filled(10, 1));
      expect(await store.completeWrite(lease), AudioCachePublication.published);
      await lease.dispose();
      await store.dispose();

      final restarted = await prepareAudioBootstrap(
        platform: TargetPlatform.macOS,
        dataSource: RecordingCacheConfigDataSource(
          config.copyWith(authToken: 'refreshed-token'),
        ),
      );
      expect(restarted.config.authToken, 'refreshed-token');
      addTearDown(restarted.runtime!.store.dispose);
      final hit = (await restarted.runtime!.lookupAndPin(key, offline: true))!;
      expect(hit.key.requestedFormat, 'wrapped');
      expect(hit.resolvedFormat, 'flac');
      await hit.dispose();
    },
  );

  test(
    'bootstrap failed root reaches unavailable and lookups finish',
    () async {
      final store = FileAudioCacheStore(
        capacity: FakeCapacity(),
        applicationCacheDirectory: () async =>
            throw const FileSystemException('root'),
      );
      addTearDown(store.dispose);
      final source = RecordingCacheConfigDataSource(AppConfigState.initial);
      final audio = await prepareAudioBootstrap(
        platform: TargetPlatform.macOS,
        dataSource: source,
        createStore: () => store,
      );
      expect(
        await audio.runtime!
            .lookupAndPin(cacheKey())
            .timeout(const Duration(seconds: 1)),
        isNull,
      );
      expect(audio.runtime!.readHealth, AudioCacheReadHealth.unavailable);
      expect(audio.runtime!.writeHealth, AudioCacheWriteHealth.unavailable);
      expect(source.saved, isEmpty);
      expect(audio.config.enablePlaybackAudioCache, isTrue);
    },
  );

  for (final platform in TargetPlatform.values) {
    test('production capability for $platform is independent', () async {
      final store = RecordingAudioCacheStore();
      addTearDown(store.dispose);
      var creations = 0;
      final audio = await prepareAudioBootstrap(
        platform: platform,
        dataSource: RecordingCacheConfigDataSource(AppConfigState.initial),
        createStore: () {
          creations++;
          return store;
        },
      );
      final supported =
          platform == TargetPlatform.android ||
          platform == TargetPlatform.macOS;
      expect(creations, supported ? 1 : 0);
      expect(audio.runtime != null, supported);
    });
  }

  test('web and an unverified Android gate never construct a store', () async {
    for (final web in [true, false]) {
      final audio = await prepareAudioBootstrap(
        platform: TargetPlatform.android,
        isWeb: web,
        capability: AudioCacheCapability(
          androidReleaseVerified: web,
          macosReleaseVerified: true,
        ),
        dataSource: RecordingCacheConfigDataSource(AppConfigState.initial),
        createStore: () => throw StateError('must not construct'),
      );
      expect(audio.runtime, isNull);
    }
  });
}
