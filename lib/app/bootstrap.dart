import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'config/app_environment.dart';
import 'config/app_config_controller.dart';
import 'config/app_config_data_source.dart';
import 'config/app_config_state.dart';
import 'config/app_playback_engine.dart';
import '../core/audio/cache/audio_cache_store.dart';
import '../core/audio/cache/audio_cache_runtime.dart';
import 'audio_cache_bootstrap.dart';
import 'audio_cache_simulator_guard.dart';
import '../core/audio/cache/audio_cache_provider.dart';
import '../core/audio/he_audio_handler.dart';
import '../core/audio/local_audio_metadata_reader.dart';
import '../core/audio/mpv_audio_platform.dart';
import '../features/download/data/datasources/download_task_store_data_source.dart';
import '../features/download/data/datasources/downloaded_music_data_source.dart';
import '../features/download/data/repositories/downloaded_music_repository_impl.dart';
import '../features/lyrics/data/datasources/demo_lyric_data_source.dart';
import '../features/lyrics/data/datasources/online_lyric_data_source.dart';
import '../features/lyrics/data/repositories/lyric_repository_impl.dart';
import '../features/online/data/online_api_client.dart';
import 'app.dart';

Future<void> bootstrap({
  AppConfigDataSource dataSource = const AppConfigDataSource(),
  AudioCacheStore Function()? createAudioCacheStore,
  HeAudioHandler Function(AppConfigState?, AudioCacheRuntime?)?
  createAudioHandler,
  Widget Function(AppConfigState, AudioCacheRuntime?)? createApp,
  bool debugIosSimulatorCache = false,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (debugIosSimulatorCache) await requireAudioCacheDebugSimulator();
  MediaKit.ensureInitialized();
  await AppEnvironment.initialize();
  _setupHttpOverrides();
  final audio = await prepareAudioBootstrap(
    dataSource: dataSource,
    createStore: createAudioCacheStore,
    debugIosSimulatorCache: debugIosSimulatorCache,
  );
  final engine = audio.config.playbackEngine;
  final mpvPlatform = engine == AppPlaybackEngine.mpv
      ? MpvAudioPlatform.register(equalizer: audio.config.mpvEqualizer)
      : null;
  await initHeAudioHandler(
    createHandler: () =>
        createAudioHandler?.call(audio.config, audio.runtime) ??
        HeAudioHandler(
          initialConfig: audio.config,
          audioCacheRuntime: audio.runtime,
          downloadedMusicRepository: DownloadedMusicRepositoryImpl(
            dataSource: DownloadedMusicDataSource(),
            taskStore: DownloadTaskStoreDataSource(),
          ),
          createLyricRepository:
              ({
                required dio,
                required store,
                required downloadedMusicRepository,
                required onWarning,
              }) => LyricRepositoryImpl(
                OnlineLyricDataSource(OnlineApiClient(dio)),
                DemoLyricDataSource(),
                const LocalAudioMetadataReader(),
                store: store,
                downloadedMusicRepository: downloadedMusicRepository,
                onWarning: onWarning,
              ),
        ),
  );
  await globalHeAudioHandler.setMixWithOtherApps(audio.config.mixWithOtherApps);
  await _enableSystemStatusBar();
  runApp(
    ProviderScope(
      overrides: [
        bootstrapAppConfigProvider.overrideWithValue(audio.config),
        activePlaybackEngineProvider.overrideWithValue(engine),
        mpvAudioPlatformProvider.overrideWithValue(mpvPlatform),
        audioCacheRuntimeProvider.overrideWithValue(audio.runtime),
      ],
      child: createApp?.call(audio.config, audio.runtime) ?? const HeMusicApp(),
    ),
  );
}

Future<void> _enableSystemStatusBar() async {
  if (kIsWeb) {
    return;
  }
  await SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.manual,
    overlays: SystemUiOverlay.values,
  );
}

void _setupHttpOverrides() {
  if (kIsWeb) {
    return;
  }
  HttpOverrides.global = _AppHttpOverrides();
}

class _AppHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.userAgent =
        'Mozilla/5.0 (Linux; Android 13; Pixel 6) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';
    return client;
  }
}
