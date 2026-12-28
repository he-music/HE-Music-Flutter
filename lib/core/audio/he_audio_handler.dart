// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';

import '../../features/download/domain/repositories/downloaded_music_repository.dart';
import '../../app/config/app_lyric_auxiliary_mode.dart';
import '../../features/lyrics/data/storage/lyric_store.dart';
import '../../app/config/app_config_data_source.dart';
import '../../app/config/app_environment.dart';
import '../../app/config/app_lyric_font_preset.dart';
import '../../app/config/app_lyric_highlight_color.dart';
import '../../app/config/app_lyric_highlight_mode.dart';
import '../../app/config/app_config_state.dart';
import '../../app/config/app_online_audio_quality.dart';
import '../../features/lyrics/domain/entities/lyric_document.dart';
import '../../features/lyrics/domain/entities/lyric_request.dart';
import '../../features/lyrics/domain/repositories/lyric_repository.dart';
import '../../features/lyrics_overlay/application/overlay_lyrics_service.dart';
import '../../features/lyrics_overlay/domain/services/overlay_channel_service.dart';
import '../../features/online/domain/entities/online_platform.dart';
import '../../shared/models/he_music_models.dart';
import '../../shared/models/song_list_pagination.dart';
import '../../shared/models/song_list_page.dart';
import 'song_list_page_loader.dart';
import '../../shared/utils/cover_resolver.dart';
import '../../shared/utils/audio_quality_selector.dart';
import '../../shared/utils/link_info_size_parser.dart';
import '../device/device_info_provider.dart';
import '../network/auth_token_interceptor.dart';
import '../network/client_instance_interceptor.dart';
import '../network/network_status_port.dart';
import '../network/token_refresh_interceptor.dart';
import 'audio_sleep_timer.dart';
import 'audio_player_port.dart';
import 'audio_player_factory.dart';
import 'audio_spectrum_frame.dart';
import 'audio_spectrum_projector.dart';
import 'audio_track.dart';
import 'auto_mix_analysis.dart';
import 'auto_mix_plan.dart';
import 'auto_mix_profile.dart';
import 'auto_mix_track_reader.dart';
import 'mpv_audio_platform.dart';
import 'playback_audio_info.dart';
import 'decrypting_audio_source.dart';
import 'flac_replay_gain.dart';
import 'song_audio_source.dart';
import 'track_replay_gain.dart';
import 'cache/audio_cache_entry.dart';
import 'cache/audio_cache_key.dart';
import 'cache/audio_cache_policy.dart';
import 'cache/audio_cache_runtime.dart';
import 'cache/audio_cache_source_plan.dart';

part 'he_audio_handler_auto_mix.dart';

class HeAudioHandlerRuntimeConfig {
  const HeAudioHandlerRuntimeConfig({
    required this.apiBaseUrl,
    required this.authToken,
    required this.refreshToken,
    required this.tokenExpiresAt,
    required this.wifiQualityPreference,
    required this.cellularQualityPreference,
    required this.lastSelectedQualityName,
    required this.enableDesktopLyric,
    required this.enableDesktopLyricLock,
    required this.lyricHighlightMode,
    required this.lyricHighlightPresetColorValue,
    required this.lyricHighlightCustomColorValue,
    required this.lyricFontPresetIndex,
    required this.enableWordByWordLyric,
    this.lyricAuxiliaryMode = AppLyricAuxiliaryMode.translation,
    this.enableReplayGain = false,
    this.enableAutoMix = false,
  });

  final String apiBaseUrl;
  final String? authToken;
  final String? refreshToken;
  final int? tokenExpiresAt;
  final AppOnlineAudioQuality wifiQualityPreference;
  final AppOnlineAudioQuality cellularQualityPreference;
  final String? lastSelectedQualityName;
  final bool enableDesktopLyric;
  final bool enableDesktopLyricLock;
  final AppLyricHighlightMode lyricHighlightMode;
  final int lyricHighlightPresetColorValue;
  final int? lyricHighlightCustomColorValue;
  final int lyricFontPresetIndex;
  final bool enableWordByWordLyric;
  final AppLyricAuxiliaryMode lyricAuxiliaryMode;
  final bool enableReplayGain;
  final bool enableAutoMix;
}

typedef HeAudioHandlerFetchSongUrl =
    Future<Map<String, dynamic>> Function({
      required String songId,
      required String platform,
      int? quality,
      String? format,
    });

typedef HeAudioHandlerSetAudioSource =
    Future<Duration?> Function(AudioSource source, AudioPlayer player);
typedef HeAudioHandlerPlay = Future<void> Function(AudioPlayer player);
typedef HeAudioHandlerPause = Future<void> Function(AudioPlayer player);
typedef HeAudioHandlerSeek =
    Future<void> Function(Duration position, AudioPlayer player);
typedef HeAudioHandlerPosition = Duration Function(AudioPlayer player);
typedef HeAudioHandlerDispose = Future<void> Function(AudioPlayer player);
typedef HeAudioHandlerStartVisualizer =
    Future<void> Function(AudioPlayer player);
typedef HeAudioHandlerStopVisualizer =
    Future<void> Function(AudioPlayer player);
typedef HeAudioHandlerVisualizerFftStream =
    Stream<VisualizerFftCapture> Function(AudioPlayer player);
typedef HeAudioHandlerNow = DateTime Function();
typedef HeAudioHandlerLog = void Function(String message);
typedef HeAudioHandlerCreateCachingSource =
    LockCachingAudioSource Function({
      required Uri uri,
      required File cacheFile,
      required MediaItem tag,
      StreamAudioSource? streamSource,
    });
typedef HeAudioHandlerReleaseAudioSource =
    Future<void> Function(AudioSource source, AudioPlayer player);

typedef HeAudioHandlerFetchRadioSongs =
    Future<List<SongInfo>> Function({
      required String id,
      required String platform,
      int pageIndex,
      int pageSize,
    });

typedef HeAudioHandlerFetchLyrics =
    Future<LyricDocument> Function({
      required String trackId,
      String? platform,
      String? localPath,
    });

typedef HeAudioHandlerCreateLyricRepository =
    LyricRepository Function({
      required Dio dio,
      required LyricStore store,
      required DownloadedMusicRepository? downloadedMusicRepository,
      required void Function(String) onWarning,
    });

@visibleForTesting
Future<HeAudioHandlerRuntimeConfig> loadHeAudioHandlerRuntimeConfig({
  AppConfigDataSource? dataSource,
  AppConfigState? initialConfig,
}) async {
  final config =
      initialConfig ?? await (dataSource ?? const AppConfigDataSource()).load();
  return HeAudioHandlerRuntimeConfig(
    apiBaseUrl: config.apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), ''),
    authToken: config.authToken?.trim(),
    refreshToken: config.refreshToken?.trim(),
    tokenExpiresAt: config.tokenExpiresAt,
    wifiQualityPreference: config.wifiOnlineAudioQualityPreference,
    cellularQualityPreference: config.cellularOnlineAudioQualityPreference,
    lastSelectedQualityName: config.lastSelectedOnlineAudioQualityName?.trim(),
    enableDesktopLyric: config.enableDesktopLyric,
    enableDesktopLyricLock: config.enableDesktopLyricLock,
    lyricHighlightMode: config.lyricHighlightMode,
    lyricHighlightPresetColorValue: config.lyricHighlightPreset.color
        .toARGB32(),
    lyricHighlightCustomColorValue: config.lyricHighlightCustomColor,
    lyricFontPresetIndex: config.lyricFontPreset.index,
    enableWordByWordLyric: config.enableWordByWordLyric,
    lyricAuxiliaryMode: config.lyricAuxiliaryMode,
    enableReplayGain: config.enableReplayGain,
    enableAutoMix: config.enableAutoMix,
  );
}

@visibleForTesting
bool shouldRefreshRemotePlaybackUrl(AudioTrack track) {
  final localPath = track.path?.trim() ?? '';
  if (localPath.isNotEmpty) {
    return false;
  }
  final sourceUrl = track.url.trim();
  final parsedUrl = Uri.tryParse(sourceUrl);
  if (parsedUrl != null && parsedUrl.scheme == 'file') {
    return false;
  }
  final platform = track.platform?.trim() ?? '';
  return platform.isNotEmpty;
}

typedef PlaybackTrackAudioInfo = ({
  String id,
  String? platform,
  PlaybackAudioInfo audio,
});

class HeAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  static const Duration _overlayPositionPeriod = Duration(milliseconds: 33);
  static const Duration _positionStreamPeriod = Duration(milliseconds: 33);
  static const Duration _spectrumProjectionPeriod = Duration(milliseconds: 33);

  HeAudioHandler({
    AudioPlayer? player,
    AudioPlayer Function()? createAutoMixPlayer,
    HeAudioHandlerFetchSongUrl? fetchSongUrlOverride,
    HeAudioHandlerFetchRadioSongs? fetchRadioSongsOverride,
    Future<SongListPage> Function(SongListPagination)?
    fetchSongListPageOverride,
    HeAudioHandlerFetchLyrics? fetchLyricsOverride,
    HeAudioHandlerCreateLyricRepository? createLyricRepository,
    LyricStore? lyricStore,
    HeAudioHandlerSetAudioSource? setAudioSourceOverride,
    HeAudioHandlerPlay? playOverride,
    HeAudioHandlerPause? pauseOverride,
    HeAudioHandlerSeek? seekOverride,
    HeAudioHandlerPosition? positionOverride,
    HeAudioHandlerDispose? disposeOverride,
    HeAudioHandlerStartVisualizer? startVisualizerOverride,
    HeAudioHandlerStopVisualizer? stopVisualizerOverride,
    HeAudioHandlerVisualizerFftStream? visualizerFftStreamOverride,
    HeAudioHandlerNow? nowOverride,
    HeAudioHandlerLog? logOverride,
    DeviceInfoGetter? getDeviceInfoOverride,
    AppConfigDataSource? configDataSourceOverride,
    this.initialConfig,
    NetworkStatusPort? networkStatusPort,
    Random? randomOverride,
    OverlayChannelService? overlayLyricsServiceOverride,
    AudioCacheRuntime? audioCacheRuntime,
    DownloadedMusicRepository? downloadedMusicRepository,
    HeAudioHandlerCreateCachingSource? createCachingSourceOverride,
    HeAudioHandlerReleaseAudioSource? releaseAudioSourceOverride,
  }) : _player = player ?? createHeAudioPlayer(),
       _createAutoMixPlayer = createAutoMixPlayer ?? createHeAudioPlayer,
       _fetchSongUrlOverride = fetchSongUrlOverride,
       _fetchRadioSongsOverride = fetchRadioSongsOverride,
       _fetchSongListPageOverride = fetchSongListPageOverride,
       _fetchLyricsOverride = fetchLyricsOverride,
       _createLyricRepository = createLyricRepository,
       _lyricStore = lyricStore ?? LyricStore.shared,
       _setAudioSourceOverride = setAudioSourceOverride,
       _playOverride = playOverride,
       _pauseOverride = pauseOverride,
       _seekOverride = seekOverride,
       _positionOverride = positionOverride,
       _disposeOverride = disposeOverride,
       _startVisualizerOverride = startVisualizerOverride,
       _stopVisualizerOverride = stopVisualizerOverride,
       _visualizerFftStreamOverride = visualizerFftStreamOverride,
       _now = nowOverride ?? DateTime.now,
       _logOverride = logOverride,
       _getDeviceInfoOverride = getDeviceInfoOverride,
       _configDataSource =
           configDataSourceOverride ?? const AppConfigDataSource(),
       _networkStatusPort = networkStatusPort ?? globalNetworkStatusPort,
       _random = randomOverride ?? Random(),
       _overlayLyricsService =
           overlayLyricsServiceOverride ?? OverlayLyricsService(),
       _audioCacheRuntime = audioCacheRuntime,
       _downloadedMusicRepository = downloadedMusicRepository,
       _createCachingSourceOverride = createCachingSourceOverride,
       _releaseAudioSourceOverride = releaseAudioSourceOverride {
    _appLifecycleListener = AppLifecycleListener(
      onStateChange: _onAppLifecycleChanged,
    );
    _networkConnectionType = _networkStatusPort.lastKnown;
    _networkStatusSubscription = _networkStatusPort.changes.listen(
      (next) {
        _networkStatusEventVersion += 1;
        _handleNetworkStatusChanged(next);
      },
      onError: (_, _) =>
          _logTransition('network.status.failure', _transitionId),
    );
    unawaited(_syncInitialNetworkStatus());
    _primaryPlayers = BehaviorSubject.seeded(_player);
    _bindPrimaryPlayer();
  }

  void _bindPrimaryPlayer() {
    for (final subscription in _playerSubscriptions) {
      unawaited(subscription.cancel());
    }
    _playerSubscriptions.clear();
    final player = _player;
    _playerSubscriptions.add(
      player.playerStateStream.listen((state) {
        _refreshDurationFromPlayer();
        _broadcastPlaybackState();
        _logReadyPlayback(state);
        if (!player.playing) _cancelAutoMix();
        if (state.processingState == ProcessingState.completed) {
          unawaited(_handlePlaybackCompleted(_sourceGeneration));
        }
      }),
    );
    _playerSubscriptions.add(
      player.durationStream.listen((duration) {
        _refreshDuration(duration);
      }),
    );
    _playerSubscriptions.add(
      player.playbackEventStream.listen((_) {
        _refreshDurationFromPlayer();
        _broadcastPlaybackState();
      }),
    );
    _playerSubscriptions.add(
      player.errorStream.listen((error) {
        _cancelAutoMix();
        _handlePlaybackStreamError(error, StackTrace.empty);
      }),
    );
    _playerSubscriptions.add(
      player
          .createPositionStream(
            minPeriod: _overlayPositionPeriod,
            maxPeriod: _overlayPositionPeriod,
          )
          .listen((position) {
            unawaited(_syncOverlayPosition(position));
            unawaited(_refreshNextTrackUrlNearEnd(position));
            _updateAutoMix(position);
          }),
    );
  }

  static const int _fetchSongUrlMaxAttempts = 3;
  static const int _setSourceMaxAttempts = 2;
  static const _automaticAdvanceRetryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 3),
  ];
  static const int _radioQueueCap = 1000;
  static const int _radioFetchMaxAttempts = 3;
  static const Duration _radioFetchBaseDelay = Duration(seconds: 5);
  static const Duration _preloadedPlaybackUrlTtl = Duration(minutes: 8);
  static const Duration _manualSkipDebounce = Duration(milliseconds: 150);
  static const Duration _manualSkipMaxBatch = Duration(milliseconds: 500);
  // 熄屏场景下缩短超时，快速失败以便重试
  static const Duration _radioConnectTimeout = Duration(seconds: 10);
  static const Duration _radioReceiveTimeout = Duration(seconds: 15);
  static const Duration _radioSendTimeout = Duration(seconds: 10);
  static const Duration _preloadRefreshLeadTime = Duration(minutes: 1);

  AudioPlayer _player;
  final AudioPlayer Function() _createAutoMixPlayer;
  late final BehaviorSubject<AudioPlayer> _primaryPlayers;
  final _positionCommits = BehaviorSubject<void>.seeded(null);
  final _playerSubscriptions = <StreamSubscription<Object?>>[];
  bool _enableAutoMix = false;
  double _playbackSpeed = 1;
  final _autoMixVocals = <(LyricRequest, Duration, int, int), VocalMargins>{};
  final _mixProfiles = MixProfileCache();
  final _trackReader = MixTrackReader();
  MixTrackRead? _currentTrackRead;
  bool _mixSpectrumTarget = false;
  _AutoMixCandidate? _autoMixCandidate;
  _AutoMixFade? _autoMixFade;
  final _autoMixCleanup = <Future<void>>{};
  (int, int)? _failedAutoMixTarget;
  final HeAudioHandlerFetchSongUrl? _fetchSongUrlOverride;
  final HeAudioHandlerFetchRadioSongs? _fetchRadioSongsOverride;
  final Future<SongListPage> Function(SongListPagination)?
  _fetchSongListPageOverride;
  final HeAudioHandlerFetchLyrics? _fetchLyricsOverride;
  final HeAudioHandlerCreateLyricRepository? _createLyricRepository;
  final LyricStore _lyricStore;
  final DownloadedMusicRepository? _downloadedMusicRepository;
  final HeAudioHandlerSetAudioSource? _setAudioSourceOverride;
  final HeAudioHandlerPlay? _playOverride;
  final HeAudioHandlerPause? _pauseOverride;
  final HeAudioHandlerSeek? _seekOverride;
  final HeAudioHandlerPosition? _positionOverride;
  final HeAudioHandlerDispose? _disposeOverride;
  final HeAudioHandlerStartVisualizer? _startVisualizerOverride;
  final HeAudioHandlerStopVisualizer? _stopVisualizerOverride;
  final HeAudioHandlerVisualizerFftStream? _visualizerFftStreamOverride;
  final HeAudioHandlerNow _now;
  final HeAudioHandlerLog? _logOverride;
  final DeviceInfoGetter? _getDeviceInfoOverride;
  final AppConfigDataSource _configDataSource;
  final NetworkStatusPort _networkStatusPort;
  final OverlayChannelService _overlayLyricsService;
  final AudioCacheRuntime? _audioCacheRuntime;
  final HeAudioHandlerCreateCachingSource? _createCachingSourceOverride;
  final HeAudioHandlerReleaseAudioSource? _releaseAudioSourceOverride;
  final Random _random;
  late final AppLifecycleListener _appLifecycleListener;
  late final StreamSubscription<NetworkConnectionType>
  _networkStatusSubscription;
  StreamSubscription<dynamic>? _mixingBecomingNoisySubscription;
  bool _mixWithOtherApps = false;
  final StreamController<AudioSpectrumFrame> _spectrumFrameController =
      StreamController<AudioSpectrumFrame>.broadcast();
  final AudioSpectrumProjector _spectrumProjector =
      const AudioSpectrumProjector();
  final Map<AudioSource, _AudioSourceNativeFence> _sourceNativeFences =
      <AudioSource, _AudioSourceNativeFence>{};
  final Set<ResolvedAudioSourcePlan> _activePendingSourcePlans =
      <ResolvedAudioSourcePlan>{};
  final Set<Future<void>> _pendingSourcePlanDisposals = <Future<void>>{};

  StreamSubscription<VisualizerFftCapture>? _visualizerFftSubscription;
  Timer? _spectrumProjectionTimer;
  VisualizerFftCapture? _latestVisualizerFftCapture;
  int? _latestVisualizerSourceGeneration;
  Future<void>? _spectrumCaptureConvergence;
  bool _spectrumCaptureTarget = false;
  bool _spectrumCaptureRunning = false;
  AudioPlayer? _spectrumCapturePlayer;
  bool _spectrumDisposed = false;

  List<AudioTrack> _tracks = const <AudioTrack>[];
  final Map<String, _ResolvedPlaybackUrl> _resolvedPlaybackUrls =
      <String, _ResolvedPlaybackUrl>{};
  final Map<String, _InFlightPlaybackUrl> _inFlightPlaybackUrls =
      <String, _InFlightPlaybackUrl>{};
  final Map<String, int> _playbackUrlVersions = <String, int>{};
  List<int> _shuffleOrder = const <int>[];
  int _shuffleCursor = 0;
  int _committedIndex = 0;
  int? _desiredIndex;
  int? _pendingIndex;
  List<int>? _pendingShuffleOrder;
  int? _pendingShuffleCursor;
  int _sourceGeneration = 0;
  int? _armedSourceGeneration;
  int? _handledCompletionGeneration;
  int? _nearEndPreloadRefreshGeneration;
  int _preloadOrderRevision = 0;
  int _transitionId = 0;
  final Stopwatch _transitionTiming = Stopwatch();
  ({int transitionId, int generation, AudioTrack track, Stopwatch play})?
  _pendingPlaybackTiming;
  Timer? _manualSkipDebounceTimer;
  Timer? _manualSkipMaxBatchTimer;
  Timer? _sleepTimer;
  List<int>? _desiredShuffleOrder;
  int? _desiredShuffleCursor;
  int _desiredDirection = 1;
  bool _manualSkipTargetActive = false;
  DateTime? _sleepTimerDeadline;
  bool _sleepTimerStopAfterCurrent = false;
  bool _sleepTimerWaitingForTrackEnd = false;
  String? _sleepTimerTrackKey;
  int? _sleepTimerSourceGeneration;
  Duration? _duration;
  bool _shuffleEnabled = false;
  bool _singleLoopEnabled = false;
  bool _isRadioMode = false;
  Future<bool>? _radioNextPageFuture;
  String? _radioNextPageRequestKey;
  SongListPagination? _songListPagination;
  SongListPagination? get songListPagination => _songListPagination;
  int _songListQueueVersion = 0;
  Future<bool>? _songListNextPageFuture;
  int? _songListNextPageVersion;
  DateTime? _songListRetryAfter;

  bool get _songListHasMore => _songListPagination?.hasMore == true;
  bool get _atTraversalEnd => _shuffleEnabled
      ? _shuffleCursor >= _shuffleOrder.length - 1
      : _committedIndex >= _tracks.length - 1;
  bool _configRecovered = false;
  Future<void>? _recoveringConfigFuture;
  String? _currentRadioId;
  String? _currentRadioPlatform;
  int? _currentRadioPageIndex;
  StreamSubscription<String?>? _lyricStoreSubscription;
  StreamSubscription<LyricOffsetChange>? _lyricOffsetSubscription;
  int _currentLyricOffset = 0;
  int _lyricOffsetGeneration = 0;

  LyricDocument get _effectiveLyricDocument =>
      _currentLyricDocument.withAdditionalOffset(_currentLyricOffset);
  int _lyricGeneration = 0;
  LyricRequest? _currentLyricRequest;
  LyricDocument _currentLyricDocument = const LyricDocument.empty();
  bool _isLyricLoading = false;
  String? _currentLyricErrorMessage;
  bool _enableDesktopLyric = false;
  bool _enableDesktopLyricLock = false;
  List<MediaControl> _notificationControls = const [];
  Future<void> Function(String)? _onNotificationAction;
  AppLyricHighlightMode _lyricHighlightMode =
      AppConfigState.initial.lyricHighlightMode;
  int _lyricHighlightPresetColorValue = AppLyricHighlightColor.sky.color
      .toARGB32();
  int? _lyricHighlightCustomColorValue;
  int? _autoLyricHighlightColorValue;
  int _lyricFontPresetIndex = 0;
  bool _enableWordByWordLyric = false;
  AppLyricAuxiliaryMode _lyricAuxiliaryMode = AppLyricAuxiliaryMode.translation;
  List<OnlinePlatform> _coverPlatforms = const <OnlinePlatform>[];

  String _apiBaseUrl = AppEnvironment.apiBaseUrl;
  String? _authToken = AppConfigState.initial.authToken;
  int _apiSessionRevision = globalTokenHolder.sessionRevision;
  int _apiPermissionRevision = 0;

  void _invalidateApiSession() {
    _cancelCurrentTrackRead();
    _cancelAutoMixCandidate();
    _apiPermissionRevision++;
    for (final key in {
      ..._resolvedPlaybackUrls.keys,
      ..._inFlightPlaybackUrls.keys,
    }) {
      _invalidatePlaybackUrl(key);
    }
    _inFlightPlaybackUrls.clear();
    if (_apiSessionRevision != globalTokenHolder.sessionRevision) {
      _authToken = globalTokenHolder.accessToken;
    }
    _apiSessionRevision = globalTokenHolder.sessionRevision;
  }

  AppOnlineAudioQuality _wifiQualityPreference = AppOnlineAudioQuality.auto;
  AppOnlineAudioQuality _cellularQualityPreference =
      AppOnlineAudioQuality.mp3320;
  NetworkConnectionType _networkConnectionType = NetworkConnectionType.wifi;
  int _networkStatusEventVersion = 0;
  bool _playIntent = false;
  bool _pausedDuringTransition = false;
  bool _enableReplayGain = false;
  double? _userVolume;
  ({ResolvedAudioSourcePlan plan, double scale})? _installingSourceVolume;
  Future<void>? _volumeUpdate;
  bool _volumeWriteFailed = false;
  _AutomaticAdvance? _automaticAdvance;
  _AutomaticAdvanceTarget? _failedAutomaticAdvanceTarget;
  _PendingPlaybackRecovery? _pendingPlaybackRecovery;
  Future<void>? _playbackRecoveryFuture;
  _CommittedPlaybackSource? _committedPlaybackSource;
  Duration _stoppedPlaybackPosition = Duration.zero;
  String? _lastSelectedQualityName;

  final AppConfigState? initialConfig;

  Future<void> syncConfig({
    required String apiBaseUrl,
    required String? authToken,
    required AppOnlineAudioQuality wifiQualityPreference,
    required AppOnlineAudioQuality cellularQualityPreference,
    required String? lastSelectedQualityName,
    required bool enableDesktopLyric,
    required bool enableDesktopLyricLock,
    required AppLyricHighlightMode lyricHighlightMode,
    required int lyricHighlightPresetColorValue,
    required int? lyricHighlightCustomColorValue,
    required int lyricFontPresetIndex,
    required bool enableWordByWordLyric,
    bool enableReplayGain = false,
    bool enableAutoMix = false,
    AppLyricAuxiliaryMode lyricAuxiliaryMode =
        AppLyricAuxiliaryMode.translation,
  }) async {
    if (_enableAutoMix != enableAutoMix) {
      _enableAutoMix = enableAutoMix;
      if (!enableAutoMix) _cancelAutoMix();
    }
    final replayGainChanged = _enableReplayGain != enableReplayGain;
    _enableReplayGain = enableReplayGain;
    final shouldOpenOverlay = !_enableDesktopLyric && enableDesktopLyric;
    final shouldCloseOverlay = _enableDesktopLyric && !enableDesktopLyric;
    final previousActiveQuality =
        _networkConnectionType == NetworkConnectionType.cellular
        ? _cellularQualityPreference
        : _wifiQualityPreference;
    final previousLastSelectedQualityName = _lastSelectedQualityName;
    final normalizedLastSelectedQualityName = lastSelectedQualityName?.trim();
    final nextActiveQuality =
        _networkConnectionType == NetworkConnectionType.cellular
        ? cellularQualityPreference
        : wifiQualityPreference;
    final shouldRefreshPreload =
        previousActiveQuality != nextActiveQuality ||
        (nextActiveQuality.isAuto &&
            previousLastSelectedQualityName !=
                normalizedLastSelectedQualityName);
    if (shouldRefreshPreload) _cancelAutoMixCandidate();
    if (_apiSessionRevision != globalTokenHolder.sessionRevision ||
        _apiBaseUrl != apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '')) {
      _invalidateApiSession();
    }
    _apiBaseUrl = apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    _authToken = authToken?.trim();
    _wifiQualityPreference = wifiQualityPreference;
    _cellularQualityPreference = cellularQualityPreference;
    _lastSelectedQualityName = normalizedLastSelectedQualityName;
    _enableDesktopLyric = enableDesktopLyric;
    _enableDesktopLyricLock = enableDesktopLyricLock;
    _lyricHighlightMode = lyricHighlightMode;
    _lyricHighlightPresetColorValue = lyricHighlightPresetColorValue;
    _lyricHighlightCustomColorValue = lyricHighlightCustomColorValue;
    _lyricFontPresetIndex = lyricFontPresetIndex;
    _enableWordByWordLyric = enableWordByWordLyric;
    _lyricAuxiliaryMode = lyricAuxiliaryMode;
    _configRecovered = true;
    if (shouldRefreshPreload &&
        _networkConnectionType != NetworkConnectionType.offline &&
        _tracks.isNotEmpty) {
      unawaited(_preloadNextTrackUrl());
    }
    if (replayGainChanged) {
      await _syncSourceVolume();
    }
    if (shouldCloseOverlay) {
      await _overlayLyricsService.close();
    }
    if (shouldOpenOverlay) {
      await _overlayLyricsService.open();
    }
    await _syncOverlayConfig();
    if (_enableDesktopLyric) {
      await _syncOverlayCurrentState();
    }
  }

  Future<void> syncCoverPlatforms(List<OnlinePlatform> platforms) async {
    final previousIds = _coverPlatforms
        .where((item) => item.available)
        .map((item) => item.id)
        .toSet();
    final nextIds = platforms
        .where((item) => item.available)
        .map((item) => item.id)
        .toSet();
    if (previousIds.length != nextIds.length ||
        !previousIds.containsAll(nextIds)) {
      _invalidateApiSession();
    }
    _coverPlatforms = List<OnlinePlatform>.unmodifiable(
      platforms
          .map(
            (item) => OnlinePlatform(
              id: item.id,
              name: item.name,
              shortName: item.shortName,
              status: item.status,
              featureSupportFlag: item.featureSupportFlag,
              imageSizes: item.imageSizes,
            ),
          )
          .toList(growable: false),
    );
  }

  Future<void> syncAutoLyricHighlightColor({
    required String trackId,
    required String? platform,
    required int? colorValue,
  }) async {
    if (_lyricHighlightMode != AppLyricHighlightMode.auto) {
      return;
    }
    final currentTrack = _safeTrack(_committedIndex);
    if (currentTrack == null ||
        currentTrack.id.trim() != trackId.trim() ||
        (currentTrack.platform?.trim() ?? '') != (platform?.trim() ?? '')) {
      return;
    }
    _autoLyricHighlightColorValue = colorValue;
    await _syncOverlayConfig();
  }

  Future<void> setQueueData(
    List<AudioTrack> tracks, {
    int initialIndex = 0,
    bool forceReloadCurrent = false,
    bool deferCurrentSource = false,
    bool isRadioMode = false,
    String? currentRadioId,
    String? currentRadioPlatform,
    int? currentRadioPageIndex,
    SongListPagination? pagination,
  }) async {
    _songListQueueVersion += 1;
    final transitionId = _beginTransition();
    _playIntent = false;
    final previousCurrent = _safeTrack(_committedIndex);
    final stagedTracks = List<AudioTrack>.unmodifiable(tracks);
    final targetIndex = tracks.isEmpty
        ? 0
        : initialIndex.clamp(0, tracks.length - 1).toInt();
    final queueContext = _QueueContext(
      isRadioMode: isRadioMode,
      radioId: _normalizeValue(currentRadioId),
      radioPlatform: _normalizeValue(currentRadioPlatform),
      radioPageIndex: _normalizePageIndex(currentRadioPageIndex),
      pagination: isRadioMode ? null : pagination,
    );
    if (stagedTracks.isEmpty) {
      final hadSleepTimer = _clearSleepTimerState();
      _guardTransition(transitionId);
      _tracks = const <AudioTrack>[];
      _committedIndex = 0;
      _applyQueueContext(queueContext);
      _syncShuffleCursor(0, forceRebuild: true);
      _autoLyricHighlightColorValue = null;
      final committed = _committedPlaybackSource;
      await _player.stop();
      if (transitionId != _transitionId) return;
      if (committed != null) {
        await _disposeCommittedPlaybackSource(committed, needsReload: false);
      }
      if (transitionId != _transitionId) return;
      _committedPlaybackSource = null;
      _installingSourceVolume = null;
      await _syncSourceVolume();
      if (transitionId != _transitionId) return;
      _stoppedPlaybackPosition = Duration.zero;
      _duration = null;
      _clearLyricState();
      queue.add(const <MediaItem>[]);
      _broadcastQueueState();
      _broadcastMediaItem();
      _broadcastPlaybackState();
      if (hadSleepTimer) {
        _broadcastSleepTimerState();
      }
      return;
    }
    if (deferCurrentSource) {
      await _commitQueueWithoutSource(
        stagedTracks,
        targetIndex: targetIndex,
        queueContext: queueContext,
        transitionId: transitionId,
      );
      return;
    }
    final nextCurrent = stagedTracks[targetIndex];
    final sameCurrentTrack =
        previousCurrent != null && _isSameTrack(previousCurrent, nextCurrent);
    // 队列编辑可能改变当前索引，但同一曲目仍应继续使用已装载的音源。
    if (sameCurrentTrack &&
        !forceReloadCurrent &&
        _committedPlaybackSource?.needsReload != true &&
        _player.audioSource != null &&
        _player.processingState != ProcessingState.idle) {
      _guardTransition(transitionId);
      _tracks = stagedTracks;
      _committedIndex = targetIndex;
      final committed = _committedPlaybackSource;
      if (committed != null) {
        committed.transitionId = transitionId;
      }
      _applyQueueContext(queueContext);
      _syncShuffleCursor(_committedIndex, forceRebuild: true);
      queue.add(_tracks.map(_toMediaItem).toList(growable: false));
      _broadcastQueueState();
      _broadcastMediaItem();
      _broadcastPlaybackState();
      _nearEndPreloadRefreshGeneration = null;
      unawaited(_preloadNextTrackUrl());
      await _loadLyricsForCurrentTrack(force: false);
      return;
    }
    try {
      await _loadTrackAt(
        targetIndex,
        autoplay: false,
        transitionId: transitionId,
        sourceTracks: stagedTracks,
        queueContext: queueContext,
        forceShuffleRebuild: true,
        forceUrlRefresh: forceReloadCurrent,
      );
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _broadcastTransitionError(error, transitionId);
      rethrow;
    }
  }

  Future<void> _commitQueueWithoutSource(
    List<AudioTrack> tracks, {
    required int targetIndex,
    required _QueueContext queueContext,
    required int transitionId,
  }) async {
    _guardTransition(transitionId);
    _tracks = tracks;
    _committedIndex = targetIndex;
    _applyQueueContext(queueContext);
    _syncShuffleCursor(_committedIndex, forceRebuild: true);

    await _player.stop();
    _guardTransition(transitionId);
    final committed = _committedPlaybackSource;
    if (committed != null) {
      await _disposeCommittedPlaybackSource(committed, needsReload: false);
    }
    _guardTransition(transitionId);
    _committedPlaybackSource = null;
    _installingSourceVolume = null;
    await _syncSourceVolume();
    _guardTransition(transitionId);
    _stoppedPlaybackPosition = Duration.zero;
    _duration = null;
    _clearLyricState();
    queue.add(_tracks.map(_toMediaItem).toList(growable: false));
    _broadcastQueueState();
    _broadcastMediaItem();
    _broadcastPlaybackState();
  }

  Future<void> replaceCurrentTrack(
    AudioTrack track, {
    String? forcedQualityName,
  }) async {
    if (_tracks.isEmpty) {
      await setQueueData(<AudioTrack>[track], initialIndex: 0);
      return;
    }
    final transitionId = _beginTransition();
    final next = <AudioTrack>[..._tracks];
    next[_committedIndex] = track;
    final resumePosition = _currentPosition;
    final wasPlaying = _player.playing;
    try {
      await _loadTrackAt(
        _committedIndex,
        autoplay: false,
        transitionId: transitionId,
        sourceTracks: List<AudioTrack>.unmodifiable(next),
        forceUrlRefresh: true,
        forcedQualityName: forcedQualityName,
      );
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _broadcastTransitionError(error, transitionId);
      rethrow;
    }
    try {
      _guardTransition(transitionId);
    } on _StaleTransitionException {
      return;
    }
    if (resumePosition > Duration.zero) {
      await _seek(resumePosition);
    }
    if (wasPlaying) {
      _requestPlay(transitionId);
    }
  }

  Future<void> playIndex(int index) async {
    if (_tracks.isEmpty) {
      return;
    }
    _playIntent = true;
    final transitionId = _beginTransition();
    await _ensureRadioNextPageIfNeeded(targetIndex: index);
    try {
      _guardTransition(transitionId);
      final targetIndex = index.clamp(0, _tracks.length - 1).toInt();
      await _loadTrackAt(
        targetIndex,
        autoplay: true,
        transitionId: transitionId,
      );
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _broadcastTransitionError(error, transitionId);
      rethrow;
    }
  }

  Future<void> setSingleLoopMode(bool enabled) async {
    final changed = enabled != _singleLoopEnabled;
    if (changed) {
      _cancelAutoMix();
      _preloadOrderRevision++;
      _nearEndPreloadRefreshGeneration = null;
    }
    _singleLoopEnabled = enabled;
    if (enabled &&
        (_automaticAdvance != null || _failedAutomaticAdvanceTarget != null)) {
      final transitionId = _beginTransition();
      _committedPlaybackSource?.transitionId = transitionId;
    }
    await _player.setLoopMode(enabled ? LoopMode.one : LoopMode.off);
    _broadcastPlaybackState();
    if (changed && !_singleLoopEnabled) unawaited(_preloadNextTrackUrl());
  }

  Future<void> setShuffleModeEnabled(bool enabled) async {
    if (!enabled && !_shuffleEnabled) return;
    if (enabled != _shuffleEnabled) _cancelAutoMix(keepCurrentProfile: true);
    _preloadOrderRevision++;
    _nearEndPreloadRefreshGeneration = null;
    _shuffleEnabled = enabled;
    _syncShuffleCursor(_committedIndex, forceRebuild: true);
    _broadcastQueueState();
    _broadcastPlaybackState();
    unawaited(_preloadNextTrackUrl());
  }

  Future<void> setVolumeValue(double volume) {
    _userVolume = volume;
    return _syncSourceVolume(reportFailure: true);
  }

  double get _effectiveVolume {
    final userVolume = _userVolume ??= _player.volume;
    // AVPlayer and Media3 expose per-player volume in [0, 1]. Positive
    // gain can use headroom below full user volume without touching the OS.
    final scale = _enableReplayGain
        ? _installingSourceVolume?.scale ?? _committedReplayGainScale
        : 1.0;
    final fade = _autoMixFade;
    return (userVolume * scale).clamp(0.0, 1.0) *
        (fade == null ? 1.0 : fade.incomingGain);
  }

  double get _committedReplayGainScale {
    final committed = _committedPlaybackSource;
    if (committed == null ||
        committed.needsReload ||
        committed.playbackSourceLease == null) {
      return 1;
    }
    return committed.replayGain?.scale ?? 1;
  }

  Future<void> _syncSourceVolume({bool reportFailure = false}) {
    final pending = _volumeUpdate;
    if (pending == null &&
        !_volumeWriteFailed &&
        _effectiveVolume == _player.volume) {
      return Future<void>.value();
    }
    // Read the latest source, setting and user volume when each write runs.
    final write = (pending ?? Future<void>.value()).then((_) async {
      final volume = _effectiveVolume;
      if (_volumeWriteFailed || volume != _player.volume) {
        await _player.setVolume(volume);
        _volumeWriteFailed = false;
      }
    });
    late final Future<void> update;
    update = write
        .catchError((Object error, StackTrace _) {
          _volumeWriteFailed = true;
          _logSourceFailure('source.volume.failed', error);
        })
        .whenComplete(() {
          if (identical(_volumeUpdate, update)) _volumeUpdate = null;
        });
    _volumeUpdate = update;
    return reportFailure ? write : update;
  }

  Future<void> setSpeedValue(double speed) async {
    if (speed != _playbackSpeed) _cancelAutoMix(keepCurrentProfile: true);
    _playbackSpeed = speed;
    await _player.setSpeed(speed);
    _broadcastPlaybackState();
  }

  Stream<int?> get queueIndexStream =>
      playbackState.map((state) => state.queueIndex).distinct();

  Stream<({String id, String? platform})?> get locallyDecryptingTrackStream =>
      mediaItem.map((item) {
        final extras = item?.extras;
        if (item == null || extras?[_localDecryptionExtra] != true) return null;
        return (
          id: item.id,
          platform: extras?[mediaItemPlatformExtra] as String?,
        );
      }).distinct();

  // A stopped deck can be reactivated with a new platform ID without a new
  // MediaItem. Observe processing state (not playback position) to rebind it.
  Stream<PlaybackTrackAudioInfo?> get playbackAudioInfoStream =>
      Rx.combineLatest2(
            mediaItem,
            _primaryPlayers.switchMap((player) => player.processingStateStream),
            (item, _) => item,
          )
          .map((item) {
            final source = _committedPlaybackSource;
            final mpv = MpvAudioPlatform.active;
            final player = _player;
            final playerId = player.platformPlayerId;
            if (item == null ||
                source == null ||
                playerId == null ||
                player.processingState == ProcessingState.idle ||
                player.processingState == ProcessingState.loading ||
                !identical(player.audioSource, source.audioSource) ||
                (mpv == null &&
                    (kIsWeb ||
                        !(Platform.isAndroid ||
                            Platform.isIOS ||
                            Platform.isMacOS)))) {
              return null;
            }
            return (
              source: source,
              mpv: mpv,
              player: player,
              playerId: playerId,
              id: item.id,
              trackPlatform: item.extras?[mediaItemPlatformExtra] as String?,
            );
          })
          .distinct()
          .switchMap((selection) {
            if (selection == null) return Stream.value(null);
            final (:source, :mpv, :player, :playerId, :id, :trackPlatform) =
                selection;
            final audioInfo =
                mpv?.watchAudioInfo(playerId) ??
                player
                    .watchNativeAudioTrackFormat(source.audioSource)
                    .map(playbackAudioInfoFromNative);
            return audioInfo
                .map<PlaybackTrackAudioInfo?>((audio) {
                  if (audio == null ||
                      source.needsReload ||
                      !identical(source, _committedPlaybackSource) ||
                      !identical(player.audioSource, source.audioSource) ||
                      player.platformPlayerId != playerId) {
                    return null;
                  }
                  return (id: id, platform: trackPlatform, audio: audio);
                })
                .startWith(null);
          })
          .distinct();

  Stream<bool> get loadingStream => playbackState
      .map(
        (state) =>
            state.processingState == AudioProcessingState.loading ||
            state.processingState == AudioProcessingState.buffering,
      )
      .distinct();

  Stream<bool> get completedStream => playbackState
      .map((state) => state.processingState == AudioProcessingState.completed)
      .distinct();

  Stream<bool> get playingStream =>
      playbackState.map((state) => state.playing).distinct();

  Stream<Duration?> get durationStream =>
      _primaryPlayers.switchMap((player) => player.durationStream);

  // Treat ticks only as notifications: a queued tick from the outgoing deck
  // must not publish its position after the incoming deck is committed.
  Stream<Duration> get positionStream => Rx.merge<void>([
    _primaryPlayers.switchMap(
      (player) => player
          .createPositionStream(
            minPeriod: _positionStreamPeriod,
            maxPeriod: _positionStreamPeriod,
          )
          .map((_) {}),
    ),
    _positionCommits.stream,
  ]).mapNotNull((_) => _committedPosition).distinct();

  Duration? get _committedPosition =>
      _tracks.isNotEmpty &&
          _committedPlaybackSource?.generation == _sourceGeneration
      ? _player.position
      : null;

  Duration? committedPositionForIndex(int index) =>
      index == _committedIndex ? _committedPosition : null;

  /// Uses only the active local file or the file playback is already caching.
  /// In particular, a streaming URI and a partially written cache are never read.
  Future<Uri?> songMapFile(LyricRequest track) async {
    final committed = _committedPlaybackSource;
    if (_committedPosition == null ||
        _committedIndex < 0 ||
        _committedIndex >= _tracks.length) {
      return null;
    }
    final active = _tracks[_committedIndex];
    if (active.id != track.trackId ||
        active.platform != track.platform ||
        active.path != track.localPath) {
      return null;
    }
    final source = _player.audioSource;
    try {
      final uri = switch (source) {
        LockCachingAudioSource() => (await source.completedFile).uri,
        UriAudioSource(:final uri) when uri.isScheme('file') => uri,
        _ => null,
      };
      return identical(committed, _committedPlaybackSource) &&
              committed?.generation == _sourceGeneration &&
              identical(source, _player.audioSource)
          ? uri
          : null;
    } catch (_) {
      return null;
    }
  }

  Stream<Duration> get bufferedPositionStream =>
      playbackState.map((state) => state.bufferedPosition).distinct();

  Stream<AudioSpectrumFrame> get spectrumFrameStream =>
      _spectrumFrameController.stream;

  SleepTimerState get currentSleepTimerState => SleepTimerState(
    deadline: _sleepTimerDeadline,
    stopAfterCurrent: _sleepTimerStopAfterCurrent,
    waitingForTrackEnd: _sleepTimerWaitingForTrackEnd,
  );

  Future<void> startSpectrumCapture() => _setSpectrumCaptureTarget(true);

  Future<void> stopSpectrumCapture() => _setSpectrumCaptureTarget(false);

  Future<void> setSleepTimer(
    Duration duration, {
    required bool stopAfterCurrent,
  }) async {
    if (duration <= Duration.zero) {
      await cancelSleepTimer();
      return;
    }
    _sleepTimer?.cancel();
    _sleepTimerDeadline = _now().add(duration);
    _sleepTimerStopAfterCurrent = stopAfterCurrent;
    _sleepTimerWaitingForTrackEnd = false;
    _sleepTimerTrackKey = null;
    _sleepTimerSourceGeneration = null;
    _sleepTimer = Timer(duration, () {
      unawaited(_handleSleepTimerExpired());
    });
    _broadcastSleepTimerState();
  }

  Future<void> cancelSleepTimer() async {
    _clearSleepTimerState();
    _broadcastSleepTimerState();
  }

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    switch (name) {
      case AudioSleepTimerActions.set:
        final durationMs = extras?[AudioSleepTimerFields.durationMs];
        if (durationMs is! int) {
          return currentSleepTimerState.toCustomEvent();
        }
        await setSleepTimer(
          Duration(milliseconds: durationMs),
          stopAfterCurrent:
              extras?[AudioSleepTimerFields.stopAfterCurrent] == true,
        );
        return currentSleepTimerState.toCustomEvent();
      case AudioSleepTimerActions.cancel:
        await cancelSleepTimer();
        return currentSleepTimerState.toCustomEvent();
      default:
        final action = _onNotificationAction;
        if (action != null &&
            _notificationControls.any((control) {
              final custom = control.customAction;
              return custom != null &&
                  custom.name == name &&
                  mapEquals(custom.extras, extras);
            })) {
          await action(name);
          return null;
        }
        return super.customAction(name, extras);
    }
  }

  void setNotificationControls(
    List<MediaControl> controls, {
    Future<void> Function(String)? onAction,
  }) {
    _onNotificationAction = onAction;
    // MediaControl equality does not include custom action names or extras.
    if (listEquals(_notificationControls, controls) &&
        controls.indexed.every(
          (entry) =>
              _notificationControls[entry.$1].customAction ==
              entry.$2.customAction,
        )) {
      return;
    }
    _notificationControls = List.unmodifiable(controls);
    _broadcastPlaybackState();
  }

  @visibleForTesting
  Future<void> expireSleepTimerForTesting() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    return _handleSleepTimerExpired();
  }

  Future<void> _handleSleepTimerExpired() async {
    if (_sleepTimerDeadline == null) {
      return;
    }
    _sleepTimer = null;
    if (_sleepTimerStopAfterCurrent) {
      final current = _safeTrack(_committedIndex);
      final generation = _armedSourceGeneration ?? _sourceGeneration;
      if (current != null &&
          generation > 0 &&
          _handledCompletionGeneration != generation) {
        _sleepTimerWaitingForTrackEnd = true;
        _sleepTimerTrackKey = _trackCacheKey(current);
        _sleepTimerSourceGeneration = generation;
        _broadcastSleepTimerState();
        return;
      }
    }
    await _pausePlaybackForSleepTimer();
  }

  Future<void> _pausePlaybackForSleepTimer() async {
    final transitionId = _beginTransition(clearExpiredSleepTimer: false);
    _committedPlaybackSource?.transitionId = transitionId;
    _playIntent = false;
    try {
      await _pausePlayer();
    } catch (error) {
      _logSleepTimerFailure('sleep.timer.pause.failed', error);
    } finally {
      _clearSleepTimerState();
      _broadcastPlaybackState();
      _broadcastSleepTimerState();
      _logTransition('sleep.timer.stopped', transitionId);
    }
  }

  bool _shouldStopAfterCurrentForSleepTimer(int generation) {
    if (!_sleepTimerStopAfterCurrent || !_sleepTimerWaitingForTrackEnd) {
      return false;
    }
    if (generation != _sleepTimerSourceGeneration) {
      return false;
    }
    final current = _safeTrack(_committedIndex);
    return current != null && _sleepTimerTrackKey == _trackCacheKey(current);
  }

  bool _clearSleepTimerState() {
    final hadState =
        _sleepTimer != null ||
        _sleepTimerDeadline != null ||
        _sleepTimerStopAfterCurrent ||
        _sleepTimerWaitingForTrackEnd ||
        _sleepTimerTrackKey != null ||
        _sleepTimerSourceGeneration != null;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerDeadline = null;
    _sleepTimerStopAfterCurrent = false;
    _sleepTimerWaitingForTrackEnd = false;
    _sleepTimerTrackKey = null;
    _sleepTimerSourceGeneration = null;
    return hadState;
  }

  void _clearExpiredSleepTimerAfterTransition() {
    if (!_sleepTimerWaitingForTrackEnd) {
      return;
    }
    _clearSleepTimerState();
    _broadcastSleepTimerState();
  }

  Future<void> _setSpectrumCaptureTarget(bool target) {
    if (target && _spectrumDisposed) {
      return Future<void>.error(StateError('HeAudioHandler 已释放，无法启动频谱捕获。'));
    }
    _spectrumCaptureTarget = target;
    return _ensureSpectrumCaptureConvergence();
  }

  Future<void> _ensureSpectrumCaptureConvergence() {
    final activeConvergence = _spectrumCaptureConvergence;
    if (activeConvergence != null) {
      // 平台调用刚完成时目标仍可能变化；旧 Future 完成后必须再次核对最终目标。
      return activeConvergence.then((_) => _ensureSpectrumCaptureConvergence());
    }
    if (_spectrumCaptureIsCurrent) {
      return Future<void>.value();
    }

    late final Future<void> trackedConvergence;
    trackedConvergence = _convergeSpectrumCapture().whenComplete(() {
      if (identical(_spectrumCaptureConvergence, trackedConvergence)) {
        _spectrumCaptureConvergence = null;
      }
    });
    _spectrumCaptureConvergence = trackedConvergence;
    return trackedConvergence;
  }

  bool get _spectrumCaptureIsCurrent =>
      _spectrumCaptureRunning ==
          (_spectrumCaptureTarget || _mixSpectrumTarget) &&
      (!_spectrumCaptureRunning || identical(_spectrumCapturePlayer, _player));

  Future<void> _convergeSpectrumCapture() async {
    while (!_spectrumCaptureIsCurrent) {
      if (_spectrumCaptureRunning) {
        await _stopSpectrumCaptureInternal();
      } else {
        await _startSpectrumCaptureInternal();
      }
    }
  }

  Future<void> _startSpectrumCaptureInternal() async {
    final player = _player;
    final captureGeneration = _sourceGeneration;
    final fftStream =
        _visualizerFftStreamOverride?.call(player) ??
        player.visualizerFftStream;
    _visualizerFftSubscription = fftStream.listen(
      (capture) => _acceptVisualizerFftCapture(capture, captureGeneration),
      onError: (Object error, StackTrace stackTrace) {
        _logSpectrumFailure('spectrum.stream.error', error);
      },
    );

    try {
      final override = _startVisualizerOverride;
      if (override != null) {
        await override(player);
      } else {
        await player.startVisualizer(
          enableWaveform: false,
          enableFft: true,
          captureRate: 30000,
          captureSize: 1024,
        );
      }
    } catch (error) {
      _spectrumCaptureTarget = false;
      _mixSpectrumTarget = false;
      await _clearSpectrumCaptureResources();
      _logSpectrumFailure('spectrum.start.failed', error);
      rethrow;
    }

    _spectrumCapturePlayer = player;
    _spectrumCaptureRunning = true;
    _spectrumProjectionTimer = Timer.periodic(
      _spectrumProjectionPeriod,
      (_) => _projectLatestSpectrumFrame(),
    );
  }

  Future<void> _stopSpectrumCaptureInternal() async {
    final player = _spectrumCapturePlayer!;
    _spectrumCapturePlayer = null;
    _spectrumCaptureRunning = false;
    await _clearSpectrumCaptureResources();
    try {
      final override = _stopVisualizerOverride;
      if (override != null) {
        await override(player);
      } else {
        await player.stopVisualizer();
      }
    } catch (error) {
      _logSpectrumFailure('spectrum.stop.failed', error);
      rethrow;
    }
  }

  void _acceptVisualizerFftCapture(
    VisualizerFftCapture capture,
    int captureGeneration,
  ) {
    if (_spectrumDisposed || captureGeneration != _sourceGeneration) {
      return;
    }
    _autoMixCandidate?.beats.add(_currentPosition, capture);
    if (!_spectrumCaptureTarget) return;
    _latestVisualizerFftCapture = capture;
    _latestVisualizerSourceGeneration = captureGeneration;
  }

  void _projectLatestSpectrumFrame() {
    final capture = _latestVisualizerFftCapture;
    final generation = _latestVisualizerSourceGeneration;
    _latestVisualizerFftCapture = null;
    _latestVisualizerSourceGeneration = null;
    if (!_spectrumCaptureRunning ||
        capture == null ||
        generation != _sourceGeneration) {
      return;
    }

    try {
      final frame = _spectrumProjector.project(
        binCount: capture.length,
        magnitudeAt: capture.getMagnitude,
      );
      if (_spectrumCaptureRunning &&
          generation == _sourceGeneration &&
          !_spectrumFrameController.isClosed) {
        _spectrumFrameController.add(frame);
      }
    } catch (error) {
      _logSpectrumFailure('spectrum.project.failed', error);
    }
  }

  Future<void> _clearSpectrumCaptureResources() async {
    _spectrumProjectionTimer?.cancel();
    _spectrumProjectionTimer = null;
    _latestVisualizerFftCapture = null;
    _latestVisualizerSourceGeneration = null;
    final subscription = _visualizerFftSubscription;
    _visualizerFftSubscription = null;
    await subscription?.cancel();
  }

  @override
  Future<void> play() async {
    _playIntent = true;
    _pausedDuringTransition = false;
    if (_automaticAdvance != null) return;
    if (_failedAutomaticAdvanceTarget != null ||
        _pendingPlaybackRecovery != null) {
      await retryCurrentPlayback();
      return;
    }
    if (_committedPlaybackSource == null && _tracks.isNotEmpty) {
      final transitionId = _beginTransition();
      try {
        await _loadTrackAt(
          _committedIndex,
          autoplay: true,
          transitionId: transitionId,
        );
      } on _StaleTransitionException {
        return;
      } catch (error) {
        _broadcastTransitionError(error, transitionId);
        rethrow;
      }
      return;
    }
    if (_committedPlaybackSource?.needsReload == true) {
      await _reloadStoppedPlaybackSource();
      return;
    }
    if ((_committedPlaybackSource?.requiresNetwork ?? false) &&
        _networkConnectionType == NetworkConnectionType.offline) {
      _rememberCurrentPlaybackRecovery();
      _broadcastTransitionError(
        const _NetworkUnavailableException(),
        _transitionId,
      );
      return;
    }
    _requestPlay(_transitionId);
  }

  @override
  Future<void> pause() async {
    final cancelledAdvance = _automaticAdvance != null;
    if (cancelledAdvance) {
      final transitionId = _beginTransition();
      _committedPlaybackSource?.transitionId = transitionId;
    }
    _playIntent = false;
    _pausedDuringTransition = true;
    _pendingPlaybackTiming = null;
    await _pausePlayer();
    if (cancelledAdvance) _broadcastPlaybackState();
    if (_sleepTimerWaitingForTrackEnd) {
      _clearSleepTimerState();
      _broadcastSleepTimerState();
    }
  }

  @override
  Future<void> stop() async {
    _playIntent = false;
    final hadSleepTimer = _clearSleepTimerState();
    _stoppedPlaybackPosition = _currentPosition;
    final committed = _committedPlaybackSource;
    final transitionId = _beginTransition();
    await _player.stop();
    if (transitionId != _transitionId ||
        !identical(committed, _committedPlaybackSource)) {
      return;
    }
    if (committed != null && !committed.canRetainOnStop) {
      await _disposeCommittedPlaybackSource(committed, needsReload: true);
    } else if (committed != null) {
      committed.transitionId = _transitionId;
      if (committed.cacheLease?.publication ==
          AudioCachePublication.published) {
        committed.requiresNetwork = false;
      }
    }
    _broadcastPlaybackState();
    if (hadSleepTimer) {
      _broadcastSleepTimerState();
    }
  }

  @override
  Future<void> seek(Duration position) => _seek(position);

  @override
  Future<void> skipToNext() async {
    if (_tracks.isEmpty) {
      return;
    }
    _playIntent = true;
    if (_songListHasMore && _atTraversalEnd) {
      _cancelManualIntent(clearDesired: true);
      final transitionId = _beginTransition(cancelManualIntent: false);
      _manualSkipTargetActive = true;
      _broadcastManualSkipTarget(transitionId: transitionId, targetIndex: null);
      unawaited(_playNextSongListTrack(transitionId));
      return;
    }
    if (_isRadioMode && _committedIndex >= _tracks.length - 1) {
      _cancelManualIntent(clearDesired: true);
      final transitionId = _beginTransition(cancelManualIntent: false);
      _manualSkipTargetActive = true;
      _broadcastManualSkipTarget(transitionId: transitionId, targetIndex: null);
      unawaited(_playNextRadioTrack(transitionId, manual: true));
      return;
    }
    _scheduleManualSkip(1);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_tracks.isEmpty) {
      return;
    }
    _playIntent = true;
    _scheduleManualSkip(-1);
  }

  @override
  Future<void> skipToQueueItem(int index) => playIndex(index);

  void _scheduleManualSkip(int direction) {
    final transitionId = _beginTransition(
      cancelManualIntent: false,
      preservePending: true,
    );
    _desiredDirection = direction;
    if (_shuffleEnabled) {
      _advanceDesiredShuffle(direction);
    } else {
      final baseIndex = _desiredIndex ?? _pendingIndex ?? _committedIndex;
      _desiredIndex = direction > 0
          ? (baseIndex + 1) % _tracks.length
          : (baseIndex - 1 + _tracks.length) % _tracks.length;
    }
    _manualSkipTargetActive = true;
    _broadcastManualSkipTarget(
      transitionId: transitionId,
      targetIndex: _desiredIndex,
    );
    _pendingIndex = null;
    _pendingShuffleOrder = null;
    _pendingShuffleCursor = null;
    _manualSkipDebounceTimer?.cancel();
    _manualSkipDebounceTimer = Timer(
      _manualSkipDebounce,
      () => _flushManualIntent(transitionId),
    );
    _manualSkipMaxBatchTimer ??= Timer(
      _manualSkipMaxBatch,
      () => _flushManualIntent(_transitionId),
    );
    _logTransition('manual.intent', transitionId);
  }

  void _advanceDesiredShuffle(int direction) {
    if (_desiredShuffleOrder == null || _desiredShuffleCursor == null) {
      if (_pendingShuffleOrder != null && _pendingShuffleCursor != null) {
        _desiredShuffleOrder = <int>[..._pendingShuffleOrder!];
        _desiredShuffleCursor = _pendingShuffleCursor;
      } else {
        _syncShuffleCursor(_committedIndex);
        _desiredShuffleOrder = <int>[..._shuffleOrder];
        _desiredShuffleCursor = _shuffleCursor;
      }
    }
    var order = _desiredShuffleOrder!;
    var cursor = _desiredShuffleCursor!;
    if (direction > 0) {
      if (cursor >= order.length - 1) {
        order = _createShuffleOrder(order[cursor]);
        cursor = order.length <= 1 ? 0 : 1;
      } else {
        cursor += 1;
      }
    } else {
      cursor = cursor <= 0 ? order.length - 1 : cursor - 1;
    }
    _desiredShuffleOrder = order;
    _desiredShuffleCursor = cursor;
    _desiredIndex = order[cursor];
  }

  void _flushManualIntent(int transitionId) {
    if (transitionId != _transitionId || _desiredIndex == null) {
      return;
    }
    _manualSkipDebounceTimer?.cancel();
    _manualSkipMaxBatchTimer?.cancel();
    _manualSkipDebounceTimer = null;
    _manualSkipMaxBatchTimer = null;
    final targetIndex = _desiredIndex!;
    final shuffleOrder = _desiredShuffleOrder == null
        ? null
        : <int>[..._desiredShuffleOrder!];
    final shuffleCursor = _desiredShuffleCursor;
    final direction = _desiredDirection;
    unawaited(
      _executeManualIntent(
        targetIndex,
        transitionId: transitionId,
        direction: direction,
        shuffleOrder: shuffleOrder,
        shuffleCursor: shuffleCursor,
      ),
    );
  }

  Future<void> _executeManualIntent(
    int targetIndex, {
    required int transitionId,
    required int direction,
    required List<int>? shuffleOrder,
    required int? shuffleCursor,
  }) async {
    try {
      await _loadTrackAt(
        targetIndex,
        autoplay: true,
        transitionId: transitionId,
        shuffleOrder: shuffleOrder,
        shuffleCursor: shuffleCursor,
      );
    } on _StaleTransitionException {
      return;
    } catch (error) {
      if (direction > 0 &&
          _classifyPlaybackError(error) ==
              _PlaybackFailureCategory.trackUnavailable) {
        try {
          await _playNextAvailableFrom(targetIndex, transitionId);
          return;
        } on _StaleTransitionException {
          return;
        } catch (nextError) {
          _clearManualSkipTarget(transitionId);
          _broadcastTransitionError(nextError, transitionId);
          return;
        }
      }
      _clearManualSkipTarget(transitionId);
      _broadcastTransitionError(error, transitionId);
    }
  }

  void _cancelManualIntent({required bool clearDesired}) {
    final hadActiveTarget = _manualSkipTargetActive;
    _manualSkipDebounceTimer?.cancel();
    _manualSkipMaxBatchTimer?.cancel();
    _manualSkipDebounceTimer = null;
    _manualSkipMaxBatchTimer = null;
    if (clearDesired) {
      _desiredIndex = null;
      _desiredShuffleOrder = null;
      _desiredShuffleCursor = null;
    }
    _manualSkipTargetActive = false;
    if (hadActiveTarget) {
      _broadcastManualSkipTarget(
        transitionId: _transitionId,
        targetIndex: null,
        cleared: true,
      );
    }
  }

  Future<void> _playNextRadioTrack(
    int transitionId, {
    bool manual = false,
    _AutomaticAdvance? automaticAdvance,
  }) async {
    try {
      while (_committedIndex + 1 >= _tracks.length) {
        try {
          await _ensureRadioNextPageAppended();
          break;
        } on _NetworkUnavailableException {
          if (automaticAdvance == null) rethrow;
          while (_networkConnectionType == NetworkConnectionType.offline) {
            _guardTransition(transitionId);
            await automaticAdvance.wait();
          }
          _guardTransition(transitionId);
        }
      }
      _guardTransition(transitionId);
      final targetIndex = _committedIndex + 1;
      if (_tracks.length <= targetIndex) {
        if (manual) {
          _clearManualSkipTarget(transitionId);
        }
        return;
      }
      if (manual) {
        _broadcastManualSkipTarget(
          transitionId: transitionId,
          targetIndex: targetIndex,
        );
      }
      await _loadNextTrackAt(
        targetIndex,
        transitionId: transitionId,
        automaticAdvance: automaticAdvance,
      );
    } on _StaleTransitionException {
      return;
    } catch (error) {
      if (automaticAdvance != null) rethrow;
      if (manual) {
        _clearManualSkipTarget(transitionId);
      }
      _broadcastTransitionError(error, transitionId);
    }
  }

  Future<void> setMixWithOtherApps(bool enabled) async {
    if (_mixWithOtherApps == enabled) return;
    _mixWithOtherApps = enabled;
    if (!Platform.isAndroid && !Platform.isIOS) return;

    if (Platform.isAndroid) {
      // just_audio normally requests media focus on every play. Keep its
      // interruption handling enabled, but skip the request while mixing.
      final activateSession = !enabled;
      _player.handleAudioSessionActivation = activateSession;
      _autoMixCandidate?.player.handleAudioSessionActivation = activateSession;
      _autoMixFade?.player.handleAudioSessionActivation = activateSession;
      if (enabled) {
        _mixingBecomingNoisySubscription = const EventChannel(
          'com.hemusic/playback_becoming_noisy',
        ).receiveBroadcastStream().listen((_) => unawaited(pause()));
      } else {
        unawaited(_mixingBecomingNoisySubscription?.cancel());
        _mixingBecomingNoisySubscription = null;
      }
      final session = await AudioSession.instance;
      if (enabled) {
        await session.setActive(false);
      } else if (_player.playing && !await session.setActive(true)) {
        if (!_mixWithOtherApps) await pause();
      }
    } else {
      final session = await AudioSession.instance;
      await session.configure(
        const AudioSessionConfiguration.music().copyWith(
          avAudioSessionCategoryOptions: enabled
              ? AVAudioSessionCategoryOptions.mixWithOthers
              : AVAudioSessionCategoryOptions.none,
        ),
      );
    }
  }

  Future<void> disposeHandler() async {
    _playIntent = false;
    await _mixingBecomingNoisySubscription?.cancel();
    _songListQueueVersion += 1;
    _lyricGeneration++;
    await _lyricStoreSubscription?.cancel();
    _lyricStoreSubscription = null;
    await _lyricOffsetSubscription?.cancel();
    _lyricOffsetSubscription = null;
    _beginTransition();
    _clearSleepTimerState();
    _appLifecycleListener.dispose();
    await _networkStatusSubscription.cancel();
    for (final subscription in _playerSubscriptions) {
      await subscription.cancel();
    }
    await _primaryPlayers.close();
    await _positionCommits.close();
    await Future.wait(_autoMixCleanup.toList());
    _spectrumDisposed = true;
    _spectrumCaptureTarget = false;
    try {
      await _setSpectrumCaptureTarget(false);
    } catch (_) {
      // 停止失败已记录；仍需继续释放播放器及本地流资源。
    }
    await _clearSpectrumCaptureResources();
    await _spectrumFrameController.close();
    try {
      await _player.stop();
      await _player.clearAudioSources();
    } catch (error) {
      _logSourceFailure('source.dispose.stop_failed', error);
    }
    await _awaitPendingSourcePlanDisposals();
    await _releaseCommittedPlaybackSource(needsReload: false);
    _committedPlaybackSource = null;
    final override = _disposeOverride;
    if (override != null) {
      await override(_player);
      return;
    }
    await _player.dispose();
  }

  Future<void> _loadTrackAt(
    int index, {
    required bool autoplay,
    required int transitionId,
    List<AudioTrack>? sourceTracks,
    _QueueContext? queueContext,
    List<int>? shuffleOrder,
    int? shuffleCursor,
    bool forceShuffleRebuild = false,
    bool forceUrlRefresh = false,
    String? forcedQualityName,
    _FrozenPlaybackRequest? frozenRequestOverride,
    _ResolvedPlaybackUrl? resolvedPayloadOverride,
    bool disableCacheLookup = false,
    bool disableCacheWrite = false,
    bool allowRemoteUrlRetry = true,
  }) async {
    final originalQueue = _tracks;
    final candidateTracks = sourceTracks ?? originalQueue;
    final track = index < 0 || index >= candidateTracks.length
        ? null
        : candidateTracks[index];
    if (track == null) {
      return;
    }
    _guardTransition(transitionId);
    _pendingIndex = index;
    _pendingShuffleOrder = shuffleOrder == null ? null : <int>[...shuffleOrder];
    _pendingShuffleCursor = shuffleCursor;
    _logTransition('load.resolve.start', transitionId, track: track);
    try {
      final frozenRequest =
          frozenRequestOverride ??
          await _freezePlaybackRequest(
            track,
            forcedQualityName: forcedQualityName,
          );
      _guardTransition(transitionId);
      var payload = resolvedPayloadOverride;
      var skipCacheLookup = disableCacheLookup;
      var writeDisabled = disableCacheWrite;
      var refreshPayload = forceUrlRefresh && payload == null;
      var remoteSetAttempts = 0;
      var cachePlainReloadAttempted = false;
      while (true) {
        final resolveTiming = Stopwatch()..start();
        final prepared = await _planPlaybackSource(
          frozenRequest,
          resolvedPayload: payload,
          forceUrlRefresh: refreshPayload,
          skipCacheLookup: skipCacheLookup,
          disableCacheWrite: writeDisabled,
        );
        _logTransition(
          'load.resolve.success',
          transitionId,
          track: track,
          elapsed: resolveTiming.elapsed,
          detail: prepared.plan.kind.name,
        );
        payload = prepared.remotePayload ?? payload;
        refreshPayload = false;
        try {
          _guardTransition(transitionId);
        } on _StaleTransitionException {
          await prepared.plan.dispose();
          rethrow;
        }
        final isManagedRemote = prepared.request.resolvesRemoteUrl;
        if (isManagedRemote) {
          remoteSetAttempts += 1;
        }
        try {
          final generation = ++_sourceGeneration;
          _latestVisualizerFftCapture = null;
          _latestVisualizerSourceGeneration = null;
          _logTransition(
            'load.source.start',
            transitionId,
            generation: generation,
            track: track,
          );
          await _installPreparedSource(
            prepared,
            autoplay: autoplay,
            index: index,
            sourceTracks: candidateTracks,
            originalQueue: originalQueue,
            queueContext: queueContext,
            generation: generation,
            transitionId: transitionId,
            shuffleOrder: shuffleOrder,
            shuffleCursor: shuffleCursor,
            forceShuffleRebuild: forceShuffleRebuild,
          );
          _logTransition(
            'load.source.success',
            transitionId,
            generation: generation,
            track: track,
          );
          await _notifyTrackChanged(prepared.resolvedTrack);
          unawaited(_loadLyricsForCurrentTrack(force: true));
          if (transitionId == _transitionId) unawaited(_preloadNextTrackUrl());
          return;
        } on _StaleTransitionException {
          rethrow;
        } on PlayerInterruptedException {
          throw const _StaleTransitionException();
        } on _CacheCommitRevokedException {
          if (_networkConnectionType == NetworkConnectionType.offline &&
              prepared.request.requiresNetwork) {
            throw const _NetworkUnavailableException();
          }
          skipCacheLookup = true;
          writeDisabled = true;
          payload = prepared.remotePayload;
          remoteSetAttempts = 0;
        } catch (error) {
          _guardTransition(transitionId);
          if (prepared.plan.kind == AudioSourceKind.localCacheHit) {
            await _invalidateCacheEntry(prepared.plan.cacheKey);
            _guardTransition(transitionId);
            if (_networkConnectionType == NetworkConnectionType.offline) {
              throw const _NetworkUnavailableException();
            }
            skipCacheLookup = true;
            payload = null;
            refreshPayload = false;
            remoteSetAttempts = 0;
            continue;
          }
          final cacheTerminal = prepared.cacheCompletion == null
              ? null
              : await prepared.cacheCompletion;
          _guardTransition(transitionId);
          final cacheFailure = cacheTerminal?.failure;
          if (prepared.plan.kind == AudioSourceKind.cachingRemote &&
              (_isCacheWriteFailure(error) ||
                  cacheFailure == LockCachingAudioSourceFailure.fileSystem ||
                  cacheFailure ==
                      LockCachingAudioSourceFailure.unknownContentLength) &&
              !cachePlainReloadAttempted &&
              prepared.remotePayload != null) {
            if (_isStructuralProxyFailure(error)) {
              _audioCacheRuntime?.markWriteUnavailable();
            }
            cachePlainReloadAttempted = true;
            skipCacheLookup = true;
            writeDisabled = true;
            payload = prepared.remotePayload;
            continue;
          }
          final shouldRetryRemote =
              isManagedRemote &&
              allowRemoteUrlRetry &&
              !cachePlainReloadAttempted &&
              remoteSetAttempts < _setSourceMaxAttempts;
          if (!shouldRetryRemote) {
            rethrow;
          }
          final failedUrl = prepared.remotePayload?.url.trim() ?? '';
          final nextPayload = await _resolvePlaybackUrl(
            prepared.request,
            forceRefresh: true,
          );
          _guardTransition(transitionId);
          if (nextPayload.url.trim() == failedUrl) {
            // Retrying the same URL would hide the player's original failure.
            rethrow;
          }
          payload = nextPayload;
          skipCacheLookup = true;
        }
      }
    } finally {
      if (transitionId == _transitionId) {
        _pendingIndex = null;
        _pendingShuffleOrder = null;
        _pendingShuffleCursor = null;
      }
    }
  }

  Future<void> _installPreparedSource(
    _PreparedPlaybackSource prepared, {
    required bool autoplay,
    required int index,
    required List<AudioTrack> sourceTracks,
    required List<AudioTrack> originalQueue,
    required _QueueContext? queueContext,
    required int generation,
    required int transitionId,
    required List<int>? shuffleOrder,
    required int? shuffleCursor,
    required bool forceShuffleRebuild,
  }) async {
    final currentTrack = _safeTrack(_committedIndex);
    final deferredPosition =
        _committedPlaybackSource == null &&
            currentTrack != null &&
            _isSameTrack(currentTrack, sourceTracks[index])
        ? _stoppedPlaybackPosition
        : Duration.zero;
    PlaybackSourceLease? transferredLease;
    _activePendingSourcePlans.add(prepared.plan);
    // just_audio can play a replacement before load completes. If gain could
    // differ, stay muted until the newest source is committed or detached.
    final nextScale = prepared.plan.replayGain?.scale ?? 1.0;
    final shouldMute =
        (_installingSourceVolume?.scale ?? 1) != 1 ||
        _committedReplayGainScale != 1 ||
        nextScale != 1;
    _installingSourceVolume = (plan: prepared.plan, scale: shouldMute ? 0 : 1);
    try {
      await _syncSourceVolume();
      _guardTransition(transitionId);
      Duration? initialDuration;
      final previous = _committedPlaybackSource;
      final nativeTiming = Stopwatch()..start();
      var nativeReady = false;
      try {
        final setFuture = _setAudioSource(prepared.plan.source);
        _sourceNativeFences[prepared.plan.source]?.bind(_player, setFuture);
        initialDuration = await setFuture;
        nativeReady = true;
      } finally {
        _logTransition(
          nativeReady
              ? 'load.source.native_ready'
              : 'load.source.native_failed',
          transitionId,
          generation: generation,
          track: prepared.resolvedTrack,
          elapsed: nativeTiming.elapsed,
          detail: prepared.plan.kind.name,
        );
        if (previous != null && identical(_committedPlaybackSource, previous)) {
          await _disposeCommittedPlaybackSource(previous, needsReload: true);
        }
      }
      _guardTransition(transitionId);
      transferredLease = await prepared.plan.commit(generation);
      if (transferredLease == null) {
        throw const _CacheCommitRevokedException();
      }
      try {
        _guardTransition(transitionId);
        _installingSourceVolume = (plan: prepared.plan, scale: nextScale);
        await _syncSourceVolume();
        _guardTransition(transitionId);
      } on _StaleTransitionException {
        await transferredLease.dispose();
        rethrow;
      }
      final committed = _makeCommittedPlaybackSource(
        prepared,
        transferredLease,
        transitionId: transitionId,
        generation: generation,
      );
      _committedPlaybackSource = committed;
      _installingSourceVolume = null;
      _stoppedPlaybackPosition = Duration.zero;
      _commitLoadedTrack(
        index: index,
        resolved: prepared.resolvedTrack,
        sourceTracks: sourceTracks,
        originalQueue: originalQueue,
        queueContext: queueContext,
        generation: generation,
        initialDuration: initialDuration,
        shuffleOrder: shuffleOrder,
        shuffleCursor: shuffleCursor,
        forceShuffleRebuild: forceShuffleRebuild,
      );
      if (deferredPosition > Duration.zero) {
        await _seek(deferredPosition);
        _guardTransition(transitionId);
      }
      if (autoplay && !_pausedDuringTransition) {
        _pendingPlaybackTiming = (
          transitionId: transitionId,
          generation: generation,
          track: prepared.resolvedTrack,
          play: Stopwatch()..start(),
        );
        _requestPlay(transitionId);
        _logReadyPlayback(_player.playerState);
      }
      await _watchCommittedSource(prepared, committed);
    } finally {
      _activePendingSourcePlans.remove(prepared.plan);
      await prepared.plan.dispose();
      if (identical(_installingSourceVolume?.plan, prepared.plan)) {
        _installingSourceVolume = null;
        await _syncSourceVolume();
      }
    }
  }

  _CommittedPlaybackSource _makeCommittedPlaybackSource(
    _PreparedPlaybackSource prepared,
    PlaybackSourceLease lease, {
    required int generation,
    required int transitionId,
  }) => _CommittedPlaybackSource(
    transitionId: transitionId,
    generation: generation,
    audioSource: prepared.plan.source,
    kind: prepared.plan.kind,
    cacheKey: prepared.plan.cacheKey,
    requiresNetwork: prepared.plan.requiresNetwork,
    playbackSourceLease: lease,
    replayGain: prepared.plan.replayGain,
    request: prepared.request,
    remotePayload: prepared.remotePayload,
    cachingSource: prepared.cachingSource,
    cacheCompletion: prepared.cacheCompletion,
    usesLocalDecryption: prepared.usesLocalDecryption,
  );

  Future<void> _watchCommittedSource(
    _PreparedPlaybackSource prepared,
    _CommittedPlaybackSource committed,
  ) async {
    if (prepared.plan.kind == AudioSourceKind.localCacheHit) {
      try {
        await committed.playbackSourceLease?.cacheLease
            ?.touchAfterSourceCommit();
      } catch (error) {
        _logSourceFailure('cache.touch.failed', error);
      }
    }
    final completion = prepared.cacheCompletion;
    if (completion != null) {
      _monitorCacheCompletion(committed, completion);
    }
  }

  Future<void> _disposeCommittedPlaybackSource(
    _CommittedPlaybackSource source, {
    required bool needsReload,
  }) async {
    source.needsReload = needsReload;
    final lease = source.playbackSourceLease;
    if (lease == null) {
      return;
    }
    try {
      await lease.dispose();
      if (identical(source.playbackSourceLease, lease)) {
        source.playbackSourceLease = null;
      }
    } catch (error) {
      _logSourceFailure('source.release.failed', error);
    }
    if (identical(_committedPlaybackSource, source) &&
        _installingSourceVolume == null) {
      await _syncSourceVolume();
    }
  }

  Future<void> _releaseCommittedPlaybackSource({
    required bool needsReload,
  }) async {
    final source = _committedPlaybackSource;
    if (source == null) {
      return;
    }
    await _disposeCommittedPlaybackSource(source, needsReload: needsReload);
  }

  void _commitLoadedTrack({
    required int index,
    required AudioTrack resolved,
    required List<AudioTrack> sourceTracks,
    List<AudioTrack>? originalQueue,
    required int generation,
    required Duration? initialDuration,
    _QueueContext? queueContext,
    List<int>? shuffleOrder,
    int? shuffleCursor,
    bool forceShuffleRebuild = false,
  }) {
    var next = <AudioTrack>[...sourceTracks];
    if (queueContext == null &&
        originalQueue != null &&
        !identical(originalQueue, _tracks)) {
      // A background page can append (or trim the radio queue) while native
      // loading is in progress. Commit into that queue, not the old snapshot.
      final liveIndexes = Map<AudioTrack, int>.identity();
      for (var i = 0; i < _tracks.length; i++) {
        liveIndexes[_tracks[i]] = i;
      }
      int? liveIndexFor(int index) =>
          identical(_safeTrack(index), originalQueue[index])
          ? index
          : liveIndexes[originalQueue[index]];
      final liveIndex = liveIndexFor(index);
      if (liveIndex != null) {
        if (shuffleOrder != null) {
          final rebasedOrder = <int>{
            for (final oldIndex in shuffleOrder)
              if (liveIndexFor(oldIndex) case final int mapped) mapped,
            ..._shuffleOrder,
          };
          shuffleOrder = rebasedOrder.toList(growable: false);
          shuffleCursor = shuffleOrder.indexOf(liveIndex);
        }
        index = liveIndex;
        next = <AudioTrack>[..._tracks];
      }
    }
    next[index] = resolved;
    _tracks = List<AudioTrack>.unmodifiable(next);
    _committedIndex = index;
    if (queueContext != null) {
      _applyQueueContext(queueContext);
    }
    if (_shuffleEnabled && shuffleOrder != null && shuffleCursor != null) {
      _shuffleOrder = List<int>.unmodifiable(shuffleOrder);
      _shuffleCursor = shuffleCursor;
    } else {
      _syncShuffleCursor(index, forceRebuild: forceShuffleRebuild);
    }
    _duration = initialDuration ?? _player.duration;
    _autoLyricHighlightColorValue = null;
    _pendingIndex = null;
    _pendingShuffleOrder = null;
    _pendingShuffleCursor = null;
    _desiredIndex = null;
    _desiredShuffleOrder = null;
    _desiredShuffleCursor = null;
    _manualSkipTargetActive = false;
    _armedSourceGeneration = generation;
    _handledCompletionGeneration = null;
    _cancelAutomaticAdvance();
    queue.add(_tracks.map(_toMediaItem).toList(growable: false));
    _broadcastQueueState();
    _broadcastMediaItem();
    _broadcastPlaybackState();
    _positionCommits.add(null);
  }

  int _beginTransition({
    bool cancelManualIntent = true,
    bool preservePending = false,
    bool clearExpiredSleepTimer = true,
    bool preserveAutoMix = false,
  }) {
    if (!preserveAutoMix) _cancelAutoMix();
    _cancelAutomaticAdvance();
    _failedAutomaticAdvanceTarget = null;
    _transitionId += 1;
    _transitionTiming
      ..reset()
      ..start();
    _pendingPlaybackTiming = null;
    _pausedDuringTransition = false;
    _cancelPendingSourcePlans();
    _pendingPlaybackRecovery = null;
    _playbackRecoveryFuture = null;
    if (!preservePending) {
      _pendingIndex = null;
      _pendingShuffleOrder = null;
      _pendingShuffleCursor = null;
    }
    if (cancelManualIntent) {
      _cancelManualIntent(clearDesired: true);
    }
    if (clearExpiredSleepTimer) {
      _clearExpiredSleepTimerAfterTransition();
    }
    return _transitionId;
  }

  void _cancelPendingSourcePlans() {
    for (final plan in _activePendingSourcePlans.toList(growable: false)) {
      late final Future<void> disposal;
      disposal = plan
          .dispose()
          .catchError((Object error, StackTrace stackTrace) {
            _logSourceFailure('source.pending.release_failed', error);
          })
          .whenComplete(() {
            _pendingSourcePlanDisposals.remove(disposal);
          });
      _pendingSourcePlanDisposals.add(disposal);
    }
  }

  Future<void> _awaitPendingSourcePlanDisposals() async {
    _cancelPendingSourcePlans();
    while (_pendingSourcePlanDisposals.isNotEmpty) {
      await Future.wait<void>(
        _pendingSourcePlanDisposals.toList(growable: false),
      );
    }
  }

  void _guardTransition(int transitionId) {
    if (transitionId != _transitionId) {
      throw const _StaleTransitionException();
    }
  }

  void _applyQueueContext(_QueueContext context) {
    _isRadioMode = context.isRadioMode;
    _currentRadioId = context.radioId;
    _currentRadioPlatform = context.radioPlatform;
    _currentRadioPageIndex = context.radioPageIndex;
    _songListQueueVersion += 1;
    _songListPagination = context.pagination;
    _songListRetryAfter = null;
  }

  void _requestPlay(int transitionId) {
    if (transitionId != _transitionId || _pausedDuringTransition) {
      return;
    }
    _playIntent = true;
    final override = _playOverride;
    final future = override == null ? _player.play() : override(_player);
    unawaited(
      future.catchError((Object error, StackTrace stackTrace) {
        if (transitionId == _transitionId) {
          _broadcastTransitionError(error, transitionId);
        }
      }),
    );
  }

  void _logReadyPlayback(PlayerState state) {
    final timing = _pendingPlaybackTiming;
    if (timing == null ||
        !state.playing ||
        state.processingState != ProcessingState.ready ||
        timing.transitionId != _transitionId ||
        timing.generation != _sourceGeneration) {
      return;
    }
    _pendingPlaybackTiming = null;
    _logTransition(
      'load.playback.ready',
      timing.transitionId,
      generation: timing.generation,
      track: timing.track,
      elapsed: timing.play.elapsed,
      totalElapsed: _transitionTiming.elapsed,
    );
  }

  void _onAppLifecycleChanged(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDurationFromPlayer();
    }
  }

  Future<void> _syncInitialNetworkStatus() async {
    final eventVersion = _networkStatusEventVersion;
    try {
      final current = await _networkStatusPort.current();
      if (eventVersion == _networkStatusEventVersion) {
        _handleNetworkStatusChanged(current);
      }
    } catch (_) {
      _logTransition('network.status.failure', _transitionId);
    }
  }

  void _handleNetworkStatusChanged(NetworkConnectionType next) {
    final previous = _networkConnectionType;
    _networkConnectionType = next;
    if (previous != next) _cancelAutoMixCandidate();
    if (previous != next &&
        next != NetworkConnectionType.offline &&
        _automaticAdvance == null &&
        _tracks.isNotEmpty) {
      unawaited(_preloadNextTrackUrl());
    }
    if (previous == NetworkConnectionType.offline &&
        next != NetworkConnectionType.offline) {
      _automaticAdvance?.wake();
      if (_pendingPlaybackRecovery != null) {
        unawaited(_startPlaybackRecovery().catchError((_) {}));
      }
    }
  }

  void _handlePlaybackStreamError(Object error, StackTrace stackTrace) {
    final committed = _committedPlaybackSource;
    if (_sourceGeneration != _armedSourceGeneration ||
        _handledCompletionGeneration == _armedSourceGeneration ||
        _pendingIndex != null ||
        (committed != null && committed.transitionId != _transitionId)) {
      return;
    }
    if (committed != null &&
        committed.generation == _armedSourceGeneration &&
        committed.kind == AudioSourceKind.cachingRemote &&
        committed.cachingSource?.downloadState ==
            LockCachingAudioSourceState.failed) {
      unawaited(_handleCachingSourceError(committed, error));
      return;
    }
    if (committed != null &&
        committed.generation == _armedSourceGeneration &&
        committed.kind == AudioSourceKind.localCacheHit) {
      unawaited(_recoverCachedSourceFailure(committed));
      return;
    }
    _broadcastTransitionError(error, _transitionId);
  }

  void _rememberCurrentPlaybackRecovery() {
    final track = _safeTrack(_committedIndex);
    final committed = _committedPlaybackSource;
    if (track == null ||
        committed == null ||
        (!committed.requiresNetwork && !committed.needsReload)) {
      return;
    }
    final previous = _pendingPlaybackRecovery;
    final position = _currentPosition;
    _pendingPlaybackRecovery = _PendingPlaybackRecovery(
      transitionId: _transitionId,
      trackKey: _trackCacheKey(track),
      index: _committedIndex,
      position:
          previous != null &&
              previous.transitionId == _transitionId &&
              previous.trackKey == _trackCacheKey(track) &&
              previous.position > position
          ? previous.position
          : position,
    );
  }

  Future<void> _reloadStoppedPlaybackSource() async {
    final committed = _committedPlaybackSource;
    final track = _safeTrack(_committedIndex);
    if (committed == null || track == null || !committed.needsReload) {
      _requestPlay(_transitionId);
      return;
    }
    final position = _stoppedPlaybackPosition;
    final transitionId = _beginTransition();
    try {
      await _loadTrackAt(
        _committedIndex,
        autoplay: false,
        transitionId: transitionId,
        forceUrlRefresh: true,
      );
      _guardTransition(transitionId);
      if (position > Duration.zero) {
        await _seek(position);
        _guardTransition(transitionId);
      }
      if (_playIntent) {
        _requestPlay(transitionId);
      }
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _broadcastTransitionError(error, transitionId);
    }
  }

  void _monitorCacheCompletion(
    _CommittedPlaybackSource committed,
    Future<_CacheSourceCompletion> completion,
  ) {
    unawaited(
      () async {
        final result = await completion;
        _logCacheDecision(
          'cache.write.completed',
          key: committed.cacheKey,
          transitionId: committed.transitionId,
          generation: committed.generation,
          reason: result.failure?.name ?? result.publication.name,
        );
        if (!identical(_committedPlaybackSource, committed) ||
            committed.transitionId != _transitionId ||
            committed.generation != _armedSourceGeneration) {
          return;
        }
        if (result.failure == null) {
          committed.requiresNetwork = false;
          return;
        }
        if (result.failure == LockCachingAudioSourceFailure.fileSystem) {
          await _recoverCacheWriteFailure(committed);
        }
      }().catchError((Object error, StackTrace stackTrace) {
        _logSourceFailure('cache.completion.failed', error);
      }),
    );
  }

  Future<void> _handleCachingSourceError(
    _CommittedPlaybackSource committed,
    Object playbackError,
  ) async {
    final completion = committed.cacheCompletion;
    final result = completion == null ? null : await completion;
    if (!identical(_committedPlaybackSource, committed) ||
        committed.transitionId != _transitionId ||
        committed.generation != _armedSourceGeneration) {
      return;
    }
    if (result?.failure == LockCachingAudioSourceFailure.fileSystem) {
      await _recoverCacheWriteFailure(committed);
      return;
    }
    _broadcastTransitionError(playbackError, _transitionId);
  }

  Future<void> _recoverCacheWriteFailure(
    _CommittedPlaybackSource committed,
  ) async {
    if (!identical(_committedPlaybackSource, committed) ||
        committed.transitionId != _transitionId ||
        committed.generation != _armedSourceGeneration ||
        committed.cachePlainReloadAttempted ||
        committed.remotePayload == null) {
      return;
    }
    committed.cachePlainReloadAttempted = true;
    _logCacheDecision(
      'cache.write.reload_plain',
      key: committed.cacheKey,
      transitionId: committed.transitionId,
      generation: committed.generation,
      reason: 'file_system',
    );
    final transitionId = _transitionId;
    final position = _currentPosition;
    final shouldPlay = _playIntent;
    try {
      await _loadTrackAt(
        _committedIndex,
        autoplay: false,
        transitionId: transitionId,
        frozenRequestOverride: committed.request,
        resolvedPayloadOverride: committed.remotePayload,
        disableCacheLookup: true,
        disableCacheWrite: true,
        allowRemoteUrlRetry: false,
      );
      _guardTransition(transitionId);
      if (position > Duration.zero) {
        await _seek(position);
        _guardTransition(transitionId);
      }
      if (shouldPlay && _playIntent) {
        _requestPlay(transitionId);
      }
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _broadcastTransitionError(error, transitionId);
    }
  }

  Future<void> _recoverCachedSourceFailure(
    _CommittedPlaybackSource committed,
  ) async {
    if (!identical(_committedPlaybackSource, committed) ||
        committed.transitionId != _transitionId ||
        committed.generation != _armedSourceGeneration ||
        committed.automaticRecoveryStarted) {
      return;
    }
    committed.automaticRecoveryStarted = true;
    _logCacheDecision(
      'cache.hit.invalidated',
      key: committed.cacheKey,
      transitionId: committed.transitionId,
      generation: committed.generation,
      reason: _networkConnectionType == NetworkConnectionType.offline
          ? 'playback_error_offline'
          : 'playback_error_online',
    );
    final transitionId = committed.transitionId;
    final generation = committed.generation;
    final index = _committedIndex;
    final position = _currentPosition;
    final shouldPlay = _playIntent;
    await _invalidateCacheEntry(committed.cacheKey);
    if (!identical(_committedPlaybackSource, committed) ||
        transitionId != _transitionId ||
        generation != _armedSourceGeneration ||
        generation != _sourceGeneration) {
      return;
    }
    committed.needsReload = true;
    if (_networkConnectionType == NetworkConnectionType.offline) {
      _rememberCurrentPlaybackRecovery();
      _broadcastTransitionError(
        const _NetworkUnavailableException(),
        _transitionId,
      );
      return;
    }
    try {
      await _loadTrackAt(
        index,
        autoplay: false,
        transitionId: transitionId,
        forceUrlRefresh: true,
        frozenRequestOverride: committed.request.withEnvironment(
          network: _networkConnectionType,
          policy: _audioCacheRuntime?.policy ?? committed.request.policy,
        ),
        disableCacheLookup: true,
      );
      _guardTransition(transitionId);
      if (position > Duration.zero) {
        await _seek(position);
        _guardTransition(transitionId);
      }
      if (shouldPlay && _playIntent) {
        _requestPlay(transitionId);
      }
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _broadcastTransitionError(error, transitionId);
    }
  }

  Future<void> _invalidateCacheEntry(AudioCacheKey? key) async {
    if (key == null) {
      return;
    }
    try {
      await _audioCacheRuntime?.invalidate(key);
      _logCacheDecision('cache.invalidate.success', key: key);
    } catch (error) {
      _logSourceFailure('cache.invalidate.failed', error);
    }
  }

  bool _isCacheWriteFailure(Object error) {
    return error is FileSystemException ||
        _isStructuralProxyFailure(error) ||
        (error is LockCachingAudioSourceException &&
            error.failure == LockCachingAudioSourceFailure.fileSystem);
  }

  bool _isStructuralProxyFailure(Object error) {
    if (error is! SocketException) {
      return false;
    }
    return const <int>{
      1,
      13,
      48,
      98,
      10013,
      10048,
    }.contains(error.osError?.errorCode);
  }

  /// 重试失败的续播目标；没有续播失败时，恢复当前远程音源。
  Future<void> retryCurrentPlayback() {
    _playIntent = true;
    _pausedDuringTransition = false;
    final advance = _automaticAdvance;
    if (advance != null) return advance.manualRetry ?? Future<void>.value();
    final target = _failedAutomaticAdvanceTarget;
    if (target != null) {
      final transitionId = _beginTransition();
      final retry = _automaticAdvance = _AutomaticAdvance()..target = target;
      return retry.manualRetry = _retryAutomaticAdvance(
        transitionId,
        retry,
        target,
      );
    }
    _rememberCurrentPlaybackRecovery();
    if (_pendingPlaybackRecovery == null) {
      _requestPlay(_transitionId);
      return Future<void>.value();
    }
    return _startPlaybackRecovery();
  }

  Future<void> _startPlaybackRecovery() {
    final active = _playbackRecoveryFuture;
    if (active != null) {
      return active;
    }
    late final Future<void> future;
    future = _recoverPendingPlayback().whenComplete(() {
      if (identical(_playbackRecoveryFuture, future)) {
        _playbackRecoveryFuture = null;
      }
    });
    _playbackRecoveryFuture = future;
    return future;
  }

  Future<void> _recoverPendingPlayback() async {
    final snapshot = _pendingPlaybackRecovery;
    if (snapshot == null) {
      return;
    }
    if (_networkConnectionType == NetworkConnectionType.offline) {
      const error = _NetworkUnavailableException();
      _broadcastTransitionError(error, snapshot.transitionId);
      throw error;
    }
    final current = _safeTrack(_committedIndex);
    if (snapshot.transitionId != _transitionId ||
        current == null ||
        snapshot.index != _committedIndex ||
        snapshot.trackKey != _trackCacheKey(current)) {
      if (identical(_pendingPlaybackRecovery, snapshot)) {
        _pendingPlaybackRecovery = null;
      }
      return;
    }
    try {
      await _loadTrackAt(
        snapshot.index,
        autoplay: false,
        transitionId: snapshot.transitionId,
        forceUrlRefresh: true,
      );
      _guardTransition(snapshot.transitionId);
      if (snapshot.position > Duration.zero) {
        await _seek(snapshot.position);
        _guardTransition(snapshot.transitionId);
      }
      if (identical(_pendingPlaybackRecovery, snapshot)) {
        _pendingPlaybackRecovery = null;
      }
      customEvent.add(<String, dynamic>{
        'type': 'playbackTransitionRecovered',
        'transitionId': snapshot.transitionId,
      });
      if (_playIntent) {
        _requestPlay(snapshot.transitionId);
      }
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _broadcastTransitionError(error, snapshot.transitionId);
      rethrow;
    }
  }

  void _refreshDurationFromPlayer() {
    _refreshDuration(_player.duration);
  }

  void _refreshDuration(Duration? duration) {
    if (_duration == duration) {
      return;
    }
    _duration = duration;
    _broadcastMediaItem();
    _broadcastPlaybackState();
  }

  Future<_FrozenPlaybackRequest> _freezePlaybackRequest(
    AudioTrack track, {
    String? forcedQualityName,
  }) async {
    await _ensureConfigRecovered();
    final selectedLink = _resolvePreferredLink(
      track.links,
      forcedQualityName: forcedQualityName,
    );
    final requestQuality = _requestQuality(selectedLink) ?? 320;
    final requestFormat =
        _requestFormat(selectedLink)?.trim().toLowerCase() ?? 'mp3';
    final keyQuality = selectedLink != null && selectedLink.quality > 0
        ? selectedLink.quality
        : null;
    final keyFormat = selectedLink?.format.trim().toLowerCase();
    final cacheKey = selectedLink == null
        ? null
        : AudioCacheKey.tryCreate(
            platform: track.platform,
            trackId: track.id,
            quality: keyQuality,
            requestedFormat: keyFormat,
          );
    return _FrozenPlaybackRequest(
      track: track,
      selectedLink: selectedLink,
      requestedQuality: requestQuality,
      requestedFormat: requestFormat,
      cacheKey: cacheKey,
      expectedBytes: selectedLink == null
          ? null
          : parseLinkInfoSizeBytes(selectedLink.size),
      network: _networkConnectionType,
      policy:
          _audioCacheRuntime?.policy ?? const AudioCachePolicy(enabled: false),
    );
  }

  Future<_PreparedPlaybackSource> _planPlaybackSource(
    _FrozenPlaybackRequest request, {
    _ResolvedPlaybackUrl? resolvedPayload,
    required bool forceUrlRefresh,
    required bool skipCacheLookup,
    required bool disableCacheWrite,
  }) async {
    final track = request.track;
    final localPath = track.path?.trim() ?? '';
    if (localPath.isNotEmpty) {
      final resolved = _copyResolvedTrack(
        track,
        url: _localPathToUrl(localPath),
      );
      return _localPreparedSource(
        request,
        resolved,
        _localPathToUri(localPath),
      );
    }
    // User downloads take precedence over transparent cache and remote URLs.
    // Keep the online identity so favorites, details and history still work.
    final downloads = _downloadedMusicRepository;
    if (downloads != null && request.resolvesRemoteUrl) {
      try {
        final song = await downloads.findPlayable(
          songId: track.id,
          platform: track.platform ?? '',
        );
        if (song != null) {
          final artworkPath = song.task.artworkPath;
          final hasCover =
              artworkPath != null && await File(artworkPath).exists();
          final resolved = _copyResolvedTrack(
            track,
            url: _localPathToUrl(song.filePath),
            format: song.task.effectiveFileExtension,
            bitrate: song.task.quality.bitrate.round(),
            artworkUrl: hasCover ? artworkPath : null,
          );
          return await _localPreparedSource(
            request,
            resolved,
            _localPathToUri(song.filePath),
          );
        }
      } catch (error) {
        _logSourceFailure('download.lookup.failed', error);
      }
    }
    if (!request.resolvesRemoteUrl) {
      final directUrl = track.url.trim().isNotEmpty
          ? track.url.trim()
          : request.selectedLink?.url.trim() ?? '';
      final resolved = _copyResolvedTrack(track, url: directUrl);
      final uri = Uri.parse(directUrl);
      if (uri.scheme == 'file') {
        return _localPreparedSource(request, resolved, uri);
      }
      return _plainPreparedSource(
        request,
        resolved,
        kind: AudioSourceKind.plainRemote,
        requiresNetwork: uri.scheme == 'http' || uri.scheme == 'https',
        uri: uri,
      );
    }

    final runtime = _audioCacheRuntime;
    final requestedKey = request.cacheKey;
    if (!skipCacheLookup && runtime != null && requestedKey != null) {
      final hit = await runtime.lookupAndPin(
        requestedKey,
        offline: request.network == NetworkConnectionType.offline,
      );
      if (hit != null) {
        _logCacheDecision(
          'cache.lookup.hit',
          key: hit.key,
          reason: hit.key == requestedKey ? 'exact' : 'offline_alternate',
        );
        final actualRequest = request.forCacheHit(hit.key);
        final resolved = _copyResolvedTrack(
          track,
          url: track.url,
          format: hit.resolvedFormat,
          bitrate: hit.key.quality,
        );
        final source = AudioSource.uri(
          Uri.file(hit.path),
          tag: _toMediaItem(resolved),
        );
        return _PreparedPlaybackSource(
          request: actualRequest,
          resolvedTrack: resolved,
          plan: ResolvedAudioSourcePlan(
            cacheKey: hit.key,
            requestedQuality: hit.key.quality,
            requestedFormat: hit.key.requestedFormat,
            resolvedFormat: hit.resolvedFormat,
            expectedBytes: actualRequest.expectedBytes,
            replayGain: hit.replayGain,
            kind: AudioSourceKind.localCacheHit,
            requiresNetwork: false,
            sourceLease: _ownPlaybackSource(source, cacheLease: hit),
          ),
        );
      }
      _logCacheDecision('cache.lookup.miss', key: requestedKey);
    }
    if (request.network == NetworkConnectionType.offline ||
        _networkConnectionType == NetworkConnectionType.offline) {
      throw const _NetworkUnavailableException();
    }

    final payload =
        resolvedPayload != null &&
            _canReusePlaybackUrl(resolvedPayload, request)
        ? resolvedPayload
        : await _resolvePlaybackUrl(request, forceRefresh: forceUrlRefresh);
    final payloadRequest = request.withExpectedBytes(payload.expectedBytes);
    final resolved = _copyResolvedTrack(
      track,
      url: payload.url,
      format: payload.resolvedFormat,
      bitrate: payload.requestedQuality,
    );
    final decryption = payload.audioParams == null
        ? null
        : DecryptingAudioSource(
            url: payload.url,
            audioParams: payload.audioParams!,
            format: payload.resolvedFormat,
            tag: _toMediaItem(resolved),
          );
    final mediaUri = Uri.parse(payload.url);
    try {
      LockCachingAudioSource? cachingSource;
      Future<_CacheSourceCompletion>? cacheCompletion;
      if (!disableCacheWrite &&
          runtime != null &&
          requestedKey != null &&
          payload.expectedBytes != null &&
          payload.expectedBytes! > 0) {
        final owned = await runtime.createCachingSource(
          key: requestedKey,
          resolvedFormat: payload.resolvedFormat,
          replayGain: payload.replayGain,
          expectedBytes: payload.expectedBytes,
          frozenPolicy: request.policy,
          frozenNetwork: request.network,
          factory: (cacheLease) {
            try {
              cachingSource = _createCachingAudioSource(
                uri: mediaUri,
                streamSource: decryption,
                cacheFile: File(cacheLease.path),
                tag: _toMediaItem(resolved),
              );
            } catch (error) {
              if (error is SocketException) {
                runtime.markWriteUnavailable();
              }
              rethrow;
            }
            final completedFile = cachingSource!.completedFile;
            final failure = completedFile.then<LockCachingAudioSourceFailure?>(
              (_) => null,
              onError: (Object error, StackTrace stackTrace) =>
                  error is LockCachingAudioSourceException
                  ? error.failure
                  : LockCachingAudioSourceFailure.originStream,
            );
            final publication = runtime.observeWriteCompletion(
              cacheLease,
              completedFile,
            );
            cacheCompletion = () async {
              return _CacheSourceCompletion(
                publication: await publication,
                failure: await failure,
              );
            }();
            return _ownPlaybackSource(
              cachingSource!,
              cacheLease: cacheLease,
              cachingSource: cachingSource,
              decryption: decryption,
            );
          },
        );
        if (owned != null && cachingSource != null && cacheCompletion != null) {
          _logCacheDecision('cache.write.started', key: requestedKey);
          return _PreparedPlaybackSource(
            request: payloadRequest,
            resolvedTrack: resolved,
            remotePayload: payload,
            cachingSource: cachingSource,
            cacheCompletion: cacheCompletion,
            usesLocalDecryption: decryption != null,
            plan: ResolvedAudioSourcePlan(
              cacheKey: requestedKey,
              requestedQuality: payload.requestedQuality,
              requestedFormat: payload.requestedFormat,
              resolvedFormat: payload.resolvedFormat,
              expectedBytes: payload.expectedBytes,
              replayGain: payload.replayGain,
              kind: AudioSourceKind.cachingRemote,
              requiresNetwork: true,
              sourceLease: owned,
            ),
          );
        }
        final rejectionReason = !runtime.capabilityEnabled
            ? 'capability_disabled'
            : !request.policy.allowsWrite(request.network)
            ? 'policy_disallowed'
            : runtime.writeHealth != AudioCacheWriteHealth.ready
            ? runtime.writeHealth.name
            : 'admission_rejected';
        _logCacheDecision(
          'cache.write.rejected',
          key: requestedKey,
          reason: rejectionReason,
        );
      } else if (requestedKey != null && !disableCacheWrite) {
        final reason = runtime == null
            ? 'runtime_absent'
            : payload.expectedBytes == null || payload.expectedBytes! <= 0
            ? 'invalid_size'
            : 'disabled';
        _logCacheDecision(
          'cache.write.skipped',
          key: requestedKey,
          reason: reason,
        );
      }
      _logCacheDecision(
        'cache.source.plain',
        key: requestedKey,
        reason: disableCacheWrite ? 'write_bypassed' : 'write_unavailable',
      );
      return _plainPreparedSource(
        payloadRequest,
        resolved,
        kind: AudioSourceKind.plainRemote,
        requiresNetwork: true,
        uri: mediaUri,
        remotePayload: payload,
        decryption: decryption,
      );
    } catch (_) {
      await decryption?.dispose();
      rethrow;
    }
  }

  Future<_PreparedPlaybackSource> _localPreparedSource(
    _FrozenPlaybackRequest request,
    AudioTrack resolved,
    Uri uri,
  ) async {
    return _plainPreparedSource(
      request,
      resolved,
      kind: AudioSourceKind.localTrack,
      requiresNetwork: false,
      uri: uri,
      localReplayGain:
          uri.scheme == 'file' &&
              uri.host.isEmpty &&
              uri.path.toLowerCase().endsWith('.flac')
          ? await FlacReplayGain.read(File.fromUri(uri))
          : null,
    );
  }

  _PreparedPlaybackSource _plainPreparedSource(
    _FrozenPlaybackRequest request,
    AudioTrack resolved, {
    required AudioSourceKind kind,
    required bool requiresNetwork,
    required Uri uri,
    TrackReplayGain? localReplayGain,
    _ResolvedPlaybackUrl? remotePayload,
    DecryptingAudioSource? decryption,
  }) {
    final source =
        decryption ?? AudioSource.uri(uri, tag: _toMediaItem(resolved));
    return _PreparedPlaybackSource(
      request: request,
      resolvedTrack: resolved,
      remotePayload: remotePayload,
      usesLocalDecryption: decryption != null,
      plan: ResolvedAudioSourcePlan(
        cacheKey: null,
        requestedQuality: request.requestedQuality,
        requestedFormat: request.requestedFormat,
        resolvedFormat:
            remotePayload?.resolvedFormat ?? request.requestedFormat,
        expectedBytes: remotePayload?.expectedBytes ?? request.expectedBytes,
        kind: kind,
        requiresNetwork: requiresNetwork,
        replayGain: remotePayload?.replayGain ?? localReplayGain,
        sourceLease: _ownPlaybackSource(source, decryption: decryption),
      ),
    );
  }

  PlaybackSourceLease _ownPlaybackSource(
    AudioSource source, {
    AudioCacheSourceLease? cacheLease,
    LockCachingAudioSource? cachingSource,
    DecryptingAudioSource? decryption,
  }) {
    final nativeFence = _AudioSourceNativeFence(source);
    _sourceNativeFences[source] = nativeFence;
    return PlaybackSourceLease(
      source: source,
      cacheLease: cacheLease,
      releaseNative: nativeFence.release,
      cancelTransport: () async {
        try {
          await cachingSource?.cancelDownload();
        } finally {
          await decryption?.dispose();
        }
      },
      releaseSourceRegistration: () async {
        try {
          await _releaseAudioSource(source, nativeFence.player ?? _player);
        } finally {
          if (identical(_sourceNativeFences[source], nativeFence)) {
            _sourceNativeFences.remove(source);
          }
        }
      },
    );
  }

  Future<void> _releaseAudioSource(AudioSource source, AudioPlayer player) {
    final override = _releaseAudioSourceOverride;
    return override == null
        ? player.releaseAudioSource(source)
        : override(source, player);
  }

  LockCachingAudioSource _createCachingAudioSource({
    required Uri uri,
    required File cacheFile,
    required MediaItem tag,
    StreamAudioSource? streamSource,
  }) {
    final override = _createCachingSourceOverride;
    return override == null
        ? LockCachingAudioSource(
            uri,
            cacheFile: cacheFile,
            tag: tag,
            streamSource: streamSource,
          )
        : override(
            uri: uri,
            cacheFile: cacheFile,
            tag: tag,
            streamSource: streamSource,
          );
  }

  AudioTrack _copyResolvedTrack(
    AudioTrack track, {
    required String url,
    String? artworkUrl,
    String? format,
    int? bitrate,
  }) {
    return AudioTrack(
      id: track.id,
      title: track.title,
      url: url,
      path: track.path,
      duration: track.duration,
      links: track.links,
      artist: track.artist,
      album: track.album,
      artworkUrl: artworkUrl ?? track.artworkUrl,
      platform: track.platform,
      format: format ?? track.format,
      bitrate: bitrate ?? track.bitrate,
      sampleRate: track.sampleRate,
    );
  }

  Future<void> _preloadNextTrackUrl({DateTime? expectedStartAt}) async {
    final source = _safeTrack(_committedIndex);
    if (source == null ||
        _singleLoopEnabled ||
        _networkConnectionType == NetworkConnectionType.offline ||
        _pendingIndex != null ||
        _desiredIndex != null) {
      return;
    }
    final transitionId = _transitionId;
    final generation = _sourceGeneration;
    final queueVersion = _songListQueueVersion;
    final orderRevision = _preloadOrderRevision;
    bool isCurrent() =>
        transitionId == _transitionId &&
        generation == _sourceGeneration &&
        queueVersion == _songListQueueVersion &&
        orderRevision == _preloadOrderRevision &&
        identical(source, _safeTrack(_committedIndex));

    bool nextDependsOnPage() => _isRadioMode
        ? _committedIndex == _tracks.length - 1
        : _songListHasMore && _atTraversalEnd;

    final waitForPage = nextDependsOnPage();
    final page = _prefetchNextQueuePage(transitionId, source);
    AudioTrack? track;
    try {
      if (waitForPage) {
        await page;
      } else {
        unawaited(page);
      }
      if (!isCurrent() || _tracks.length < 2 || nextDependsOnPage()) return;
      final nextIndex = _isRadioMode
          ? _committedIndex + 1
          : _resolveNextTrackIndex(_committedIndex, advance: false);
      track = _safeTrack(nextIndex);
      if (track == null || !shouldRefreshRemotePlaybackUrl(track)) {
        return;
      }
      if (await _downloadedMusicRepository?.findPlayable(
            songId: track.id,
            platform: track.platform ?? '',
          ) !=
          null) {
        return;
      }
      if (!isCurrent()) return;
      final request = await _freezePlaybackRequest(track);
      if (!isCurrent() || request.network == NetworkConnectionType.offline) {
        return;
      }
      await _resolvePlaybackUrl(
        request,
        validThrough: expectedStartAt,
        purpose: 'preload',
      );
    } catch (_) {
      // 预加载失败不能影响当前播放；真正切歌时仍会按正常链路重试。
      _logTransition('url.preload.failure', transitionId, track: track);
    }
  }

  Future<void> _prefetchNextQueuePage(
    int transitionId,
    AudioTrack source,
  ) async {
    try {
      if (_isRadioMode) {
        await _ensureRadioNextPageIfNeeded(targetIndex: _committedIndex + 1);
      } else {
        await _ensureSongListNextPageIfNeeded();
      }
    } catch (_) {
      _logTransition('queue.preload.failure', transitionId, track: source);
    }
  }

  Future<void> _refreshNextTrackUrlNearEnd(Duration position) async {
    final duration = _duration;
    final committedSourceGeneration = _armedSourceGeneration;
    if (duration == null ||
        committedSourceGeneration == null ||
        committedSourceGeneration != _sourceGeneration ||
        duration <= _preloadRefreshLeadTime ||
        !_playbackSpeed.isFinite ||
        _playbackSpeed <= 0 ||
        _singleLoopEnabled ||
        _pendingIndex != null ||
        _desiredIndex != null ||
        _networkConnectionType == NetworkConnectionType.offline ||
        position < Duration.zero ||
        position >= duration) {
      return;
    }
    final remaining = (duration - position) * (1 / _playbackSpeed);
    if (remaining > _preloadRefreshLeadTime ||
        _nearEndPreloadRefreshGeneration == committedSourceGeneration) {
      return;
    }
    _nearEndPreloadRefreshGeneration = committedSourceGeneration;
    await _preloadNextTrackUrl(expectedStartAt: _now().add(remaining));
  }

  Future<_ResolvedPlaybackUrl> _resolvePlaybackUrl(
    _FrozenPlaybackRequest request, {
    bool forceRefresh = false,
    DateTime? validThrough,
    String purpose = 'playback',
  }) async {
    final transitionId = _transitionId;
    final generation = _sourceGeneration;
    final timing = Stopwatch()..start();
    Future<_ResolvedPlaybackUrl> measure(
      Future<_ResolvedPlaybackUrl> future,
      String route,
    ) async {
      var success = false;
      try {
        final result = await future;
        success = true;
        return result;
      } finally {
        _logTransition(
          'url.$route.${success ? 'success' : 'failure'}',
          transitionId,
          generation: generation,
          track: request.track,
          elapsed: timing.elapsed,
          detail: purpose,
        );
      }
    }

    if (_apiSessionRevision != globalTokenHolder.sessionRevision) {
      _invalidateApiSession();
    }
    final session = globalTokenHolder.sessionRevision;
    final permission = _apiPermissionRevision;
    final cacheKey = request.urlCacheKey;
    if (forceRefresh) {
      _invalidatePlaybackUrl(cacheKey);
    }
    final version = _playbackUrlVersions[cacheKey] ?? 0;
    final cached = _resolvedPlaybackUrls[cacheKey];
    if (cached != null &&
        cached.version == version &&
        _canReusePlaybackUrl(cached, request, validThrough: validThrough)) {
      _logTransition(
        'url.cache.hit',
        transitionId,
        track: request.track,
        elapsed: timing.elapsed,
        detail: purpose,
      );
      return cached;
    }
    final pending = _inFlightPlaybackUrls[cacheKey];
    if (pending != null &&
        pending.version == version &&
        pending.matches(request)) {
      _logTransition('url.inflight.join', transitionId);
      return measure(pending.future, 'inflight');
    }
    _logTransition('url.fetch.start', transitionId);
    final future =
        _fetchSongUrlWithRetry(
          songId: request.track.id,
          platform: request.platform,
          quality: request.requestedQuality,
          format: request.requestedFormat,
        ).then((payload) {
          if (session != globalTokenHolder.sessionRevision ||
              permission != _apiPermissionRevision) {
            throw StateError('Playback session changed');
          }
          final url = '${payload['url'] ?? ''}'.trim();
          if (url.isEmpty) {
            throw _TrackUnavailableException(request.track.id);
          }
          final source = SongAudioSource.fromPayload(
            payload,
            requestedFormat: request.requestedFormat,
          );
          final resolved = _ResolvedPlaybackUrl(
            url: url,
            requestedKey: request.cacheKey,
            requestCacheKey: cacheKey,
            requestedQuality: request.requestedQuality,
            requestedFormat: request.requestedFormat,
            resolvedFormat: source.format,
            audioParams: source.audioParams,
            replayGain: source.replayGain,
            expectedBytes: request.expectedBytes,
            resolvedAt: _now(),
            version: version,
          );
          if ((_playbackUrlVersions[cacheKey] ?? 0) == version) {
            _resolvedPlaybackUrls[cacheKey] = resolved;
          }
          return resolved;
        });
    final inFlight = _InFlightPlaybackUrl(
      version: version,
      requestedKey: request.cacheKey,
      requestedQuality: request.requestedQuality,
      requestedFormat: request.requestedFormat,
      expectedBytes: request.expectedBytes,
      future: future,
    );
    _inFlightPlaybackUrls[cacheKey] = inFlight;
    try {
      return await measure(future, 'fetch');
    } finally {
      if (identical(_inFlightPlaybackUrls[cacheKey], inFlight)) {
        _inFlightPlaybackUrls.remove(cacheKey);
      }
    }
  }

  bool _canReusePlaybackUrl(
    _ResolvedPlaybackUrl url,
    _FrozenPlaybackRequest request, {
    DateTime? validThrough,
  }) {
    if (!url.matches(request)) return false;
    final now = _now();
    final expiresAt = url.resolvedAt.add(_preloadedPlaybackUrlTtl);
    return now.isBefore(expiresAt) &&
        (validThrough == null || validThrough.isBefore(expiresAt));
  }

  void _invalidatePlaybackUrl(String cacheKey) {
    _resolvedPlaybackUrls.remove(cacheKey);
    _playbackUrlVersions[cacheKey] = (_playbackUrlVersions[cacheKey] ?? 0) + 1;
    _logTransition('url.cache.invalidated', _transitionId);
  }

  Future<void> _ensureConfigRecovered() async {
    if (_configRecovered) {
      return;
    }
    final pending = _recoveringConfigFuture;
    if (pending != null) {
      await pending;
      return;
    }
    final future = _recoverConfig();
    _recoveringConfigFuture = future;
    try {
      await future;
    } finally {
      _recoveringConfigFuture = null;
    }
  }

  Future<void> _recoverConfig() async {
    final config = await loadHeAudioHandlerRuntimeConfig(
      dataSource: _configDataSource,
      initialConfig: initialConfig,
    );
    if (!_configRecovered) _enableReplayGain = config.enableReplayGain;
    if (!_configRecovered) _enableAutoMix = config.enableAutoMix;
    _apiBaseUrl = config.apiBaseUrl;
    globalTokenHolder.restoreStoredSession(
      config.authToken,
      config.refreshToken,
      config.tokenExpiresAt,
    );
    _authToken = globalTokenHolder.accessToken;
    _wifiQualityPreference = config.wifiQualityPreference;
    _cellularQualityPreference = config.cellularQualityPreference;
    _lastSelectedQualityName = config.lastSelectedQualityName;
    _enableDesktopLyric = config.enableDesktopLyric;
    _enableDesktopLyricLock = config.enableDesktopLyricLock;
    _lyricHighlightMode = config.lyricHighlightMode;
    _lyricHighlightPresetColorValue = config.lyricHighlightPresetColorValue;
    _lyricHighlightCustomColorValue = config.lyricHighlightCustomColorValue;
    _lyricFontPresetIndex = config.lyricFontPresetIndex;
    _enableWordByWordLyric = config.enableWordByWordLyric;
    _lyricAuxiliaryMode = config.lyricAuxiliaryMode;
    _configRecovered = true;
  }

  LinkInfo? _resolvePreferredLink(
    List<LinkInfo> links, {
    String? forcedQualityName,
  }) {
    final forced = forcedQualityName?.trim() ?? '';
    if (forced.isNotEmpty) {
      for (final link in links) {
        if (link.name.trim() == forced) {
          return link;
        }
      }
    }
    return selectPreferredAudioQuality(
      links,
      preference: _networkConnectionType == NetworkConnectionType.cellular
          ? _cellularQualityPreference
          : _wifiQualityPreference,
      lastSelectedQualityName: _lastSelectedQualityName,
      nameOf: (LinkInfo link) => link.name,
      formatOf: (LinkInfo link) => link.format,
      bitrateOf: (LinkInfo link) => link.quality,
    );
  }

  int? _requestQuality(LinkInfo? selectedQuality) {
    if (selectedQuality == null) {
      return null;
    }
    if (selectedQuality.quality > 0) {
      return selectedQuality.quality;
    }
    final numeric = RegExp(r'(\d+)').firstMatch(selectedQuality.name.trim());
    if (numeric == null) {
      return null;
    }
    return int.tryParse(numeric.group(1)!);
  }

  String? _requestFormat(LinkInfo? selectedQuality) {
    final linkFormat = selectedQuality?.format.trim();
    if (linkFormat != null && linkFormat.isNotEmpty) {
      return linkFormat;
    }
    final name = selectedQuality?.name.trim().toLowerCase() ?? '';
    if (name.contains('flac')) {
      return 'flac';
    }
    if (name.contains('ape')) {
      return 'ape';
    }
    if (name.contains('m4a')) {
      return 'm4a';
    }
    if (name.contains('ogg')) {
      return 'ogg';
    }
    if (name.contains('wav')) {
      return 'wav';
    }
    if (name.contains('aac')) {
      return 'aac';
    }
    if (name.contains('mp3')) {
      return 'mp3';
    }
    return null;
  }

  bool _isRetryableFetchError(Object error) {
    if (error is DioException) {
      return error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.connectionError ||
          (error.response?.statusCode ?? 0) >= 500;
    }
    return false;
  }

  Future<Map<String, dynamic>> _fetchSongUrlWithRetry({
    required String songId,
    required String platform,
    int? quality,
    String? format,
  }) async {
    Object? lastError;
    for (var attempt = 1; attempt <= _fetchSongUrlMaxAttempts; attempt += 1) {
      if (_networkConnectionType == NetworkConnectionType.offline) {
        throw const _NetworkUnavailableException();
      }
      try {
        final payload = await _fetchSongUrl(
          songId: songId,
          platform: platform,
          quality: quality,
          format: format,
        );
        final url = '${payload['url'] ?? ''}'.trim();
        if (url.isNotEmpty) {
          return payload;
        }
        throw _TrackUnavailableException(songId);
      } catch (error) {
        lastError = error;
        if (!_isRetryableFetchError(error) ||
            attempt == _fetchSongUrlMaxAttempts) {
          rethrow;
        }
      }
    }
    throw lastError ?? StateError('Failed to fetch playback url.');
  }

  Future<Map<String, dynamic>> _fetchSongUrl({
    required String songId,
    required String platform,
    int? quality,
    String? format,
  }) async {
    final override = _fetchSongUrlOverride;
    if (override != null) {
      return override(
        songId: songId,
        platform: platform,
        quality: quality,
        format: format,
      );
    }
    final dio = _createApiDio();
    try {
      final response = await dio.get(
        '/v1/song/url',
        queryParameters: <String, dynamic>{
          'id': songId,
          'platform': platform,
          'quality': quality ?? 320,
          'format': (format == null || format.trim().isEmpty) ? 'mp3' : format,
          if (!kIsWeb) ...{'client_decrypt': true, 'audio_params_version': 1},
        },
      );
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data;
      }
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return const <String, dynamic>{};
    } finally {
      dio.close(force: true);
    }
  }

  Future<Duration?> _setAudioSource(AudioSource source) {
    final override = _setAudioSourceOverride;
    if (override != null) {
      return override(source, _player);
    }
    return _player.setAudioSource(source);
  }

  Duration get _currentPosition {
    final override = _positionOverride;
    return override == null ? _player.position : override(_player);
  }

  Future<void> _seek(Duration position) {
    _cancelAutoMix(keepCurrentProfile: true);
    if (_committedPlaybackSource == null) {
      _stoppedPlaybackPosition = position;
      return Future<void>.value();
    }
    final override = _seekOverride;
    return override == null
        ? _player.seek(position)
        : override(position, _player);
  }

  Future<void> _pausePlayer() {
    _cancelAutoMix();
    final override = _pauseOverride;
    return override == null ? _player.pause() : override(_player);
  }

  Future<void> _handlePlaybackCompleted(int generation) async {
    if (_shouldStopAfterCurrentForSleepTimer(generation)) {
      _handledCompletionGeneration = generation;
      await _pausePlaybackForSleepTimer();
      return;
    }
    if (_tracks.isEmpty ||
        _singleLoopEnabled ||
        _pausedDuringTransition ||
        _pendingIndex != null ||
        _desiredIndex != null ||
        _manualSkipTargetActive ||
        generation != _armedSourceGeneration ||
        generation == _handledCompletionGeneration) {
      _logTransition(
        'completion.ignored',
        _transitionId,
        generation: generation,
      );
      return;
    }
    _handledCompletionGeneration = generation;
    final transitionId = _beginTransition();
    final advance = _automaticAdvance = _AutomaticAdvance();
    _logTransition('completion.accepted', transitionId, generation: generation);
    try {
      if (_isRadioMode && _committedIndex >= _tracks.length - 1) {
        await _playNextRadioTrack(transitionId, automaticAdvance: advance);
        return;
      }
      if (_songListHasMore && _atTraversalEnd) {
        await _ensureSongListNextPageAppended();
        _guardTransition(transitionId);
      }
      await _playNextAvailableFrom(
        _committedIndex,
        transitionId,
        automaticAdvance: advance,
      );
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _failAutomaticAdvance(advance, error, transitionId);
    } finally {
      _finishAutomaticAdvance(advance);
    }
  }

  Future<void> _retryAutomaticAdvance(
    int transitionId,
    _AutomaticAdvance advance,
    _AutomaticAdvanceTarget target,
  ) async {
    try {
      await _loadTrackAt(
        target.index,
        autoplay: true,
        transitionId: transitionId,
        shuffleOrder: target.shuffleOrder,
        shuffleCursor: target.shuffleCursor,
        forceUrlRefresh: true,
      );
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _failAutomaticAdvance(advance, error, transitionId);
      rethrow;
    } finally {
      _finishAutomaticAdvance(advance);
    }
  }

  void _failAutomaticAdvance(
    _AutomaticAdvance advance,
    Object error,
    int transitionId,
  ) {
    if (!identical(_automaticAdvance, advance)) return;
    final category = _classifyPlaybackError(error);
    if (category == _PlaybackFailureCategory.cancelled) return;
    final target = category == _PlaybackFailureCategory.trackUnavailable
        ? null
        : advance.target;
    _failedAutomaticAdvanceTarget = target;
    _broadcastTransitionError(
      error,
      transitionId,
      recoverCurrent: false,
      retryable: target != null,
    );
  }

  void _finishAutomaticAdvance(_AutomaticAdvance advance) {
    if (!identical(_automaticAdvance, advance)) return;
    _cancelAutomaticAdvance();
    _broadcastPlaybackState();
  }

  void _cancelAutomaticAdvance() {
    final advance = _automaticAdvance;
    _automaticAdvance = null;
    advance?.wake();
  }

  @visibleForTesting
  Future<void> handlePlaybackCompletedForTesting() {
    return _handlePlaybackCompleted(_sourceGeneration);
  }

  @visibleForTesting
  void handlePlaybackErrorForTesting(Object error, {int? sourceGeneration}) {
    if (sourceGeneration != null &&
        sourceGeneration != _armedSourceGeneration) {
      return;
    }
    _handlePlaybackStreamError(error, StackTrace.current);
  }

  @visibleForTesting
  AudioSourceKind? get currentSourceKindForTesting =>
      _committedPlaybackSource?.kind;

  @visibleForTesting
  AudioCacheKey? get currentCacheKeyForTesting =>
      _committedPlaybackSource?.cacheKey;

  @visibleForTesting
  bool? get currentSourceRequiresNetworkForTesting =>
      _committedPlaybackSource?.requiresNetwork;

  @visibleForTesting
  bool get currentSourceNeedsReloadForTesting =>
      _committedPlaybackSource?.needsReload ?? false;

  @visibleForTesting
  int? get currentSourceGenerationForTesting =>
      _committedPlaybackSource?.generation;

  @visibleForTesting
  Future<void> refreshNextTrackUrlNearEndForTesting(Duration position) {
    return _refreshNextTrackUrlNearEnd(position);
  }

  Future<void> _playNextAvailableFrom(
    int sourceIndex,
    int transitionId, {
    _AutomaticAdvance? automaticAdvance,
  }) async {
    final attemptedIndexes = <int>{};
    var cursorIndex = sourceIndex;
    var draftOrder = <int>[..._shuffleOrder];
    var draftCursor = _shuffleCursor;
    Object? lastError;
    final candidateCount = _tracks.length == 1 ? 1 : _tracks.length - 1;
    for (var attempt = 0; attempt < candidateCount; attempt += 1) {
      _guardTransition(transitionId);
      late final int nextIndex;
      if (_shuffleEnabled) {
        if (draftOrder.isEmpty || !draftOrder.contains(cursorIndex)) {
          draftOrder = _createShuffleOrder(cursorIndex);
          draftCursor = 0;
        } else {
          draftCursor = draftOrder.indexOf(cursorIndex);
        }
        if (draftOrder.length <= 1) {
          nextIndex = cursorIndex;
        } else if (draftCursor >= draftOrder.length - 1) {
          draftOrder = _createShuffleOrder(cursorIndex);
          draftCursor = 1;
          nextIndex = draftOrder[draftCursor];
        } else {
          draftCursor += 1;
          nextIndex = draftOrder[draftCursor];
        }
      } else {
        nextIndex = (cursorIndex + 1) % _tracks.length;
      }
      if (!attemptedIndexes.add(nextIndex)) {
        break;
      }
      if (_manualSkipTargetActive) {
        _desiredIndex = nextIndex;
        _broadcastManualSkipTarget(
          transitionId: transitionId,
          targetIndex: nextIndex,
        );
      }
      try {
        await _loadNextTrackAt(
          nextIndex,
          transitionId: transitionId,
          automaticAdvance: automaticAdvance,
          shuffleOrder: _shuffleEnabled ? draftOrder : null,
          shuffleCursor: _shuffleEnabled ? draftCursor : null,
        );
        return;
      } catch (error) {
        lastError = error;
        if (_classifyPlaybackError(error) !=
            _PlaybackFailureCategory.trackUnavailable) {
          rethrow;
        }
        cursorIndex = nextIndex;
      }
    }
    throw lastError ?? const _NoPlayableTrackException();
  }

  Future<void> _loadNextTrackAt(
    int index, {
    required int transitionId,
    required _AutomaticAdvance? automaticAdvance,
    List<int>? shuffleOrder,
    int? shuffleCursor,
  }) async {
    automaticAdvance?.target = _AutomaticAdvanceTarget(
      index,
      shuffleOrder,
      shuffleCursor,
    );
    for (var attempt = 0; ; attempt += 1) {
      _guardTransition(transitionId);
      try {
        await _loadTrackAt(
          index,
          autoplay: true,
          transitionId: transitionId,
          shuffleOrder: shuffleOrder,
          shuffleCursor: shuffleCursor,
          forceUrlRefresh: attempt > 0,
        );
        return;
      } catch (error) {
        _guardTransition(transitionId);
        if (automaticAdvance == null ||
            !identical(_automaticAdvance, automaticAdvance) ||
            attempt >= _automaticAdvanceRetryDelays.length ||
            !_canRetryAutomaticAdvance(error)) {
          rethrow;
        }
        if (_networkConnectionType != NetworkConnectionType.offline) {
          await automaticAdvance.wait(_automaticAdvanceRetryDelays[attempt]);
        }
        while (_networkConnectionType == NetworkConnectionType.offline) {
          _guardTransition(transitionId);
          await automaticAdvance.wait();
        }
      }
    }
  }

  bool _canRetryAutomaticAdvance(Object error) {
    return switch (_classifyPlaybackError(error)) {
      _PlaybackFailureCategory.networkUnavailable ||
      _PlaybackFailureCategory.globalTransient => true,
      _PlaybackFailureCategory.unknown =>
        error is PlayerException ||
            error is SocketException ||
            error is TimeoutException,
      _ => false,
    };
  }

  _PlaybackFailureCategory _classifyPlaybackError(Object error) {
    if (error is _StaleTransitionException ||
        error is PlayerInterruptedException) {
      return _PlaybackFailureCategory.cancelled;
    }
    final statusCode = error is DioException
        ? error.response?.statusCode
        : null;
    if (error is _TrackUnavailableException ||
        statusCode == 404 ||
        statusCode == 410) {
      return _PlaybackFailureCategory.trackUnavailable;
    }
    if (error is _NetworkUnavailableException ||
        _networkConnectionType == NetworkConnectionType.offline) {
      return _PlaybackFailureCategory.networkUnavailable;
    }
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.connectionError ||
          statusCode == 401 ||
          statusCode == 403 ||
          (statusCode ?? 0) >= 500) {
        return _PlaybackFailureCategory.globalTransient;
      }
    }
    return _PlaybackFailureCategory.unknown;
  }

  void _broadcastTransitionError(
    Object error,
    int transitionId, {
    bool recoverCurrent = true,
    bool retryable = true,
  }) {
    if (transitionId != _transitionId ||
        _classifyPlaybackError(error) == _PlaybackFailureCategory.cancelled) {
      return;
    }
    final category = _classifyPlaybackError(error);
    if (recoverCurrent &&
        category == _PlaybackFailureCategory.networkUnavailable) {
      _rememberCurrentPlaybackRecovery();
    }
    _logTransition(
      'transition.failure',
      transitionId,
      failureCategory: category,
    );
    customEvent.add(<String, dynamic>{
      'type': 'playbackTransitionError',
      'transitionId': transitionId,
      'code': category.name,
      'retryable':
          retryable && category != _PlaybackFailureCategory.trackUnavailable,
    });
  }

  void _clearManualSkipTarget(int transitionId) {
    if (transitionId != _transitionId || !_manualSkipTargetActive) {
      return;
    }
    _cancelManualIntent(clearDesired: true);
  }

  void _broadcastManualSkipTarget({
    required int transitionId,
    required int? targetIndex,
    bool cleared = false,
  }) {
    final target = targetIndex == null ? null : _safeTrack(targetIndex);
    customEvent.add(<String, dynamic>{
      'type': 'manualSkipTarget',
      'transitionId': transitionId,
      'status': cleared ? 'cleared' : 'pending',
      'targetIndex': targetIndex,
      'targetTrackId': target?.id,
      'targetTrackPlatform': target?.platform,
    });
  }

  void _logTransition(
    String event,
    int transitionId, {
    int? generation,
    AudioTrack? track,
    _PlaybackFailureCategory? failureCategory,
    Duration? elapsed,
    Duration? totalElapsed,
    String? detail,
  }) {
    final message =
        '$event transitionId=$transitionId '
        'sourceGeneration=${generation ?? _sourceGeneration} '
        'track=${track == null ? '-' : _trackCacheKey(track)} '
        'failure=${failureCategory?.name ?? '-'}'
        '${elapsed == null ? '' : ' elapsedMs=${elapsed.inMilliseconds}'}'
        '${totalElapsed == null ? '' : ' totalMs=${totalElapsed.inMilliseconds}'}'
        '${detail == null ? '' : ' detail=$detail'}';
    final override = _logOverride;
    if (override != null) {
      override(message);
      return;
    }
    developer.log(message, name: 'HeAudioHandler');
  }

  void _logCacheDecision(
    String event, {
    required AudioCacheKey? key,
    int? transitionId,
    int? generation,
    String? reason,
  }) {
    final digest = key?.digest;
    final fingerprint = digest == null ? '-' : digest.substring(0, 12);
    final message =
        '$event transitionId=${transitionId ?? _transitionId} '
        'sourceGeneration=${generation ?? _sourceGeneration} '
        'cacheKey=$fingerprint reason=${reason ?? '-'}';
    final override = _logOverride;
    if (override != null) {
      override(message);
      return;
    }
    developer.log(message, name: 'HeAudioHandler');
  }

  void _logSourceFailure(String event, Object error) {
    final message = '$event failure=${error.runtimeType}';
    final override = _logOverride;
    if (override != null) {
      override(message);
      return;
    }
    developer.log(message, name: 'HeAudioHandler');
  }

  void _logSpectrumFailure(String event, Object error) {
    final message = '$event failure=${error.runtimeType}';
    final override = _logOverride;
    if (override != null) {
      override(message);
      return;
    }
    developer.log(message, name: 'HeAudioHandler');
  }

  void _logSleepTimerFailure(String event, Object error) {
    final message = '$event failure=${error.runtimeType}';
    final override = _logOverride;
    if (override != null) {
      override(message);
      return;
    }
    developer.log(message, name: 'HeAudioHandler');
  }

  /// Publishes the media card after restoring a queue without starting playback.
  Future<void> showRestoredPausedNotification() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final item = mediaItem.value;
    final state = playbackState.value;
    final canRestore = switch (state.processingState) {
      AudioProcessingState.ready || AudioProcessingState.buffering => true,
      _ => false,
    };
    // Seeking to the saved position can still be buffering. Android waits
    // for the matching ready state before it posts the notification.
    if (item == null || state.playing || !canRestore) {
      return;
    }
    try {
      // App extension in third_party/audio_service, using its handler channel.
      await const MethodChannel(
        'com.ryanheise.audio_service.handler.methods',
      ).invokeMethod<void>('showRestoredPausedNotification', <String, Object>{
        'mediaId': item.id,
      });
    } on MissingPluginException {
      // Some test or embedding environments do not register audio_service.
    } on PlatformException catch (error, stack) {
      developer.log(
        'Unable to publish restored media notification',
        name: 'HeAudioHandler',
        error: error,
        stackTrace: stack,
      );
    }
  }

  static const mediaItemPlatformExtra = 'he_music.platform';
  static const _localDecryptionExtra = 'he_music.localDecryption';

  MediaItem _toMediaItem(AudioTrack track, {bool usesLocalDecryption = false}) {
    final artwork = track.artworkUrl?.trim() ?? '';
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      artUri: artwork.isEmpty ? null : _localPathToUri(artwork),
      duration: _safeTrack(_committedIndex)?.id == track.id ? _duration : null,
      extras: <String, dynamic>{
        if ((track.platform ?? '').trim().isNotEmpty)
          mediaItemPlatformExtra: track.platform!.trim(),
        if ((track.format ?? '').trim().isNotEmpty)
          'format': track.format!.trim(),
        if ((track.bitrate ?? 0) > 0) 'bitrate': track.bitrate,
        if (usesLocalDecryption) _localDecryptionExtra: true,
      },
    );
  }

  String _localPathToUrl(String localPath) {
    return _localPathToUri(localPath).toString();
  }

  Uri _localPathToUri(String localPath) {
    final normalized = localPath.trim();
    final parsed = Uri.tryParse(normalized);
    if (parsed != null && parsed.hasScheme) {
      return parsed;
    }
    return Uri.file(normalized);
  }

  void _broadcastMediaItem() {
    final current = _safeTrack(_committedIndex);
    mediaItem.add(
      current == null
          ? null
          : _toMediaItem(
              current,
              usesLocalDecryption:
                  _committedPlaybackSource?.usesLocalDecryption ?? false,
            ),
    );
  }

  void _broadcastQueueState() {
    final previewIndexes = _resolvePreviewTrackIndexes(_committedIndex);
    customEvent.add(<String, dynamic>{
      'type': 'queueState',
      'transitionId': _transitionId,
      'manualSkipTargetActive': _manualSkipTargetActive,
      'tracks': _tracks.map(_serializeTrack).toList(growable: false),
      'currentIndex': _committedIndex,
      'previousPreviewIndex': previewIndexes.previous,
      'nextPreviewIndex': previewIndexes.next,
      'isRadioMode': _isRadioMode,
      'currentRadioId': _currentRadioId,
      'currentRadioPlatform': _currentRadioPlatform,
      'currentRadioPageIndex': _currentRadioPageIndex,
      'songListPagination': _songListPagination?.toMap(),
    });
  }

  void _broadcastSleepTimerState() {
    customEvent.add(currentSleepTimerState.toCustomEvent());
  }

  void _broadcastPlaybackState() {
    final processingState = _player.processingState;
    // AudioService treats idle as a stop, even when a failed engine load is
    // about to be retried as part of an ongoing automatic transition.
    final waitingForNext =
        processingState == ProcessingState.idle &&
        _automaticAdvance != null &&
        _playIntent;
    playbackState.add(
      PlaybackState(
        controls: <MediaControl>[
          MediaControl.skipToPrevious,
          _player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          ..._notificationControls,
        ],
        systemActions: const <MediaAction>{
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const <int>[0, 1, 2],
        processingState: waitingForNext
            ? AudioProcessingState.buffering
            : _mapProcessingState(processingState),
        playing: _player.playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _tracks.isEmpty ? 0 : _committedIndex,
        repeatMode: _singleLoopEnabled
            ? AudioServiceRepeatMode.one
            : AudioServiceRepeatMode.none,
        shuffleMode: _shuffleEnabled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
      ),
    );
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    return switch (state) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
  }

  AudioTrack? _safeTrack(int index) {
    if (index < 0 || index >= _tracks.length) {
      return null;
    }
    return _tracks[index];
  }

  ({int? previous, int? next}) _resolvePreviewTrackIndexes(int sourceIndex) {
    if (_tracks.length < 2) {
      return (previous: null, next: null);
    }
    return (
      previous: _peekPreviousTrackIndex(sourceIndex),
      next: _resolveNextTrackIndex(sourceIndex, advance: false),
    );
  }

  int _resolveNextTrackIndex(int sourceIndex, {required bool advance}) {
    if (_tracks.isEmpty) {
      return 0;
    }
    if (!_shuffleEnabled) {
      return (sourceIndex + 1) % _tracks.length;
    }
    _syncShuffleCursor(sourceIndex);
    if (_shuffleOrder.length <= 1) {
      return sourceIndex.clamp(0, _tracks.length - 1).toInt();
    }
    if (_shuffleCursor >= _shuffleOrder.length - 1) {
      // A partial list must not start another shuffle round before its tail loads.
      if (_songListHasMore) return sourceIndex;
      _rebuildShuffleOrder(sourceIndex);
    }
    final nextCursor = (_shuffleCursor + 1).clamp(0, _shuffleOrder.length - 1);
    if (advance) {
      _shuffleCursor = nextCursor;
    }
    return _shuffleOrder[nextCursor];
  }

  int _peekPreviousTrackIndex(int sourceIndex) {
    if (_tracks.isEmpty) {
      return 0;
    }
    if (!_shuffleEnabled) {
      return (sourceIndex - 1 + _tracks.length) % _tracks.length;
    }
    _syncShuffleCursor(sourceIndex);
    if (_shuffleOrder.length <= 1) {
      return sourceIndex.clamp(0, _tracks.length - 1).toInt();
    }
    final previousCursor = _shuffleCursor <= 0
        ? _shuffleOrder.length - 1
        : _shuffleCursor - 1;
    return _shuffleOrder[previousCursor];
  }

  void _syncShuffleCursor(int currentIndex, {bool forceRebuild = false}) {
    if (!_shuffleEnabled || _tracks.isEmpty) {
      _shuffleOrder = const <int>[];
      _shuffleCursor = 0;
      return;
    }
    final safeIndex = currentIndex.clamp(0, _tracks.length - 1).toInt();
    final orderIsValid =
        !forceRebuild &&
        _shuffleOrder.length == _tracks.length &&
        _shuffleOrder.toSet().length == _tracks.length &&
        _shuffleOrder.every((index) => index >= 0 && index < _tracks.length);
    if (!orderIsValid) {
      _rebuildShuffleOrder(safeIndex);
      return;
    }
    final cursor = _shuffleOrder.indexOf(safeIndex);
    if (cursor < 0) {
      _rebuildShuffleOrder(safeIndex);
      return;
    }
    _shuffleCursor = cursor;
  }

  void _rebuildShuffleOrder(int currentIndex) {
    if (_tracks.isEmpty) {
      _shuffleOrder = const <int>[];
      _shuffleCursor = 0;
      return;
    }
    _shuffleOrder = List<int>.unmodifiable(_createShuffleOrder(currentIndex));
    _shuffleCursor = 0;
  }

  List<int> _createShuffleOrder(int currentIndex) {
    final safeIndex = currentIndex.clamp(0, _tracks.length - 1).toInt();
    final order = List<int>.generate(_tracks.length, (index) => index);
    for (var index = order.length - 1; index > 0; index -= 1) {
      final swapIndex = _random.nextInt(index + 1);
      final temp = order[index];
      order[index] = order[swapIndex];
      order[swapIndex] = temp;
    }
    order.remove(safeIndex);
    order.insert(0, safeIndex);
    return order;
  }

  bool _isSameTrack(AudioTrack left, AudioTrack right) {
    if (left.path != right.path) return false;
    final leftId = left.id.trim();
    final rightId = right.id.trim();
    if (leftId.isEmpty || rightId.isEmpty || leftId != rightId) {
      return false;
    }
    final leftPlatform = left.platform?.trim() ?? '';
    final rightPlatform = right.platform?.trim() ?? '';
    if (leftPlatform == 'local' || rightPlatform == 'local') {
      return true;
    }
    return leftPlatform.isNotEmpty &&
        rightPlatform.isNotEmpty &&
        leftPlatform == rightPlatform;
  }

  Future<void> _notifyTrackChanged(AudioTrack track) async {
    if (!_enableDesktopLyric) {
      return;
    }
    await _syncOverlayConfig();
    await _overlayLyricsService.sendTrackChanged(
      title: track.title,
      artist: track.artist ?? '',
    );
  }

  Future<void> _loadLyricsForCurrentTrack({required bool force}) async {
    _lyricStoreSubscription ??= _lyricStore.changes.listen((key) {
      _invalidateMixLyrics(key);
      final request = _currentLyricRequest;
      if (request != null && (key == null || key == lyricStorageKey(request))) {
        unawaited(_loadLyricsForCurrentTrack(force: true));
      }
    });
    _lyricOffsetSubscription ??= _lyricStore.offsetChanges.listen((change) {
      _invalidateMixLyrics(change.key);
      if (change.key == null) {
        unawaited(_reloadCurrentLyricOffset());
        return;
      }
      final request = _currentLyricRequest;
      if (request == null ||
          change.key != lyricStorageKey(request) ||
          change.manual !=
              (_currentLyricDocument.source == LyricSource.manual)) {
        return;
      }
      _lyricOffsetGeneration++;
      _currentLyricOffset = change.milliseconds;
      customEvent.add(<String, dynamic>{'type': 'lyricOffset'});
      unawaited(_syncOverlayCurrentState());
    });
    final track = _safeTrack(_committedIndex);
    if (track == null) {
      _clearLyricState();
      return;
    }
    final request = LyricRequest(
      trackId: track.id,
      platform: track.platform,
      localPath: track.path,
    );
    if (!force &&
        _currentLyricRequest == request &&
        !_isLyricLoading &&
        _currentLyricErrorMessage == null) {
      await _syncOverlayCurrentState();
      return;
    }
    final generation = ++_lyricGeneration;
    _currentLyricRequest = request;
    _isLyricLoading = true;
    _currentLyricErrorMessage = null;
    _currentLyricDocument = const LyricDocument.empty();
    _currentLyricOffset = 0;
    _broadcastLyricState();
    try {
      final document = await _fetchLyrics(
        trackId: request.trackId,
        platform: request.platform,
        localPath: request.localPath,
      );
      if (_currentLyricRequest != request || generation != _lyricGeneration) {
        return;
      }
      var offset = 0;
      try {
        offset = await _lyricStore.readOffset(
          request,
          manual: document.source == LyricSource.manual,
        );
      } catch (error, stackTrace) {
        developer.log(
          'Failed to read lyric timing correction',
          name: 'HeAudioHandler',
          error: error,
          stackTrace: stackTrace,
        );
      }
      if (_currentLyricRequest != request || generation != _lyricGeneration) {
        return;
      }
      _currentLyricDocument = document;
      _currentLyricOffset = offset;
      _isLyricLoading = false;
      _currentLyricErrorMessage = null;
      _broadcastLyricState();
      await _syncOverlayCurrentState();
    } catch (error) {
      if (_currentLyricRequest != request || generation != _lyricGeneration) {
        return;
      }
      _currentLyricDocument = const LyricDocument.empty();
      _isLyricLoading = false;
      _currentLyricErrorMessage = '$error';
      _broadcastLyricState();
    }
  }

  Future<void> _reloadCurrentLyricOffset() async {
    final request = _currentLyricRequest;
    if (request == null) return;
    final lyricGeneration = _lyricGeneration;
    final offsetGeneration = ++_lyricOffsetGeneration;
    final manual = _currentLyricDocument.source == LyricSource.manual;
    try {
      final offset = await _lyricStore.readOffset(request, manual: manual);
      if (_currentLyricRequest != request ||
          lyricGeneration != _lyricGeneration ||
          offsetGeneration != _lyricOffsetGeneration) {
        return;
      }
      _currentLyricOffset = offset;
      customEvent.add(<String, dynamic>{'type': 'lyricOffset'});
      await _syncOverlayCurrentState();
    } catch (error, stackTrace) {
      developer.log(
        'Failed to refresh lyric timing correction',
        name: 'HeAudioHandler',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void _clearLyricState() {
    _lyricGeneration++;
    _currentLyricRequest = null;
    _currentLyricDocument = const LyricDocument.empty();
    _currentLyricOffset = 0;
    _isLyricLoading = false;
    _currentLyricErrorMessage = null;
    _broadcastLyricState();
  }

  void _broadcastLyricState() {
    customEvent.add(<String, dynamic>{'type': 'lyricState'});
  }

  Future<CurrentLyricStateSnapshot> getCurrentLyricState() async {
    return CurrentLyricStateSnapshot(
      request: _currentLyricRequest,
      document: _effectiveLyricDocument,
      isLoading: _isLyricLoading,
      errorMessage: _currentLyricErrorMessage,
    );
  }

  Future<void> _playNextSongListTrack(int transitionId) async {
    try {
      await _ensureSongListNextPageAppended();
      _guardTransition(transitionId);
      await _playNextAvailableFrom(_committedIndex, transitionId);
    } on _StaleTransitionException {
      return;
    } catch (error) {
      _clearManualSkipTarget(transitionId);
      _broadcastTransitionError(error, transitionId);
    }
  }

  Future<void> _ensureSongListNextPageIfNeeded() async {
    if (!_songListHasMore || _singleLoopEnabled || _tracks.isEmpty) return;
    final remaining = _shuffleEnabled
        ? _shuffleOrder.length - _shuffleCursor - 1
        : _tracks.length - _committedIndex - 1;
    if (remaining > 3 ||
        (_songListRetryAfter != null &&
            _now().isBefore(_songListRetryAfter!))) {
      return;
    }
    await _ensureSongListNextPageAppended();
  }

  Future<bool> _ensureSongListNextPageAppended() async {
    if (!_songListHasMore) return false;
    final version = _songListQueueVersion;
    final pending = _songListNextPageFuture;
    if (pending != null && _songListNextPageVersion == version) return pending;
    final future = _loadSongListNextPage(version);
    _songListNextPageFuture = future;
    _songListNextPageVersion = version;
    try {
      return await future;
    } finally {
      if (identical(_songListNextPageFuture, future)) {
        _songListNextPageFuture = null;
        _songListNextPageVersion = null;
      }
    }
  }

  Future<bool> _loadSongListNextPage(int version) async {
    void guard() {
      if (version != _songListQueueVersion) {
        throw const _StaleTransitionException();
      }
    }

    // Duplicate-only pages may advance their cursor, but never spin forever.
    for (var skipped = 0; skipped < 3 && _songListHasMore; skipped++) {
      guard();
      final cursor = _songListPagination!;
      SongListPage? page;
      for (var attempt = 0; attempt < 3; attempt++) {
        guard();
        try {
          if (_networkConnectionType == NetworkConnectionType.offline) {
            throw const _NetworkUnavailableException();
          }
          final override = _fetchSongListPageOverride;
          if (override != null) {
            page = await override(cursor);
          } else {
            final dio = _createApiDio(
              connectTimeout: _radioConnectTimeout,
              receiveTimeout: _radioReceiveTimeout,
              sendTimeout: _radioSendTimeout,
            );
            try {
              page = await loadSongListPage(dio, cursor);
            } finally {
              dio.close(force: true);
            }
          }
          guard();
          if (page.hasMore && page.songs.isEmpty) {
            throw StateError(
              'Song list returned an empty page with has_more=true',
            );
          }
          break;
        } catch (_) {
          guard();
          if (attempt == 2 ||
              _networkConnectionType == NetworkConnectionType.offline) {
            _songListRetryAfter = _now().add(const Duration(seconds: 30));
            rethrow;
          }
          await Future<void>.delayed(
            Duration(milliseconds: 250 * (attempt + 1)),
          );
        }
      }
      guard();
      final keys = _tracks.map(_trackCacheKey).toSet();
      final appended = <AudioTrack>[];
      for (final song in page!.songs) {
        final track = _songToAudioTrack(song);
        if (keys.add(_trackCacheKey(track))) appended.add(track);
      }
      _songListPagination = cursor.advance(
        hasMore: page.hasMore,
        lastId: page.lastId,
      );
      _songListRetryAfter = null;
      if (appended.isNotEmpty) {
        final previousLength = _tracks.length;
        _tracks = List.unmodifiable([..._tracks, ...appended]);
        if (_shuffleEnabled) {
          final nextIndices = List.generate(
            appended.length,
            (i) => previousLength + i,
          )..shuffle(_random);
          _shuffleOrder = List.unmodifiable([..._shuffleOrder, ...nextIndices]);
        }
        queue.add(_tracks.map(_toMediaItem).toList(growable: false));
      }
      _broadcastQueueState();
      if (appended.isNotEmpty || !page.hasMore) return appended.isNotEmpty;
    }
    throw StateError('Song list pages contained no new songs');
  }

  static const int _radioPrefetchThreshold = 3;

  Future<void> _ensureRadioNextPageIfNeeded({required int targetIndex}) async {
    if (!_isRadioMode) {
      return;
    }
    if (_tracks.isEmpty) {
      return;
    }
    // 剩余歌曲不足阈值时提前加载，避免播完后才触发网络请求
    if (targetIndex < _tracks.length - _radioPrefetchThreshold) {
      return;
    }
    await _ensureRadioNextPageAppended();
  }

  Future<bool> _ensureRadioNextPageAppended() async {
    final queueVersion = _songListQueueVersion;
    final requestKey =
        '$queueVersion|$_currentRadioPlatform|$_currentRadioId|$_currentRadioPageIndex';
    final pending = _radioNextPageFuture;
    if (pending != null && _radioNextPageRequestKey == requestKey) {
      return pending;
    }
    if (!_isRadioMode ||
        _currentRadioId == null ||
        _currentRadioPlatform == null ||
        _currentRadioPageIndex == null) {
      return false;
    }
    final future = _loadRadioNextPage(queueVersion);
    _radioNextPageFuture = future;
    _radioNextPageRequestKey = requestKey;
    try {
      return await future;
    } finally {
      if (identical(_radioNextPageFuture, future)) {
        _radioNextPageFuture = null;
        _radioNextPageRequestKey = null;
      }
    }
  }

  Future<bool> _loadRadioNextPage(int queueVersion) async {
    if (_networkConnectionType == NetworkConnectionType.offline) {
      throw const _NetworkUnavailableException();
    }
    final radioId = _currentRadioId!;
    final radioPlatform = _currentRadioPlatform!;
    final sourcePageIndex = _currentRadioPageIndex!;
    final nextPageIndex = _currentRadioPageIndex! + 1;
    // 熄屏场景下网络容易失败，添加重试机制。
    List<SongInfo> songs = const <SongInfo>[];
    Object? lastError;
    for (var attempt = 1; attempt <= _radioFetchMaxAttempts; attempt += 1) {
      if (queueVersion != _songListQueueVersion) return false;
      if (_networkConnectionType == NetworkConnectionType.offline) {
        throw const _NetworkUnavailableException();
      }
      try {
        songs = await _fetchRadioSongs(
          id: radioId,
          platform: radioPlatform,
          pageIndex: nextPageIndex,
        );
        lastError = null;
        break;
      } catch (error) {
        lastError = error;
        if (_networkConnectionType == NetworkConnectionType.offline) {
          throw const _NetworkUnavailableException();
        }
        if (attempt < _radioFetchMaxAttempts) {
          // 指数退避：第1次失败等5s，第2次等10s。
          await Future<void>.delayed(_radioFetchBaseDelay * attempt);
        }
      }
    }
    if (lastError != null ||
        songs.isEmpty ||
        queueVersion != _songListQueueVersion ||
        _currentRadioId != radioId ||
        _currentRadioPlatform != radioPlatform ||
        _currentRadioPageIndex != sourcePageIndex) {
      return false;
    }
    final existingKeys = _tracks.map(_trackCacheKey).toSet();
    final appended = songs
        .map(_songToAudioTrack)
        .where((track) => !existingKeys.contains(_trackCacheKey(track)))
        .toList(growable: false);
    _currentRadioPageIndex = nextPageIndex;
    if (appended.isEmpty) {
      _broadcastQueueState();
      return false;
    }
    var merged = <AudioTrack>[..._tracks, ...appended];
    if (merged.length > _radioQueueCap) {
      final excess = merged.length - _radioQueueCap;
      final current = _tracks[_committedIndex];
      final pending = _pendingIndex == null ? null : _safeTrack(_pendingIndex!);
      final desired = _desiredIndex == null ? null : _safeTrack(_desiredIndex!);
      var toTrim = excess;
      final retained = <AudioTrack>[];
      for (final track in merged) {
        if (toTrim > 0 &&
            !identical(track, current) &&
            !identical(track, pending) &&
            !identical(track, desired)) {
          toTrim--;
        } else {
          retained.add(track);
        }
      }
      merged = retained;
      _committedIndex = merged.indexOf(current);
      if (pending != null) _pendingIndex = merged.indexOf(pending);
      if (desired != null) _desiredIndex = merged.indexOf(desired);
    }
    _tracks = List<AudioTrack>.unmodifiable(merged);
    _syncShuffleCursor(_committedIndex);
    queue.add(_tracks.map(_toMediaItem).toList(growable: false));
    _broadcastQueueState();
    _broadcastPlaybackState();
    return true;
  }

  AudioTrack _songToAudioTrack(SongInfo song) {
    final localPath = song.path?.trim();
    final platformId = song.platform.trim();
    return AudioTrack(
      id: song.id,
      title: song.title,
      url: '',
      path: localPath == null || localPath.isEmpty ? null : localPath,
      duration: song.duration > 0 ? Duration(seconds: song.duration) : null,
      links: song.links,
      artist: song.artist,
      album: song.album?.name,
      artworkUrl: _resolveTrackArtworkUrl(song),
      platform: platformId.isEmpty ? null : platformId,
    );
  }

  String? _resolveTrackArtworkUrl(SongInfo song) {
    final platformId = song.platform.trim();
    if (platformId.isEmpty) {
      final cover = song.cover.trim();
      return cover.isEmpty ? null : cover;
    }
    final url = resolveSongCoverUrl(
      baseUrl: _apiBaseUrl,
      token: _authToken ?? '',
      platforms: _coverPlatforms,
      platformId: platformId,
      songId: song.id,
      cover: song.cover,
      size: maxCoverSize,
    ).trim();
    if (url.isNotEmpty) {
      return url;
    }
    final fallback = song.cover.trim();
    return fallback.isEmpty ? null : fallback;
  }

  Future<List<SongInfo>> _fetchRadioSongs({
    required String id,
    required String platform,
    int pageIndex = 1,
    int pageSize = 50,
  }) async {
    final override = _fetchRadioSongsOverride;
    if (override != null) {
      return override(
        id: id,
        platform: platform,
        pageIndex: pageIndex,
        pageSize: pageSize,
      );
    }
    final dio = _createApiDio(
      connectTimeout: _radioConnectTimeout,
      receiveTimeout: _radioReceiveTimeout,
      sendTimeout: _radioSendTimeout,
    );
    try {
      final response = await dio.get(
        '/v1/radio/songs',
        queryParameters: <String, dynamic>{
          'id': id,
          'platform': platform,
          'page_index': pageIndex <= 0 ? 1 : pageIndex,
          'page_size': pageSize <= 0 ? 50 : pageSize,
        },
      );
      final payload = _asMap(response.data);
      final songsRaw = payload['list'];
      if (songsRaw is! List) {
        return const <SongInfo>[];
      }
      return songsRaw
          .map(
            (item) =>
                SongInfo.fromMap(_asMap(item), fallbackPlatform: platform),
          )
          .toList(growable: false);
    } finally {
      dio.close(force: true);
    }
  }

  Future<LyricDocument> _fetchLyrics({
    required String trackId,
    String? platform,
    String? localPath,
    bool quiet = false,
  }) async {
    final override = _fetchLyricsOverride;
    if (override != null) {
      return override(
        trackId: trackId,
        platform: platform,
        localPath: localPath,
      );
    }
    final createRepository = _createLyricRepository;
    if (createRepository == null) return const LyricDocument.empty();
    final generation = _lyricGeneration;
    final repository = createRepository(
      dio: _createApiDio(),
      store: _lyricStore,
      downloadedMusicRepository: _downloadedMusicRepository,
      onWarning: (message) {
        if (!quiet && generation == _lyricGeneration) {
          customEvent.add({'type': 'lyricWarning', 'message': message});
        }
      },
    );
    return repository.fetchLyrics(
      trackId: trackId,
      platform: platform,
      localPath: localPath,
    );
  }

  Dio _createApiDio({
    Duration? connectTimeout,
    Duration? receiveTimeout,
    Duration? sendTimeout,
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: _apiBaseUrl,
        connectTimeout: connectTimeout ?? const Duration(seconds: 20),
        receiveTimeout: receiveTimeout ?? const Duration(seconds: 30),
        sendTimeout: sendTimeout ?? const Duration(seconds: 30),
        responseType: ResponseType.json,
        headers: const <String, String>{'User-Agent': heAudioUserAgent},
      ),
    );
    dio.interceptors.add(ClientInstanceInterceptor(baseUrl: _apiBaseUrl));
    dio.interceptors.add(
      AuthTokenInterceptor(
        () =>
            globalTokenHolder.accessToken ??
            (_apiSessionRevision == globalTokenHolder.sessionRevision
                ? _authToken
                : null),
        () => '',
      ),
    );
    dio.interceptors.add(
      TokenRefreshInterceptor(
        tokenHolder: globalTokenHolder,
        baseUrl: _apiBaseUrl,
        refreshCoordinator: globalTokenRefreshCoordinator,
        getDeviceInfo: _loadDeviceInfoForRefresh,
        onTokensRefreshed: (accessToken, refreshToken, expiresAt) {
          return _configDataSource.saveTokens(
            accessToken,
            refreshToken,
            expiresAt,
          );
        },
      ),
    );
    return dio;
  }

  Future<Map<String, dynamic>> _loadDeviceInfoForRefresh() async {
    final override = _getDeviceInfoOverride;
    if (override != null) {
      return await override();
    }
    return (await loadDeviceInfoData()).toApiMap();
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return value.map((key, item) => MapEntry('$key', item));
    }
    return const <String, dynamic>{};
  }

  Future<void> _syncOverlayCurrentState() async {
    if (!_enableDesktopLyric) {
      return;
    }
    await _syncOverlayConfig();
    final track = _safeTrack(_committedIndex);
    if (track != null) {
      await _overlayLyricsService.sendTrackChanged(
        title: track.title,
        artist: track.artist ?? '',
      );
    }
    await _overlayLyricsService.sendDocument(
      _lyricAuxiliaryMode.project(_effectiveLyricDocument),
      _overlayConfigState,
      autoHighlightColorValue: _autoLyricHighlightColorValue,
    );
    await _overlayLyricsService.sendPosition(_player.position);
  }

  Future<void> _syncOverlayConfig() async {
    if (!_enableDesktopLyric) {
      return;
    }
    await _overlayLyricsService.sendStyleUpdate(
      _overlayConfigState,
      autoHighlightColorValue: _autoLyricHighlightColorValue,
    );
    if (_enableDesktopLyricLock) {
      await _overlayLyricsService.lock();
    } else {
      await _overlayLyricsService.unlock();
    }
  }

  Future<void> _syncOverlayPosition(Duration position) async {
    if (!_enableDesktopLyric) {
      return;
    }
    await _overlayLyricsService.sendPosition(position);
  }

  AppConfigState get _overlayConfigState {
    final initial = AppConfigState.initial;
    return initial.copyWith(
      lyricHighlightMode: _lyricHighlightMode,
      lyricHighlightPreset: _colorPresetFromValue(
        _lyricHighlightPresetColorValue,
      ),
      lyricHighlightCustomColor: _lyricHighlightCustomColorValue,
      clearLyricHighlightCustomColor: _lyricHighlightCustomColorValue == null,
      enableDesktopLyric: _enableDesktopLyric,
      enableDesktopLyricLock: _enableDesktopLyricLock,
      enableWordByWordLyric: _enableWordByWordLyric,
      lyricFontPreset:
          AppLyricFontPreset.values[_lyricFontPresetIndex.clamp(
            0,
            AppLyricFontPreset.values.length - 1,
          )],
    );
  }

  AppLyricHighlightColor _colorPresetFromValue(int value) {
    for (final preset in AppLyricHighlightColor.values) {
      if (preset.color.toARGB32() == value) {
        return preset;
      }
    }
    return AppLyricHighlightColor.sky;
  }

  String? _normalizeValue(String? value) {
    final normalized = value?.trim() ?? '';
    if (normalized.isEmpty) {
      return null;
    }
    return normalized;
  }

  int? _normalizePageIndex(int? pageIndex) {
    if (pageIndex == null || pageIndex <= 0) {
      return null;
    }
    return pageIndex;
  }

  Map<String, dynamic> _serializeTrack(AudioTrack track) {
    return <String, dynamic>{
      'id': track.id,
      'title': track.title,
      'url': track.url,
      'path': track.path,
      'durationMs': track.duration?.inMilliseconds,
      'artist': track.artist,
      'album': track.album,
      'artworkUrl': track.artworkUrl,
      'platform': track.platform,
      'format': track.format,
      'bitrate': track.bitrate,
      'sampleRate': track.sampleRate,
      'links': track.links.map(_serializeLink).toList(growable: false),
    };
  }

  Map<String, dynamic> _serializeLink(LinkInfo link) {
    return <String, dynamic>{
      'name': link.name,
      'quality': link.quality,
      'format': link.format,
      'size': link.size,
      'url': link.url,
    };
  }

  String _trackCacheKey(AudioTrack track) {
    final platform = track.platform?.trim() ?? '';
    if (platform.isEmpty) {
      return track.id.trim();
    }
    return '${track.id.trim()}|$platform';
  }
}

enum _PlaybackFailureCategory {
  cancelled,
  networkUnavailable,
  globalTransient,
  trackUnavailable,
  unknown,
}

class _FrozenPlaybackRequest {
  const _FrozenPlaybackRequest({
    required this.track,
    required this.selectedLink,
    required this.requestedQuality,
    required this.requestedFormat,
    required this.cacheKey,
    required this.expectedBytes,
    required this.network,
    required this.policy,
  });

  final AudioTrack track;
  final LinkInfo? selectedLink;
  final int requestedQuality;
  final String requestedFormat;
  final AudioCacheKey? cacheKey;
  final int? expectedBytes;
  final NetworkConnectionType network;
  final AudioCachePolicy policy;

  String get platform => track.platform?.trim() ?? '';
  bool get resolvesRemoteUrl => shouldRefreshRemotePlaybackUrl(track);
  String get urlCacheKey =>
      '$platform|${track.id}|$requestedQuality|$requestedFormat';
  bool get requiresNetwork {
    if (resolvesRemoteUrl) {
      return true;
    }
    final localPath = track.path?.trim() ?? '';
    if (localPath.isNotEmpty) {
      return false;
    }
    final raw = track.url.trim().isNotEmpty
        ? track.url.trim()
        : selectedLink?.url.trim() ?? '';
    final scheme = Uri.tryParse(raw)?.scheme;
    return scheme == 'http' || scheme == 'https';
  }

  _FrozenPlaybackRequest withEnvironment({
    required NetworkConnectionType network,
    required AudioCachePolicy policy,
  }) {
    return _FrozenPlaybackRequest(
      track: track,
      selectedLink: selectedLink,
      requestedQuality: requestedQuality,
      requestedFormat: requestedFormat,
      cacheKey: cacheKey,
      expectedBytes: expectedBytes,
      network: network,
      policy: policy,
    );
  }

  _FrozenPlaybackRequest withExpectedBytes(int? value) {
    return _FrozenPlaybackRequest(
      track: track,
      selectedLink: selectedLink,
      requestedQuality: requestedQuality,
      requestedFormat: requestedFormat,
      cacheKey: cacheKey,
      expectedBytes: value,
      network: network,
      policy: policy,
    );
  }

  _FrozenPlaybackRequest forCacheHit(AudioCacheKey actualKey) {
    LinkInfo? actualLink;
    for (final link in track.links) {
      if (link.quality == actualKey.quality &&
          link.format.trim().toLowerCase() == actualKey.requestedFormat) {
        actualLink = link;
        break;
      }
    }
    return _FrozenPlaybackRequest(
      track: track,
      selectedLink: actualLink,
      requestedQuality: actualKey.quality,
      requestedFormat: actualKey.requestedFormat,
      cacheKey: actualKey,
      expectedBytes: actualLink == null
          ? null
          : parseLinkInfoSizeBytes(actualLink.size),
      network: network,
      policy: policy,
    );
  }
}

class _ResolvedPlaybackUrl {
  const _ResolvedPlaybackUrl({
    required this.url,
    required this.requestedKey,
    required this.requestCacheKey,
    required this.requestedQuality,
    required this.requestedFormat,
    required this.resolvedFormat,
    required this.expectedBytes,
    required this.resolvedAt,
    required this.version,
    this.audioParams,
    this.replayGain,
  });

  final String url;
  final String? audioParams;
  final TrackReplayGain? replayGain;
  final AudioCacheKey? requestedKey;
  final String requestCacheKey;
  final int requestedQuality;
  final String requestedFormat;
  final String resolvedFormat;
  final int? expectedBytes;
  final DateTime resolvedAt;
  final int version;

  bool matches(_FrozenPlaybackRequest request) {
    return requestCacheKey == request.urlCacheKey &&
        requestedKey == request.cacheKey &&
        requestedQuality == request.requestedQuality &&
        requestedFormat == request.requestedFormat &&
        expectedBytes == request.expectedBytes;
  }
}

class _InFlightPlaybackUrl {
  const _InFlightPlaybackUrl({
    required this.version,
    required this.requestedKey,
    required this.requestedQuality,
    required this.requestedFormat,
    required this.expectedBytes,
    required this.future,
  });

  final int version;
  final AudioCacheKey? requestedKey;
  final int requestedQuality;
  final String requestedFormat;
  final int? expectedBytes;
  final Future<_ResolvedPlaybackUrl> future;

  bool matches(_FrozenPlaybackRequest request) {
    return requestedKey == request.cacheKey &&
        requestedQuality == request.requestedQuality &&
        requestedFormat == request.requestedFormat &&
        expectedBytes == request.expectedBytes;
  }
}

class _PreparedPlaybackSource {
  const _PreparedPlaybackSource({
    required this.request,
    required this.resolvedTrack,
    required this.plan,
    this.remotePayload,
    this.cachingSource,
    this.cacheCompletion,
    this.usesLocalDecryption = false,
  });

  final _FrozenPlaybackRequest request;
  final AudioTrack resolvedTrack;
  final ResolvedAudioSourcePlan plan;
  final _ResolvedPlaybackUrl? remotePayload;
  final LockCachingAudioSource? cachingSource;
  final Future<_CacheSourceCompletion>? cacheCompletion;
  final bool usesLocalDecryption;
}

class _CacheSourceCompletion {
  const _CacheSourceCompletion({
    required this.publication,
    required this.failure,
  });

  final AudioCachePublication publication;
  final LockCachingAudioSourceFailure? failure;
}

class _AudioSourceNativeFence {
  _AudioSourceNativeFence(this.source);

  final AudioSource source;
  AudioPlayer? player;
  Future<void>? _setFuture;

  void bind(AudioPlayer player, Future<Duration?> future) {
    this.player ??= player;
    _setFuture ??= future.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
  }

  Future<void> release() async {
    final player = this.player;
    if (player == null) return;
    await _detach(player);
    try {
      await _setFuture;
    } catch (_) {
      // The load error is owned by the transition that awaited setAudioSource.
    }
    await _detach(player);
  }

  Future<void> _detach(AudioPlayer player) async {
    await player.detachAudioSource(source);
    if (identical(player.audioSource, source)) {
      await player.clearAudioSources();
    }
  }
}

class _CommittedPlaybackSource {
  _CommittedPlaybackSource({
    required this.transitionId,
    required this.generation,
    required this.audioSource,
    required this.kind,
    required this.cacheKey,
    required this.requiresNetwork,
    required this.playbackSourceLease,
    required this.replayGain,
    required this.request,
    required this.remotePayload,
    required this.cachingSource,
    required this.cacheCompletion,
    required this.usesLocalDecryption,
  });

  int transitionId;
  final int generation;
  final AudioSource audioSource;
  final AudioSourceKind kind;
  final AudioCacheKey? cacheKey;
  bool requiresNetwork;
  PlaybackSourceLease? playbackSourceLease;
  final TrackReplayGain? replayGain;
  final _FrozenPlaybackRequest request;
  final _ResolvedPlaybackUrl? remotePayload;
  final LockCachingAudioSource? cachingSource;
  final Future<_CacheSourceCompletion>? cacheCompletion;
  final bool usesLocalDecryption;
  bool needsReload = false;
  bool cachePlainReloadAttempted = false;
  bool automaticRecoveryStarted = false;

  AudioCacheSourceLease? get cacheLease => playbackSourceLease?.cacheLease;
  bool get canRetainOnStop {
    final owner = playbackSourceLease;
    if (owner == null) {
      return false;
    }
    return switch (kind) {
      AudioSourceKind.localTrack => true,
      AudioSourceKind.localCacheHit || AudioSourceKind.cachingRemote =>
        owner.cacheLease?.canRetainOnStop ?? false,
      AudioSourceKind.plainRemote => false,
    };
  }
}

class _CacheCommitRevokedException implements Exception {
  const _CacheCommitRevokedException();
}

class _QueueContext {
  const _QueueContext({
    required this.isRadioMode,
    required this.radioId,
    required this.radioPlatform,
    required this.radioPageIndex,
    this.pagination,
  });

  final bool isRadioMode;
  final String? radioId;
  final String? radioPlatform;
  final int? radioPageIndex;
  final SongListPagination? pagination;
}

class _StaleTransitionException implements Exception {
  const _StaleTransitionException();
}

class _TrackUnavailableException implements Exception {
  const _TrackUnavailableException(this.trackId);

  final String trackId;
}

class _NoPlayableTrackException implements Exception {
  const _NoPlayableTrackException();
}

class _NetworkUnavailableException implements Exception {
  const _NetworkUnavailableException();
}

class _PendingPlaybackRecovery {
  const _PendingPlaybackRecovery({
    required this.transitionId,
    required this.trackKey,
    required this.index,
    required this.position,
  });

  final int transitionId;
  final String trackKey;
  final int index;
  final Duration position;
}

class _AutomaticAdvanceTarget {
  const _AutomaticAdvanceTarget(
    this.index,
    this.shuffleOrder,
    this.shuffleCursor,
  );

  final int index;
  final List<int>? shuffleOrder;
  final int? shuffleCursor;
}

class _AutomaticAdvance {
  _AutomaticAdvanceTarget? target;
  Future<void>? manualRetry;
  Completer<void>? _waiter;

  Future<void> wait([Duration? delay]) async {
    final waiter = _waiter = Completer<void>();
    final timer = delay == null ? null : Timer(delay, wake);
    try {
      await waiter.future;
    } finally {
      timer?.cancel();
    }
  }

  void wake() {
    final waiter = _waiter;
    _waiter = null;
    waiter?.complete();
  }
}

late final HeAudioHandler globalHeAudioHandler;

Future<void> initHeAudioHandler({
  required HeAudioHandler Function() createHandler,
}) async {
  globalHeAudioHandler = await AudioService.init(
    builder: createHandler,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.hemusic.music.flutter.audio',
      androidNotificationChannelName: 'HE-Music 播放控制',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      androidResumeOnClick: true,
    ),
  );
  if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
    unawaited(_attachAndroidPlaybackWidget());
  }
}

Future<void> _attachAndroidPlaybackWidget() async {
  try {
    await const MethodChannel(
      'com.hemusic/playback_widget',
    ).invokeMethod<void>('audioServiceReady');
  } on MissingPluginException {
    // audio_service can initialize headlessly, before MainActivity attaches.
  } on PlatformException catch (error) {
    developer.log('Unable to attach playback widget: ${error.code}');
  }
}
