import '../../shared/models/song_list_pagination.dart';
import '../../app/config/app_config_state.dart';
import '../../features/lyrics/domain/entities/lyric_request.dart';
import '../../features/online/domain/entities/online_platform.dart';
import 'audio_player_port.dart';
import 'audio_sleep_timer.dart';
import 'audio_spectrum_frame.dart';
import 'audio_spectrum_port.dart';
import 'audio_track.dart';
import 'he_audio_handler.dart';

class AudioHandlerPlayerAdapter
    implements AudioPlayerPort, AudioSpectrumPort, SleepTimerAudioPort {
  AudioHandlerPlayerAdapter(this._handler);

  final HeAudioHandler _handler;
  SongListPagination? get queuePagination => _handler.songListPagination;

  Future<void> showRestoredPausedNotification() =>
      _handler.showRestoredPausedNotification();

  Stream<({String id, String? platform})?> get locallyDecryptingTrackStream =>
      _handler.locallyDecryptingTrackStream;

  Stream<MpvTrackAudioInfo?> get mpvPlaybackAudioInfoStream =>
      _handler.mpvPlaybackAudioInfoStream;

  Future<void> syncConfig(AppConfigState config) {
    return _handler.syncConfig(
      apiBaseUrl: config.apiBaseUrl,
      authToken: config.authToken,
      wifiQualityPreference: config.wifiOnlineAudioQualityPreference,
      cellularQualityPreference: config.cellularOnlineAudioQualityPreference,
      lastSelectedQualityName: config.lastSelectedOnlineAudioQualityName,
      enableDesktopLyric: config.enableDesktopLyric,
      enableDesktopLyricLock: config.enableDesktopLyricLock,
      lyricHighlightMode: config.lyricHighlightMode,
      lyricHighlightPresetColorValue: config.lyricHighlightPreset.color
          .toARGB32(),
      lyricHighlightCustomColorValue: config.lyricHighlightCustomColor,
      lyricFontPresetIndex: config.lyricFontPreset.index,
      enableWordByWordLyric: config.enableWordByWordLyric,
      enableReplayGain: config.enableReplayGain,
      enableAutoMix: config.enableAutoMix,
      lyricAuxiliaryMode: config.lyricAuxiliaryMode,
    );
  }

  Future<void> syncCoverPlatforms(List<OnlinePlatform> platforms) {
    return _handler.syncCoverPlatforms(platforms);
  }

  Future<void> syncAutoLyricHighlightColor({
    required String trackId,
    required String? platform,
    required int? colorValue,
  }) {
    return _handler.syncAutoLyricHighlightColor(
      trackId: trackId,
      platform: platform,
      colorValue: colorValue,
    );
  }

  @override
  Stream<bool> get playingStream => _handler.playingStream;

  @override
  Stream<bool> get loadingStream => _handler.loadingStream;

  @override
  Stream<bool> get completedStream => _handler.completedStream;

  @override
  Stream<Duration> get positionStream => _handler.positionStream;

  Duration? committedPositionForIndex(int index) =>
      _handler.committedPositionForIndex(index);

  @override
  Stream<Duration> get bufferedPositionStream =>
      _handler.bufferedPositionStream;

  @override
  Stream<Duration?> get durationStream => _handler.durationStream;

  @override
  Stream<int?> get currentIndexStream => _handler.queueIndexStream;

  @override
  Stream<dynamic> get customEventStream => _handler.customEvent;

  @override
  Stream<AudioSpectrumFrame> get spectrumFrameStream =>
      _handler.spectrumFrameStream;

  @override
  SleepTimerState get currentSleepTimerState => _handler.currentSleepTimerState;

  @override
  Stream<SleepTimerState> get sleepTimerStateStream => _handler.customEvent
      .map(SleepTimerState.fromCustomEvent)
      .where((state) => state != null)
      .cast<SleepTimerState>()
      .distinct();

  @override
  Future<void> startSpectrumCapture() => _handler.startSpectrumCapture();

  @override
  Future<void> stopSpectrumCapture() => _handler.stopSpectrumCapture();

  @override
  Future<void> setSleepTimer(
    Duration duration, {
    required bool stopAfterCurrent,
  }) async {
    await _handler.customAction(AudioSleepTimerActions.set, <String, dynamic>{
      AudioSleepTimerFields.durationMs: duration.inMilliseconds,
      AudioSleepTimerFields.stopAfterCurrent: stopAfterCurrent,
    });
  }

  @override
  Future<void> cancelSleepTimer() async {
    await _handler.customAction(AudioSleepTimerActions.cancel);
  }

  Future<void> setPagedQueue(
    List<AudioTrack> tracks, {
    required SongListPagination pagination,
    int initialIndex = 0,
    bool forceReloadCurrent = false,
    bool deferCurrentSource = false,
  }) => _handler.setQueueData(
    tracks,
    initialIndex: initialIndex,
    forceReloadCurrent: forceReloadCurrent,
    deferCurrentSource: deferCurrentSource,
    pagination: pagination,
  );

  Future<void> retryCurrentPlayback() => _handler.retryCurrentPlayback();

  Future<Uri?> songMapFile(LyricRequest track) => _handler.songMapFile(track);

  @override
  Future<CurrentLyricStateSnapshot> getCurrentLyricState() {
    return _handler.getCurrentLyricState();
  }

  @override
  Future<void> setQueue(
    List<AudioTrack> tracks, {
    int initialIndex = 0,
    bool forceReloadCurrent = false,
    bool deferCurrentSource = false,
    bool isRadioMode = false,
    String? currentRadioId,
    String? currentRadioPlatform,
    int? currentRadioPageIndex,
  }) {
    return _handler.setQueueData(
      tracks,
      initialIndex: initialIndex,
      forceReloadCurrent: forceReloadCurrent,
      deferCurrentSource: deferCurrentSource,
      isRadioMode: isRadioMode,
      currentRadioId: currentRadioId,
      currentRadioPlatform: currentRadioPlatform,
      currentRadioPageIndex: currentRadioPageIndex,
    );
  }

  @override
  Future<void> setSource(AudioTrack track, {String? forcedQualityName}) {
    return _handler.replaceCurrentTrack(
      track,
      forcedQualityName: forcedQualityName,
    );
  }

  @override
  Future<void> playAt(int index) => _handler.playIndex(index);

  @override
  Future<void> seekToNext() => _handler.skipToNext();

  @override
  Future<void> seekToPrevious() => _handler.skipToPrevious();

  @override
  Future<void> play() => _handler.play();

  @override
  Future<void> pause() => _handler.pause();

  @override
  Future<void> stop() => _handler.stop();

  @override
  Future<void> seek(Duration position) => _handler.seek(position);

  @override
  Future<void> setVolume(double volume) => _handler.setVolumeValue(volume);

  @override
  Future<void> setSpeed(double speed) => _handler.setSpeedValue(speed);

  @override
  Future<void> setSingleLoop(bool enabled) =>
      _handler.setSingleLoopMode(enabled);

  @override
  Future<void> setShuffle(bool enabled) =>
      _handler.setShuffleModeEnabled(enabled);

  @override
  Future<void> dispose() async {}
}
