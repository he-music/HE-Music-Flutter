import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_lyric_font_preset.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_color.dart';
import 'package:he_music_flutter/app/config/app_lyric_highlight_mode.dart';
import 'package:he_music_flutter/app/config/app_online_audio_quality.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/core/network/network_status_port.dart';
import 'package:he_music_flutter/features/lyrics/domain/entities/lyric_document.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';
import 'package:just_audio/just_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('续播跳过不可播歌曲并重试实际加载失败的目标', () async {
    final loads = <String>[];
    final handler = _handler(
      network: _FakeNetworkStatusPort(NetworkConnectionType.wifi),
      fetchSongUrl:
          ({required songId, required platform, quality, format}) async =>
              const <String, dynamic>{},
      setAudioSource: (source, _) async {
        final id = _sourceId(source);
        loads.add(id);
        if (id == 'last' && loads.where((id) => id == 'last').length == 1) {
          throw PlayerException(0, 'Source error', null);
        }
        return null;
      },
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);
    await handler.setQueueData(const [
      _currentTrack,
      _nextRemoteTrack,
      _lastTrack,
    ]);

    final advance = handler.handlePlaybackCompletedForTesting();
    await Future<void>.delayed(Duration.zero);
    expect(loads, ['current', 'last']);
    expect(handler.mediaItem.value?.id, 'current');
    await advance;
    expect(loads, ['current', 'last', 'last']);
    expect(handler.mediaItem.value?.id, 'last');
  });

  test('自动续播重试耗尽后，手动重试仍加载下一首', () async {
    final loads = <String>[];
    final events = <String>[];
    final seeks = <Duration>[];
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    var nextLoads = 0;
    final handler = _handler(
      network: network,
      fetchSongUrl: _fetchPlaybackUrl,
      position: (_) => const Duration(minutes: 3),
      seek: (position, _) async => seeks.add(position),
      setAudioSource: (source, _) async {
        final id = _sourceId(source);
        loads.add(id);
        if (id == 'last') {
          nextLoads += 1;
          if (nextLoads == 3) network.emit(NetworkConnectionType.offline);
          if (nextLoads <= 4) throw PlayerException(0, 'Source error', null);
        }
        return null;
      },
    );
    addTearDown(handler.disposeHandler);
    final subscription = handler.customEvent.listen((event) {
      if (event is Map && event['type'] == 'playbackTransitionError') {
        events.add(event['code'] as String);
      }
    });
    addTearDown(subscription.cancel);
    await _syncConfig(handler);
    await handler.setQueueData(const [_currentTrack, _lastTrack]);

    await handler.handlePlaybackCompletedForTesting();
    network.emit(NetworkConnectionType.wifi);
    await Future<void>.delayed(Duration.zero);

    expect(loads, ['current', 'last', 'last', 'last']);
    expect(handler.mediaItem.value?.id, 'current');
    expect(events, ['networkUnavailable']);

    await expectLater(
      handler.retryCurrentPlayback(),
      throwsA(isA<PlayerException>()),
    );
    final retry = handler.retryCurrentPlayback();
    expect(identical(handler.retryCurrentPlayback(), retry), isTrue);
    await retry;
    expect(loads, ['current', 'last', 'last', 'last', 'last', 'last']);
    expect(handler.mediaItem.value?.id, 'last');
    expect(seeks, isEmpty);
  });

  test('播完时断网，联网后继续切到下一首而不是恢复旧进度', () async {
    final loads = <String>[];
    final seeks = <Duration>[];
    var playCount = 0;
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    final handler = _handler(
      network: network,
      fetchSongUrl: _fetchPlaybackUrl,
      setAudioSource: (source, _) async {
        loads.add(_sourceId(source));
        return null;
      },
      play: (_) async => playCount += 1,
      position: (_) => const Duration(minutes: 3),
      seek: (position, _) async => seeks.add(position),
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);
    await handler.setQueueData(const [_currentTrack, _nextRemoteTrack]);
    await handler.play();
    network.emit(NetworkConnectionType.offline);

    final advance = handler.handlePlaybackCompletedForTesting();
    await Future<void>.delayed(Duration.zero);
    expect(loads, ['current']);
    network.emit(NetworkConnectionType.wifi);
    await advance;

    expect(loads, ['current', 'next']);
    expect(handler.mediaItem.value?.id, 'next');
    expect(playCount, 2);
    expect(seeks, isEmpty);
  });

  test('电台队尾播完时离线，重连后跨页续播且不恢复旧进度', () async {
    final loads = <String>[];
    final seeks = <Duration>[];
    final pages = <int>[];
    var playCount = 0;
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    final prefetchStarted = Completer<void>();
    final prefetch = Completer<List<SongInfo>>();
    final handler = _handler(
      network: network,
      fetchSongUrl: _fetchPlaybackUrl,
      fetchRadioSongs:
          ({
            required id,
            required platform,
            pageIndex = 1,
            pageSize = 50,
          }) async {
            pages.add(pageIndex);
            if (pages.length == 1) {
              prefetchStarted.complete();
              return prefetch.future;
            }
            return const [
              SongInfo(
                name: '下一页歌曲',
                subtitle: '',
                id: 'next',
                duration: 1000,
                mvId: '',
                album: null,
                artists: [],
                links: [],
                platform: 'qq',
                cover: '',
              ),
            ];
          },
      setAudioSource: (source, _) async {
        loads.add(_sourceId(source));
        return null;
      },
      play: (_) async => playCount += 1,
      seek: (position, _) async => seeks.add(position),
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);
    await handler.setQueueData(
      const [_currentTrack],
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );
    await handler.play();
    await prefetchStarted.future;
    expect(playCount, 1);

    network.emit(NetworkConnectionType.offline);
    final advance = handler.handlePlaybackCompletedForTesting();
    prefetch.completeError(StateError('connection lost'));
    await Future<void>.delayed(Duration.zero);
    expect(pages, [2]);
    expect(loads, ['current']);

    network.emit(NetworkConnectionType.wifi);
    await advance;

    // After advancing from the restored page, prefetch the following page.
    expect(pages, [2, 2, 3]);
    expect(loads, ['current', 'next']);
    expect(handler.mediaItem.value?.id, 'next');
    expect(playCount, 2);
    expect(seeks, isEmpty);
  });

  test('自动续播中引擎加载失败进入 idle 时，媒体服务仍收到缓冲状态', () async {
    final player = _ProcessingStatePlayer();
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    var nextLoads = 0;
    final handler = _handler(
      player: player,
      network: network,
      fetchSongUrl: _fetchPlaybackUrl,
      setAudioSource: (source, _) async {
        player.emit(ProcessingState.loading);
        if (_sourceId(source) == 'last' && ++nextLoads == 1) {
          network.emit(NetworkConnectionType.offline);
          player.emit(ProcessingState.idle);
          throw PlayerException(0, 'Source error', null);
        }
        player.emit(ProcessingState.ready);
        return null;
      },
    );
    addTearDown(player.dispose);
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);
    await handler.setQueueData(const [_currentTrack, _lastTrack]);
    await handler.play();

    final states = <AudioProcessingState>[];
    final subscription = handler.playbackState.listen(
      (state) => states.add(state.processingState),
    );
    addTearDown(subscription.cancel);
    final advance = handler.handlePlaybackCompletedForTesting();
    await Future<void>.delayed(Duration.zero);

    expect(player.processingState, ProcessingState.idle);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.buffering,
    );
    expect(states, isNot(contains(AudioProcessingState.idle)));

    network.emit(NetworkConnectionType.wifi);
    await advance;
    expect(handler.mediaItem.value?.id, 'last');
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
  });

  for (final (action, cancel, expectedTrack) in [
    ('暂停', (HeAudioHandler handler) => handler.pause(), 'current'),
    ('手动切歌', (HeAudioHandler handler) => handler.playIndex(2), 'last'),
    (
      '开启单曲循环',
      (HeAudioHandler handler) => handler.setSingleLoopMode(true),
      'current',
    ),
    (
      '睡眠定时到期',
      (HeAudioHandler handler) async {
        await handler.setSleepTimer(
          const Duration(minutes: 1),
          stopAfterCurrent: true,
        );
        await handler.expireSleepTimerForTesting();
      },
      'current',
    ),
  ]) {
    test('$action取消等待联网的自动续播', () async {
      final loads = <String>[];
      var playCount = 0;
      final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
      final handler = _handler(
        network: network,
        fetchSongUrl: _fetchPlaybackUrl,
        setAudioSource: (source, _) async {
          loads.add(_sourceId(source));
          return null;
        },
        play: (_) async => playCount += 1,
      );
      addTearDown(handler.disposeHandler);
      await _syncConfig(handler);
      await handler.setQueueData(const [
        _currentTrack,
        _nextRemoteTrack,
        _lastTrack,
      ]);
      await handler.play();
      network.emit(NetworkConnectionType.offline);
      final advance = handler.handlePlaybackCompletedForTesting();
      await Future<void>.delayed(Duration.zero);

      await cancel(handler);
      network.emit(NetworkConnectionType.wifi);
      await advance;
      await Future<void>.delayed(Duration.zero);

      expect(loads, ['current', if (expectedTrack == 'last') 'last']);
      expect(handler.mediaItem.value?.id, expectedTrack);
      expect(playCount, expectedTrack == 'last' ? 2 : 1);
    });
  }

  test('离线解析快速失败且不消耗 URL 请求', () async {
    final network = _FakeNetworkStatusPort(NetworkConnectionType.offline);
    var fetchCount = 0;
    final handler = _handler(
      network: network,
      fetchSongUrl:
          ({required songId, required platform, quality, format}) async {
            fetchCount += 1;
            return const <String, dynamic>{'url': 'https://audio/song.mp3'};
          },
    );
    addTearDown(handler.disposeHandler);
    final events = <Map<dynamic, dynamic>>[];
    final subscription = handler.customEvent.listen((event) {
      if (event is Map && event['type'] == 'playbackTransitionError') {
        events.add(event);
      }
    });
    addTearDown(subscription.cancel);
    await _syncConfig(handler);

    await expectLater(
      handler.setQueueData(const <AudioTrack>[
        AudioTrack(id: 'song-1', title: '歌曲', url: '', platform: 'qq'),
      ]),
      throwsA(anything),
    );

    await Future<void>.delayed(Duration.zero);
    expect(fetchCount, 0);
    expect(events, hasLength(1));
    expect(events.single['code'], 'networkUnavailable');
    expect(events.single['retryable'], isTrue);
    expect(events.single['transitionId'], isA<int>());
  });

  test('初始网络查询的旧结果不覆盖较新的断网事件', () async {
    final initialCurrent = Completer<NetworkConnectionType>();
    final network = _FakeNetworkStatusPort(
      NetworkConnectionType.wifi,
      currentFuture: initialCurrent.future,
    );
    var fetchCount = 0;
    final handler = _handler(
      network: network,
      fetchSongUrl:
          ({required songId, required platform, quality, format}) async {
            fetchCount += 1;
            return const <String, dynamic>{'url': 'https://audio/song.mp3'};
          },
    );
    addTearDown(handler.disposeHandler);

    network.emit(NetworkConnectionType.offline);
    initialCurrent.complete(NetworkConnectionType.wifi);
    await Future<void>.delayed(Duration.zero);
    await _syncConfig(handler);

    await expectLater(
      handler.setQueueData(const <AudioTrack>[
        AudioTrack(id: 'song-1', title: '歌曲', url: '', platform: 'qq'),
      ]),
      throwsA(anything),
    );
    expect(fetchCount, 0);
  });

  test('URL 请求失败期间断网后不继续自动重试', () async {
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    var fetchCount = 0;
    final handler = _handler(
      network: network,
      fetchSongUrl: ({required songId, required platform, quality, format}) {
        fetchCount += 1;
        network.emit(NetworkConnectionType.offline);
        throw DioException(
          requestOptions: RequestOptions(path: '/song/url'),
          type: DioExceptionType.connectionError,
        );
      },
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);

    await expectLater(
      handler.setQueueData(const <AudioTrack>[
        AudioTrack(id: 'song-1', title: '歌曲', url: '', platform: 'qq'),
      ]),
      throwsA(anything),
    );

    expect(fetchCount, 1);
  });

  test('断网失败后联网强刷 URL、恢复进度并尊重暂停意图', () async {
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    var fetchCount = 0;
    var playCount = 0;
    var sourceCount = 0;
    var currentPosition = const Duration(seconds: 42);
    final seeks = <Duration>[];
    final recovered = Completer<void>();
    final handler = _handler(
      network: network,
      fetchSongUrl:
          ({required songId, required platform, quality, format}) async {
            fetchCount += 1;
            return <String, dynamic>{
              'url': 'https://audio/song-$fetchCount.mp3',
            };
          },
      setAudioSource: (source, player) async {
        sourceCount += 1;
        if (sourceCount == 2 && !recovered.isCompleted) {
          recovered.complete();
        }
        return null;
      },
      play: (player) async {
        playCount += 1;
      },
      pause: (player) async {},
      position: (player) => currentPosition,
      seek: (position, player) async {
        seeks.add(position);
        currentPosition = position;
      },
    );
    addTearDown(handler.disposeHandler);
    final recoveryEvents = <Map<dynamic, dynamic>>[];
    final recoverySubscription = handler.customEvent.listen((event) {
      if (event is Map && event['type'] == 'playbackTransitionRecovered') {
        recoveryEvents.add(event);
      }
    });
    addTearDown(recoverySubscription.cancel);
    await _syncConfig(handler);
    await handler.setQueueData(const <AudioTrack>[
      AudioTrack(id: 'song-1', title: '歌曲', url: '', platform: 'qq'),
    ]);
    await handler.play();
    await Future<void>.delayed(Duration.zero);
    expect(playCount, 1);

    network.emit(NetworkConnectionType.offline);
    handler.handlePlaybackErrorForTesting(StateError('stream failed'));
    await handler.pause();
    network.emit(NetworkConnectionType.wifi);
    await recovered.future;
    await Future<void>.delayed(Duration.zero);

    expect(fetchCount, 2);
    expect(sourceCount, 2);
    expect(seeks, <Duration>[const Duration(seconds: 42)]);
    expect(playCount, 1);
    expect(recoveryEvents, hasLength(1));
    expect(recoveryEvents.single['transitionId'], isA<int>());
  });

  test('联网恢复和重复手动重试共享一个加载 Future', () async {
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    var fetchCount = 0;
    final recoveryPayload = Completer<Map<String, dynamic>>();
    final handler = _handler(
      network: network,
      fetchSongUrl: ({required songId, required platform, quality, format}) {
        fetchCount += 1;
        if (fetchCount == 1) {
          return Future<Map<String, dynamic>>.value(const <String, dynamic>{
            'url': 'https://audio/first.mp3',
          });
        }
        return recoveryPayload.future;
      },
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);
    await handler.setQueueData(const <AudioTrack>[
      AudioTrack(id: 'song-1', title: '歌曲', url: '', platform: 'qq'),
    ]);

    network.emit(NetworkConnectionType.offline);
    handler.handlePlaybackErrorForTesting(StateError('stream failed'));
    network.emit(NetworkConnectionType.wifi);
    final first = handler.retryCurrentPlayback();
    final second = handler.retryCurrentPlayback();

    expect(identical(first, second), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(fetchCount, 2);
    recoveryPayload.complete(const <String, dynamic>{
      'url': 'https://audio/recovered.mp3',
    });
    await first;
    expect(fetchCount, 2);
  });

  test('手动恢复失败向调用方传递并保留后续重试机会', () async {
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    var fetchCount = 0;
    final handler = _handler(
      network: network,
      fetchSongUrl: ({required songId, required platform, quality, format}) {
        fetchCount += 1;
        if (fetchCount == 1) {
          return Future<Map<String, dynamic>>.value(const <String, dynamic>{
            'url': 'https://audio/first.mp3',
          });
        }
        throw StateError('recovery failed');
      },
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);
    await handler.setQueueData(const <AudioTrack>[
      AudioTrack(id: 'song-1', title: '歌曲', url: '', platform: 'qq'),
    ]);

    network.emit(NetworkConnectionType.offline);
    handler.handlePlaybackErrorForTesting(StateError('stream failed'));
    network.emit(NetworkConnectionType.wifi);

    await expectLater(handler.retryCurrentPlayback(), throwsStateError);
    expect(fetchCount, 2);
  });

  test('切歌后新恢复不被旧歌曲未完成的恢复阻塞', () async {
    final network = _FakeNetworkStatusPort(NetworkConnectionType.wifi);
    final oldRecovery = Completer<Map<String, dynamic>>();
    final newRecovery = Completer<Map<String, dynamic>>();
    final requests = <String>[];
    final handler = _handler(
      network: network,
      fetchSongUrl: ({required songId, required platform, quality, format}) {
        requests.add(songId);
        final requestCount = requests.where((id) => id == songId).length;
        if (requestCount == 1) {
          return Future<Map<String, dynamic>>.value(<String, dynamic>{
            'url': 'https://audio/$songId-first.mp3',
          });
        }
        return songId == 'song-1' ? oldRecovery.future : newRecovery.future;
      },
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);
    await handler.setQueueData(const <AudioTrack>[
      AudioTrack(id: 'song-1', title: '歌曲 1', url: '', platform: 'qq'),
    ]);

    network.emit(NetworkConnectionType.offline);
    handler.handlePlaybackErrorForTesting(StateError('stream failed'));
    network.emit(NetworkConnectionType.wifi);
    await Future<void>.delayed(Duration.zero);
    expect(requests, <String>['song-1', 'song-1']);

    await handler.setQueueData(const <AudioTrack>[
      AudioTrack(id: 'song-2', title: '歌曲 2', url: '', platform: 'qq'),
    ]);
    network.emit(NetworkConnectionType.offline);
    handler.handlePlaybackErrorForTesting(StateError('stream failed'));
    network.emit(NetworkConnectionType.wifi);
    final retry = handler.retryCurrentPlayback();
    await Future<void>.delayed(Duration.zero);

    expect(requests, <String>['song-1', 'song-1', 'song-2', 'song-2']);
    newRecovery.complete(const <String, dynamic>{
      'url': 'https://audio/song-2-recovered.mp3',
    });
    await retry;
    oldRecovery.complete(const <String, dynamic>{
      'url': 'https://audio/song-1-stale.mp3',
    });
    await Future<void>.delayed(Duration.zero);
  });

  test('离线状态不阻止本地音源加载', () async {
    final network = _FakeNetworkStatusPort(NetworkConnectionType.offline);
    var sourceCount = 0;
    final handler = _handler(
      network: network,
      fetchSongUrl:
          ({required songId, required platform, quality, format}) async =>
              throw StateError('不应请求远程 URL'),
      setAudioSource: (source, player) async {
        sourceCount += 1;
        return null;
      },
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(handler);

    await handler.setQueueData(const <AudioTrack>[
      AudioTrack(id: 'local-1', title: '本地歌曲', url: '', path: '/tmp/song.mp3'),
    ]);

    expect(sourceCount, 1);
  });

  test('网络切换不重载当前歌曲，后续强刷使用对应音质', () async {
    final network = _FakeNetworkStatusPort(NetworkConnectionType.cellular);
    final requestedQualities = <int?>[];
    final handler = _handler(
      network: network,
      fetchSongUrl:
          ({required songId, required platform, quality, format}) async {
            requestedQualities.add(quality);
            return <String, dynamic>{
              'url': 'https://audio/$quality.${format ?? 'mp3'}',
            };
          },
    );
    addTearDown(handler.disposeHandler);
    await _syncConfig(
      handler,
      wifiQuality: AppOnlineAudioQuality.flac,
      cellularQuality: AppOnlineAudioQuality.mp3128,
    );
    const track = AudioTrack(
      id: 'song-1',
      title: '歌曲',
      url: '',
      platform: 'qq',
      links: <LinkInfo>[
        LinkInfo(name: '128k', quality: 128, format: 'mp3', size: '1', url: ''),
        LinkInfo(
          name: 'FLAC',
          quality: 999,
          format: 'flac',
          size: '1',
          url: '',
        ),
      ],
    );

    await handler.setQueueData(const <AudioTrack>[track]);
    network.emit(NetworkConnectionType.wifi);
    await Future<void>.delayed(Duration.zero);
    expect(requestedQualities, <int?>[128]);

    await handler.setQueueData(const <AudioTrack>[
      track,
    ], forceReloadCurrent: true);
    expect(requestedQualities, <int?>[128, 999]);
  });
}

const _currentTrack = AudioTrack(
  id: 'current',
  title: '当前歌曲',
  url: 'https://audio/current.mp3',
);
const _nextRemoteTrack = AudioTrack(
  id: 'next',
  title: '下一首',
  url: '',
  platform: 'qq',
);
const _lastTrack = AudioTrack(
  id: 'last',
  title: '最后一首',
  url: 'https://audio/last.mp3',
);

String _sourceId(AudioSource source) =>
    ((source as UriAudioSource).tag as MediaItem).id;

Future<Map<String, dynamic>> _fetchPlaybackUrl({
  required String songId,
  required String platform,
  int? quality,
  String? format,
}) async => {'url': 'https://audio/$songId.mp3'};

HeAudioHandler _handler({
  AudioPlayer? player,
  required _FakeNetworkStatusPort network,
  required HeAudioHandlerFetchSongUrl fetchSongUrl,
  HeAudioHandlerFetchRadioSongs? fetchRadioSongs,
  HeAudioHandlerSetAudioSource? setAudioSource,
  HeAudioHandlerPlay? play,
  HeAudioHandlerPause? pause,
  HeAudioHandlerPosition? position,
  HeAudioHandlerSeek? seek,
}) {
  return HeAudioHandler(
    player: player,
    networkStatusPort: network,
    fetchSongUrlOverride: fetchSongUrl,
    fetchRadioSongsOverride: fetchRadioSongs,
    fetchLyricsOverride:
        ({
          required String trackId,
          String? platform,
          String? localPath,
        }) async => const LyricDocument.empty(),
    setAudioSourceOverride: setAudioSource ?? (source, player) async => null,
    playOverride: play ?? (player) async {},
    pauseOverride: pause,
    positionOverride: position,
    seekOverride: seek,
    disposeOverride: (player) async {},
  );
}

Future<void> _syncConfig(
  HeAudioHandler handler, {
  AppOnlineAudioQuality wifiQuality = AppOnlineAudioQuality.auto,
  AppOnlineAudioQuality cellularQuality = AppOnlineAudioQuality.mp3320,
}) {
  return handler.syncConfig(
    apiBaseUrl: 'https://api.test',
    authToken: null,
    wifiQualityPreference: wifiQuality,
    cellularQualityPreference: cellularQuality,
    lastSelectedQualityName: null,
    enableDesktopLyric: false,
    enableDesktopLyricLock: false,
    lyricHighlightMode: AppLyricHighlightMode.preset,
    lyricHighlightPresetColorValue: AppLyricHighlightColor.sky.color.toARGB32(),
    lyricHighlightCustomColorValue: null,
    lyricFontPresetIndex: AppLyricFontPreset.medium.index,
    enableWordByWordLyric: false,
  );
}

class _ProcessingStatePlayer extends AudioPlayer {
  final _states = StreamController<PlayerState>.broadcast(sync: true);

  @override
  Stream<PlayerState> get playerStateStream => _states.stream;

  @override
  ProcessingState processingState = ProcessingState.idle;

  void emit(ProcessingState state) {
    processingState = state;
    _states.add(PlayerState(playing, state));
  }

  @override
  Future<void> dispose() async {
    await _states.close();
    await super.dispose();
  }
}

class _FakeNetworkStatusPort implements NetworkStatusPort {
  _FakeNetworkStatusPort(
    this._current, {
    Future<NetworkConnectionType>? currentFuture,
  }) : _currentFuture = currentFuture;

  final StreamController<NetworkConnectionType> _controller =
      StreamController<NetworkConnectionType>.broadcast(sync: true);
  final Future<NetworkConnectionType>? _currentFuture;
  NetworkConnectionType _current;

  @override
  Stream<NetworkConnectionType> get changes => _controller.stream;

  @override
  Future<NetworkConnectionType> current() async =>
      await (_currentFuture ?? Future<NetworkConnectionType>.value(_current));

  @override
  NetworkConnectionType get lastKnown => _current;

  void emit(NetworkConnectionType value) {
    _current = value;
    _controller.add(value);
  }
}
