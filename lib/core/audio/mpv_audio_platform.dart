import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;
import 'package:rxdart/rxdart.dart';

import 'mpv_equalizer_settings.dart';
import 'mpv_visualizer_fft.dart';

typedef MpvPlaybackAudioInfo = ({
  String? codec,
  int? sampleRateHz,
  int? bitrateKbps,
  bool approximateBitrate,
});

@visibleForTesting
Stream<mpv.PlayerError> mpvPlaybackFailures(Stream<mpv.PlayerError> errors) =>
    errors.where(
      (error) => switch (error) {
        mpv.EndFileError() => true,
        // Engine error logs can be recoverable (for example, while seeking).
        // The kit itself uses this prefix for failed or silent audio output.
        mpv.LogError(:final prefix) => prefix == 'mpv_audio_kit',
      },
    );

/// Retains just_audio's source proxy and cache while using mpv for playback.
final class MpvAudioPlatform extends JustAudioPlatform {
  MpvAudioPlatform({MpvEqualizerSettings equalizer = MpvEqualizerSettings.off})
    : _createPlayer = mpv.Player.new,
      _equalizer = equalizer;

  @visibleForTesting
  MpvAudioPlatform.withPlayer(
    this._createPlayer, {
    MpvEqualizerSettings equalizer = MpvEqualizerSettings.off,
  }) : _equalizer = equalizer;

  final mpv.Player Function() _createPlayer;
  final _players = <String, _MpvAudioPlayer>{};
  MpvEqualizerSettings _equalizer;
  Future<void> _playerOperations = Future.value();

  static MpvAudioPlatform register({required MpvEqualizerSettings equalizer}) {
    mpv.MpvAudioKit.ensureInitialized();
    final platform = MpvAudioPlatform(equalizer: equalizer);
    JustAudioPlatform.instance = platform;
    return platform;
  }

  Future<T> _withPlayers<T>(Future<T> Function() operation) {
    final result = _playerOperations.then((_) => operation());
    _playerOperations = result.then<void>((_) {}, onError: (_, _) {});
    return result;
  }

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) =>
      _withPlayers(() async {
        if (_players[request.id] case final player?) return player;
        final player = _MpvAudioPlayer(request.id, _createPlayer());
        if (_equalizer.hasEffect) {
          try {
            await player.setEqualizer(_equalizer);
          } catch (error) {
            // A refused saved filter must not prevent playback.
            debugPrint('Could not restore MPV equalizer: $error');
          }
        }
        return _players[request.id] = player;
      });

  static MpvAudioPlatform? get active {
    final platform = JustAudioPlatform.instance;
    return platform is MpvAudioPlatform ? platform : null;
  }

  Stream<MpvPlaybackAudioInfo?> watchAudioInfo(String id) =>
      _players[id]?.watchAudioInfo() ?? Stream.value(null);

  Future<void> setMixBass(String id, double decibels) => _withPlayers(() async {
    final player = _players[id];
    if (player == null) return;
    await player.setEqualizer(_equalizer, bassCut: decibels);
  });

  Future<void> setEqualizer(MpvEqualizerSettings settings) =>
      _withPlayers(() async {
        final updated = <_MpvAudioPlayer>[];
        try {
          for (final player in _players.values) {
            await player.setEqualizer(settings);
            updated.add(player);
          }
        } catch (_) {
          for (final player in updated) {
            try {
              await player.setEqualizer(_equalizer);
            } catch (error) {
              debugPrint('Could not restore MPV equalizer: $error');
            }
          }
          rethrow;
        }
        _equalizer = settings;
      });

  @override
  Future<DisposePlayerResponse> disposePlayer(DisposePlayerRequest request) =>
      _withPlayers(() async {
        await _players.remove(request.id)?.dispose(DisposeRequest());
        return DisposePlayerResponse();
      });

  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(
    DisposeAllPlayersRequest request,
  ) => _withPlayers(() async {
    final players = _players.values.toList();
    _players.clear();
    await Future.wait(
      players.map((player) => player.dispose(DisposeRequest())),
    );
    return DisposeAllPlayersResponse();
  });
}

final class _MpvAudioPlayer extends AudioPlayerPlatform {
  _MpvAudioPlayer(super.id, this._player) {
    final stream = _player.stream;
    _subscriptions.addAll([
      stream.position.listen((_) => _emit()),
      stream.duration.listen((_) => _emit()),
      stream.buffer.listen((_) => _emit()),
      stream.buffering.listen((_) => _emit()),
      stream.completed.listen((_) => _emit()),
      _playbackFailures.listen((error) {
        if (_opened && !_loading) _emit(error: error.toString());
      }),
    ]);
  }

  final mpv.Player _player;
  late final _playbackFailures = mpvPlaybackFailures(_player.stream.error);
  final _events = StreamController<PlaybackEventMessage>();
  final _fft = StreamController<VisualizerFftCaptureMessage>.broadcast();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  StreamSubscription<VisualizerFftCaptureMessage>? _fftSubscription;
  Completer<PlayResponse>? _playback;
  Completer<String?>? _loadReady;
  Future<String?>? _defaultUserAgent;
  Duration? _loadedDuration;
  // just_audio completes play() at EOF but stays in playing mode. A source
  // loaded on the same platform player must inherit that transport intent.
  bool _playRequested = false;
  bool _opened = false;
  bool _loading = false;
  bool _disposed = false;
  int _loadGeneration = 0;

  Stream<MpvPlaybackAudioInfo?> watchAudioInfo() {
    final generation = _loadGeneration;
    final stream = _player.stream;
    int? estimatedBitrate;
    return Rx.merge<Object?>([
      stream.currentAudioTrack,
      stream.audioParams,
      stream.audioBitrate,
    ]).startWith(null).map((_) {
      if (_disposed || !_opened || _loading || generation != _loadGeneration) {
        return null;
      }
      final file = _player.state.file;
      final track = file.currentAudioTrack;
      final codec = track?.codec ?? file.audioParams.codec;
      final sampleRate = track?.sampleRate ?? file.audioParams.sampleRate;
      final averageBitrate = _toKbps(track?.demuxBitrate);
      // The instantaneous bitrate can vary with every packet. Keep one
      // estimate until the demuxer reports the average for this source.
      estimatedBitrate ??= _toKbps(file.audioBitrate);
      final bitrate = averageBitrate ?? estimatedBitrate;
      if (codec == null && sampleRate == null && bitrate == null) return null;
      return (
        codec: codec,
        sampleRateHz: sampleRate,
        bitrateKbps: bitrate,
        approximateBitrate: averageBitrate == null && bitrate != null,
      );
    }).distinct();
  }

  static int? _toKbps(double? bitsPerSecond) =>
      bitsPerSecond != null && bitsPerSecond.isFinite && bitsPerSecond >= 500
      ? (bitsPerSecond / 1000).round()
      : null;

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  @override
  Stream<VisualizerWaveformCaptureMessage> get visualizerWaveformStream =>
      const Stream.empty();

  @override
  Stream<VisualizerFftCaptureMessage> get visualizerFftStream => _fft.stream;

  void _emit({String? error}) {
    if (_disposed) return;
    final state = _player.state;
    final processingState = switch ((_loading, _opened)) {
      (true, _) => ProcessingStateMessage.loading,
      (_, false) => ProcessingStateMessage.idle,
      _ when state.playback.completed => ProcessingStateMessage.completed,
      _ when state.network.buffering => ProcessingStateMessage.buffering,
      _ => ProcessingStateMessage.ready,
    };
    _events.add(
      PlaybackEventMessage(
        processingState: processingState,
        updateTime: DateTime.now(),
        updatePosition: _opened ? state.playback.position : Duration.zero,
        bufferedPosition: _opened ? state.network.buffer : Duration.zero,
        duration: _opened && state.playback.duration > Duration.zero
            ? state.playback.duration
            : _loadedDuration,
        icyMetadata: null,
        currentIndex: _opened || _loading ? 0 : null,
        androidAudioSessionId: null,
        errorCode: error == null ? null : -1,
        errorMessage: error,
      ),
    );
    if (processingState == ProcessingStateMessage.completed || error != null) {
      _finishPlay();
    }
  }

  Future<void> setEqualizer(
    MpvEqualizerSettings settings, {
    double bassCut = 0,
  }) {
    final frequencies = MpvEqualizerSettings.frequencies;
    // The kit owns mpv's af chain and preserves it across seeks and loads.
    // Keep the same filter slots as gains change so it can update them in place.
    return _player.setAudioEffects([
      if (settings.hasEffect || bassCut > 0) ...[
        for (var band = 0; band < frequencies.length; band++)
          mpv.EqualizerEffect(
            frequency: frequencies[band],
            gain:
                (settings.enabled ? settings.gains[band] : 0.0) -
                (band < 3 ? bassCut : 0.0),
            // Match desktop and keep boosted peaks intact until the limiter.
            precision: mpv.EqualizerPrecision.f64,
            width: 1.4142135623730951, // Desktop EQ's sqrt(2) Q.
          ),
        const mpv.AlimiterEffect(limit: 0.98, level: false, latency: true),
      ],
    ]);
  }

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    final generation = ++_loadGeneration;
    // just_audio wraps even a single source in a playlist. HeAudioHandler
    // owns the real queue and sends one source to the player at a time.
    final source = switch (request.audioSourceMessage) {
      ConcatenatingAudioSourceMessage(children: [final child]) => child,
      final source => source,
    };
    final (uriSource, start, end) = switch (source) {
      UriAudioSourceMessage() => (source, null, null),
      ClippingAudioSourceMessage() => (source.child, source.start, source.end),
      _ => throw UnsupportedError(
        'Unsupported audio source: ${source.runtimeType}',
      ),
    };
    final headers = <String, String>{};
    String? userAgent;
    final sourceHeaders = uriSource.headers;
    for (final header
        in sourceHeaders?.entries ?? const <MapEntry<String, String>>[]) {
      if (header.key.toLowerCase() == 'user-agent') {
        userAgent = header.value;
      } else {
        headers[header.key] = header.value;
      }
    }
    final media = mpv.Media(
      uriSource.uri,
      httpHeaders: headers.isEmpty ? null : headers,
      start: start,
      end: end,
    );
    _loading = true;
    _opened = false;
    _loadedDuration = null;
    _emit();
    final previous = _loadReady;
    if (previous != null && !previous.isCompleted) previous.complete(null);
    final ready = _loadReady = Completer<String?>();
    var started = _player.state.network.buffering;
    final buffering = _player.stream.buffering.listen((value) {
      if (value) {
        started = true;
      } else if (started && !ready.isCompleted) {
        ready.complete(null);
      }
    });
    final errors = _playbackFailures.listen((error) {
      if (!ready.isCompleted) ready.complete(error.toString());
    });
    try {
      // mpv's generic HTTP header list uses commas as delimiters. Its
      // dedicated option preserves the original User-Agent verbatim.
      if (userAgent != null || _defaultUserAgent != null) {
        if (userAgent != null && RegExp(r'[\x00\r\n]').hasMatch(userAgent)) {
          throw ArgumentError('Invalid User-Agent: contains NUL, CR or LF');
        }
        const property = 'options/user-agent';
        final defaultUserAgent = await (_defaultUserAgent ??= _player
            .getRawProperty(property));
        if (_disposed || generation != _loadGeneration) {
          return LoadResponse(duration: null);
        }
        final value = userAgent ?? defaultUserAgent;
        if (value != null) await _player.setRawProperty(property, value);
      }
      if (_disposed || generation != _loadGeneration) {
        return LoadResponse(duration: null);
      }
      await _player.open(media, play: false);
      final error = await ready.future.timeout(const Duration(seconds: 30));
      if (_disposed || generation != _loadGeneration) {
        return LoadResponse(duration: null);
      }
      if (error != null) throw StateError(error);
      final position = request.initialPosition;
      if (position != null && position > Duration.zero) {
        await _player.seek(position);
      }
      // The native duration property can be ready before Dart's observed
      // duration catches up to FILE_LOADED.
      var duration = _player.state.playback.duration;
      if (duration <= Duration.zero) {
        final value = await _player.getRawProperty('duration');
        final seconds = value == null ? null : double.tryParse(value);
        if (seconds != null && seconds.isFinite && seconds > 0) {
          duration = Duration(microseconds: (seconds * 1000000).round());
        }
      }
      if (_disposed || generation != _loadGeneration) {
        return LoadResponse(duration: null);
      }
      _loadedDuration = duration > Duration.zero ? duration : null;
      _opened = true;
      if (_playRequested) await _player.play();
      return LoadResponse(duration: _loadedDuration);
    } catch (error) {
      if (_disposed || generation != _loadGeneration) {
        return LoadResponse(duration: null);
      }
      _finishPlay();
      throw PlatformException(code: '-1', message: error.toString());
    } finally {
      if (identical(_loadReady, ready)) _loadReady = null;
      await buffering.cancel();
      await errors.cancel();
      if (generation == _loadGeneration) {
        _loading = false;
        _emit();
      }
    }
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async {
    _playRequested = true;
    if (_playback case final playback?) return playback.future;
    final playback = _playback = Completer<PlayResponse>();
    try {
      if (_opened) {
        await _player.play();
        _emit();
      }
    } catch (error) {
      _finishPlay();
      rethrow;
    }
    return playback.future;
  }

  void _finishPlay() {
    final playback = _playback;
    _playback = null;
    playback?.complete(PlayResponse());
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    _playRequested = false;
    _finishPlay();
    if (_opened || _loading) await _player.pause();
    return PauseResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    final position = request.position;
    if (_opened && position != null) await _player.seek(position);
    return SeekResponse();
  }

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async {
    await _player.setVolume(request.volume.clamp(0.0, 1.0) * 100);
    return SetVolumeResponse();
  }

  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async {
    await _player.setRate(request.speed);
    return SetSpeedResponse();
  }

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async {
    await _player.setLoop(switch (request.loopMode) {
      LoopModeMessage.off => mpv.Loop.off,
      LoopModeMessage.one => mpv.Loop.file,
      LoopModeMessage.all => mpv.Loop.playlist,
    });
    return SetLoopModeResponse();
  }

  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest request,
  ) async => SetShuffleModeResponse();

  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
    SetAndroidAudioAttributesRequest request,
  ) async => SetAndroidAudioAttributesResponse();

  @override
  Future<SetAutomaticallyWaitsToMinimizeStallingResponse>
  setAutomaticallyWaitsToMinimizeStalling(
    SetAutomaticallyWaitsToMinimizeStallingRequest request,
  ) async => SetAutomaticallyWaitsToMinimizeStallingResponse();

  @override
  Future<StartVisualizerResponse> startVisualizer(
    StartVisualizerRequest request,
  ) async {
    await _fftSubscription?.cancel();
    if (request.enableFft) _player.setSpectrum(mpvVisualizerSpectrumSettings);
    _fftSubscription = request.enableFft
        ? _player.stream.fft
              .map(encodeMpvVisualizerFft)
              .listen(_fft.add, onError: _fft.addError)
        : null;
    return StartVisualizerResponse();
  }

  @override
  Future<StopVisualizerResponse> stopVisualizer(
    StopVisualizerRequest request,
  ) async {
    await _fftSubscription?.cancel();
    _fftSubscription = null;
    return StopVisualizerResponse();
  }

  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async {
    _disposed = true;
    final ready = _loadReady;
    if (ready != null && !ready.isCompleted) ready.complete(null);
    _finishPlay();
    await _fftSubscription?.cancel();
    await Future.wait(
      _subscriptions.map((subscription) => subscription.cancel()),
    );
    await _player.dispose();
    unawaited(_events.close());
    unawaited(_fft.close());
    return DisposeResponse();
  }
}
