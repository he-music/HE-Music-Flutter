import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/audio_sleep_timer.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('目标音源装载成功前不提交正式索引', () async {
    final targetLoad = Completer<Duration?>();
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) {
        return _sourceId(source) == 'song-1'
            ? targetLoad.future
            : Future<Duration?>.value(null);
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(2));

    final switching = handler.playIndex(1);
    await Future<void>.delayed(Duration.zero);

    expect(handler.mediaItem.value?.id, 'song-0');
    expect(handler.playbackState.value.queueIndex, 0);

    targetLoad.complete(const Duration(minutes: 3));
    await switching;

    expect(handler.mediaItem.value?.id, 'song-1');
    expect(handler.playbackState.value.queueIndex, 1);
  });

  test('同一音源代次的重复 completed 只推进一次', () async {
    final nextLoad = Completer<Duration?>();
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) {
        return _sourceId(source) == 'song-1'
            ? nextLoad.future
            : Future<Duration?>.value(null);
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(3));

    final first = handler.handlePlaybackCompletedForTesting();
    final duplicate = handler.handlePlaybackCompletedForTesting();
    await duplicate;
    nextLoad.complete(null);
    await first;

    expect(handler.mediaItem.value?.id, 'song-1');
    expect(handler.playbackState.value.queueIndex, 1);
  });

  test('定时到点直接暂停播放并清理状态', () async {
    var pauseCount = 0;
    final states = <SleepTimerState>[];
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async => null,
      pause: (player) async {
        pauseCount += 1;
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(2));
    final subscription = _recordSleepTimerStates(handler, states);
    addTearDown(subscription.cancel);

    await handler.customAction(AudioSleepTimerActions.set, <String, dynamic>{
      AudioSleepTimerFields.durationMs: 60000,
      AudioSleepTimerFields.stopAfterCurrent: false,
    });
    await Future<void>.delayed(Duration.zero);

    expect(states.last.isActive, isTrue);
    await handler.expireSleepTimerForTesting();
    await Future<void>.delayed(Duration.zero);

    expect(pauseCount, 1);
    expect(handler.currentSleepTimerState.isActive, isFalse);
    expect(states.last, SleepTimerState.inactive);
    expect(handler.playbackState.value.queueIndex, 0);
  });

  test('定时到点后可等待当前歌曲播完再暂停', () async {
    var pauseCount = 0;
    final loadedIds = <String>[];
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async {
        loadedIds.add(_sourceId(source));
        return null;
      },
      pause: (player) async {
        pauseCount += 1;
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(3));

    await handler.customAction(AudioSleepTimerActions.set, <String, dynamic>{
      AudioSleepTimerFields.durationMs: 60000,
      AudioSleepTimerFields.stopAfterCurrent: true,
    });
    await handler.expireSleepTimerForTesting();

    expect(pauseCount, 0);
    expect(handler.currentSleepTimerState.waitingForTrackEnd, isTrue);

    await handler.handlePlaybackCompletedForTesting();
    await handler.handlePlaybackCompletedForTesting();

    expect(pauseCount, 1);
    expect(handler.currentSleepTimerState.isActive, isFalse);
    expect(handler.playbackState.value.queueIndex, 0);
    expect(loadedIds, <String>['song-0']);
  });

  test('定时等待本首结束后手动切歌会清理等待标记', () async {
    var pauseCount = 0;
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async => null,
      pause: (player) async {
        pauseCount += 1;
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(3));

    await handler.customAction(AudioSleepTimerActions.set, <String, dynamic>{
      AudioSleepTimerFields.durationMs: 60000,
      AudioSleepTimerFields.stopAfterCurrent: true,
    });
    await handler.expireSleepTimerForTesting();

    expect(handler.currentSleepTimerState.waitingForTrackEnd, isTrue);

    await handler.playIndex(1);

    expect(handler.currentSleepTimerState.isActive, isFalse);
    expect(handler.playbackState.value.queueIndex, 1);
    expect(pauseCount, 0);
  });

  test('手动下一曲取消正在准备的自动切歌并越过自动目标', () async {
    final automaticLoad = Completer<Duration?>();
    final automaticStarted = Completer<void>();
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) {
        if (_sourceId(source) == 'song-1') {
          if (!automaticStarted.isCompleted) automaticStarted.complete();
          return automaticLoad.future;
        }
        return Future<Duration?>.value(null);
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(4));

    final automatic = handler.handlePlaybackCompletedForTesting();
    try {
      await automaticStarted.future.timeout(const Duration(seconds: 3));
      final manualCommit = handler.mediaItem.firstWhere(
        (item) => item?.id == 'song-2',
      );
      await handler.skipToNext();
      await manualCommit.timeout(const Duration(seconds: 3));

      expect(handler.mediaItem.value?.id, 'song-2');
      expect(handler.playbackState.value.queueIndex, 2);
    } finally {
      automaticLoad.complete(null);
      await automatic;
    }
    expect(handler.mediaItem.value?.id, 'song-2');
  });

  test('500ms 批次内五次下一曲只提交最终目标', () async {
    final loadedIds = <String>[];
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async {
        loadedIds.add(_sourceId(source));
        return null;
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(7));
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    for (var index = 0; index < 5; index += 1) {
      await handler.skipToNext();
    }
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents.map((event) => event['targetTrackId']), <String>[
      'song-1',
      'song-2',
      'song-3',
      'song-4',
      'song-5',
    ]);
    expect(handler.mediaItem.value?.id, 'song-0');
    expect(handler.playbackState.value.queueIndex, 0);

    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(handler.mediaItem.value?.id, 'song-5');
    expect(loadedIds, <String>['song-0', 'song-5']);
  });

  test('下一下一上一从 B 聚合到 C', () async {
    final loadedIds = <String>[];
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async {
        loadedIds.add(_sourceId(source));
        return null;
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(5), initialIndex: 1);
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    await handler.skipToNext();
    await handler.skipToNext();
    await handler.skipToPrevious();
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents.map((event) => event['targetTrackId']), <String>[
      'song-2',
      'song-3',
      'song-2',
    ]);

    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(handler.mediaItem.value?.id, 'song-2');
    expect(loadedIds, <String>['song-1', 'song-2']);
  });

  test('单次下一曲应在 debounce 前发布目标且不提交正式索引', () async {
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async => null,
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(3));
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    await handler.skipToNext();
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents, hasLength(1));
    expect(targetEvents.single['status'], 'pending');
    expect(targetEvents.single['targetIndex'], 1);
    expect(targetEvents.single['targetTrackId'], 'song-1');
    expect(targetEvents.single['targetTrackPlatform'], 'local');
    expect(handler.mediaItem.value?.id, 'song-0');
    expect(handler.playbackState.value.queueIndex, 0);

    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(handler.mediaItem.value?.id, 'song-1');
  });

  test('上一曲应从队首立即预览并提交队尾歌曲', () async {
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async => null,
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(4));
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    await handler.skipToPrevious();
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents.single['targetIndex'], 3);
    expect(targetEvents.single['targetTrackId'], 'song-3');
    expect(handler.playbackState.value.queueIndex, 0);

    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(handler.playbackState.value.queueIndex, 3);
  });

  test('随机模式发布的目标应与最终提交索引一致', () async {
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = HeAudioHandler(
      randomOverride: Random(7),
      setAudioSourceOverride: (source, player) async => null,
      playOverride: (player) async {},
      disposeOverride: (player) async {},
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(5));
    await handler.setShuffleModeEnabled(true);
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    await handler.skipToNext();
    await Future<void>.delayed(Duration.zero);
    final targetIndex = targetEvents.single['targetIndex'] as int;

    expect(targetIndex, isNot(0));
    expect(targetEvents.single['targetTrackId'], 'song-$targetIndex');
    expect(handler.playbackState.value.queueIndex, 0);

    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(handler.playbackState.value.queueIndex, targetIndex);
  });

  test('其他播放操作应清除尚未提交的手动目标', () async {
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async => null,
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(4));
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    await handler.skipToNext();
    await Future<void>.delayed(Duration.zero);
    await handler.playIndex(3);
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents.map((event) => event['status']), <String>[
      'pending',
      'cleared',
    ]);
    expect(
      targetEvents.last['transitionId'],
      greaterThan(targetEvents.first['transitionId'] as int),
    );
    expect(handler.mediaItem.value?.id, 'song-3');
  });

  test('旧音源延迟完成不得清理或覆盖更新的手动目标', () async {
    final firstLoad = Completer<Duration?>();
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) {
        return _sourceId(source) == 'song-1'
            ? firstLoad.future
            : Future<Duration?>.value(null);
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(4));
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    await handler.skipToNext();
    await Future<void>.delayed(const Duration(milliseconds: 170));
    await handler.skipToNext();
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(
      targetEvents
          .where((event) => event['status'] == 'pending')
          .map((event) => event['targetTrackId']),
      <String>['song-1', 'song-2'],
    );
    expect(handler.mediaItem.value?.id, 'song-2');

    firstLoad.complete(null);
    await Future<void>.delayed(Duration.zero);
    expect(handler.mediaItem.value?.id, 'song-2');
    expect(targetEvents.last['status'], 'pending');
  });

  test('预加载与正式切歌共享同一个 URL in-flight', () async {
    final secondUrl = Completer<Map<String, dynamic>>();
    final requestCounts = <String, int>{};
    final handler = HeAudioHandler(
      fetchSongUrlOverride:
          ({
            required String songId,
            required String platform,
            int? quality,
            String? format,
          }) {
            requestCounts.update(
              songId,
              (count) => count + 1,
              ifAbsent: () => 1,
            );
            if (songId == 'song-1') {
              return secondUrl.future;
            }
            return Future<Map<String, dynamic>>.value(<String, dynamic>{
              'url': 'https://audio.example.com/$songId.mp3',
            });
          },
      setAudioSourceOverride: (source, player) async => null,
      playOverride: (player) async {},
      disposeOverride: (player) async {},
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_remoteQueue(2));
    await Future<void>.delayed(Duration.zero);

    expect(requestCounts['song-1'], 1);
    await handler.skipToNext();
    await Future<void>.delayed(const Duration(milliseconds: 170));
    expect(requestCounts['song-1'], 1);

    secondUrl.complete(<String, dynamic>{
      'url': 'https://audio.example.com/song-1.mp3',
    });
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(handler.mediaItem.value?.id, 'song-1');
    expect(requestCounts['song-1'], 1);
  });

  test('全局网络失败停留目标且不扫描后续歌曲', () async {
    final requestedIds = <String>[];
    final errors = <Map<dynamic, dynamic>>[];
    final transitionError = Completer<Map<dynamic, dynamic>>();
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = HeAudioHandler(
      fetchSongUrlOverride:
          ({
            required String songId,
            required String platform,
            int? quality,
            String? format,
          }) async {
            requestedIds.add(songId);
            if (songId == 'song-1') {
              throw DioException(
                requestOptions: RequestOptions(path: '/v1/song/url'),
                type: DioExceptionType.connectionError,
              );
            }
            return <String, dynamic>{
              'url': 'https://audio.example.com/$songId.mp3',
            };
          },
      setAudioSourceOverride: (source, player) async => null,
      playOverride: (player) async {},
      disposeOverride: (player) async {},
    );
    final subscription = handler.customEvent.listen((event) {
      if (event is Map) {
        if (event['type'] == 'playbackTransitionError') {
          errors.add(event);
          if (!transitionError.isCompleted) {
            transitionError.complete(event);
          }
        } else if (event['type'] == 'manualSkipTarget') {
          targetEvents.add(event);
        }
      }
    });
    addTearDown(subscription.cancel);
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_remoteQueue(3));
    await Future<void>.delayed(Duration.zero);

    await handler.skipToNext();
    final transitionErrorEvent = await transitionError.future.timeout(
      const Duration(seconds: 2),
    );

    expect(handler.mediaItem.value?.id, 'song-0');
    expect(requestedIds, isNot(contains('song-2')));
    expect(errors, hasLength(1));
    expect(transitionErrorEvent['code'], 'globalTransient');
    expect(targetEvents.map((event) => event['status']), <String>[
      'pending',
      'cleared',
    ]);

    await handler.skipToNext();
    await Future<void>.delayed(Duration.zero);
    expect(targetEvents.last['targetTrackId'], 'song-1');
  });

  test('电台队尾手动下一曲应先发布未知目标再更新准确歌曲', () async {
    final radioPage = Completer<List<SongInfo>>();
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = HeAudioHandler(
      fetchSongUrlOverride:
          ({
            required String songId,
            required String platform,
            int? quality,
            String? format,
          }) async => <String, dynamic>{
            'url': 'https://audio.example.com/$songId.mp3',
          },
      fetchRadioSongsOverride:
          ({
            required String id,
            required String platform,
            int pageIndex = 1,
            int pageSize = 50,
          }) => radioPage.future,
      setAudioSourceOverride: (source, player) async => null,
      playOverride: (player) async {},
      disposeOverride: (player) async {},
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(
      _remoteQueue(1),
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    await handler.skipToNext();
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents.single['status'], 'pending');
    expect(targetEvents.single['targetIndex'], isNull);
    expect(targetEvents.single['targetTrackId'], isNull);

    radioPage.complete(const <SongInfo>[
      SongInfo(
        name: '下一页歌曲',
        subtitle: '',
        id: 'song-1',
        duration: 1000,
        mvId: '',
        album: null,
        artists: <SongInfoArtistInfo>[],
        links: <LinkInfo>[],
        platform: 'qq',
        cover: '',
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents.last['targetIndex'], 1);
    expect(targetEvents.last['targetTrackId'], 'song-1');
    expect(handler.mediaItem.value?.id, 'song-1');
  });

  test('电台补页中再次下一曲应以新 transition 保持目标 pending', () async {
    final radioPage = Completer<List<SongInfo>>();
    final targetEvents = <Map<dynamic, dynamic>>[];
    final handler = HeAudioHandler(
      fetchSongUrlOverride:
          ({
            required String songId,
            required String platform,
            int? quality,
            String? format,
          }) async => <String, dynamic>{
            'url': 'https://audio.example.com/$songId.mp3',
          },
      fetchRadioSongsOverride:
          ({
            required String id,
            required String platform,
            int pageIndex = 1,
            int pageSize = 50,
          }) => radioPage.future,
      setAudioSourceOverride: (source, player) async => null,
      playOverride: (player) async {},
      disposeOverride: (player) async {},
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(
      _remoteQueue(1),
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );
    final subscription = _recordManualSkipTargets(handler, targetEvents);
    addTearDown(subscription.cancel);

    await handler.skipToNext();
    await handler.skipToNext();
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents.map((event) => event['status']), <String>[
      'pending',
      'cleared',
      'pending',
    ]);
    final firstTransitionId = targetEvents.first['transitionId'] as int;
    expect(targetEvents[1]['transitionId'], firstTransitionId);
    final latestTransitionId = targetEvents.last['transitionId'] as int;
    expect(latestTransitionId, greaterThan(firstTransitionId));

    radioPage.complete(const <SongInfo>[
      SongInfo(
        name: '下一页歌曲',
        subtitle: '',
        id: 'song-1',
        duration: 1000,
        mvId: '',
        album: null,
        artists: <SongInfoArtistInfo>[],
        links: <LinkInfo>[],
        platform: 'qq',
        cover: '',
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(targetEvents.last['status'], 'pending');
    expect(targetEvents.last['transitionId'], latestTransitionId);
    expect(targetEvents.last['targetTrackId'], 'song-1');
    expect(handler.mediaItem.value?.id, 'song-1');
  });

  test('电台队尾 completed 复用补页请求并继续播放', () async {
    final radioPage = Completer<List<SongInfo>>();
    final requestedPages = <int>[];
    final handler = HeAudioHandler(
      fetchSongUrlOverride:
          ({
            required String songId,
            required String platform,
            int? quality,
            String? format,
          }) async => <String, dynamic>{
            'url': 'https://audio.example.com/$songId.mp3',
          },
      fetchRadioSongsOverride:
          ({
            required String id,
            required String platform,
            int pageIndex = 1,
            int pageSize = 50,
          }) {
            requestedPages.add(pageIndex);
            return radioPage.future;
          },
      setAudioSourceOverride: (source, player) async => null,
      playOverride: (player) async {},
      disposeOverride: (player) async {},
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(
      _remoteQueue(1),
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );
    await Future<void>.delayed(Duration.zero);

    final completion = handler.handlePlaybackCompletedForTesting();
    radioPage.complete(const <SongInfo>[
      SongInfo(
        name: '下一页歌曲',
        subtitle: '',
        id: 'song-1',
        duration: 1000,
        mvId: '',
        album: null,
        artists: <SongInfoArtistInfo>[],
        links: <LinkInfo>[],
        platform: 'qq',
        cover: '',
      ),
    ]);
    await completion;

    expect(requestedPages.where((page) => page == 2), hasLength(1));
    expect(handler.mediaItem.value?.id, 'song-1');
    expect(handler.playbackState.value.queueIndex, 1);
  });

  test('电台满队列补页裁剪后，使用移动后的当前索引预加载下一首', () async {
    final resolved = <String>[];
    final nextPreload = Completer<void>();
    final page = Completer<List<SongInfo>>();
    final handler = HeAudioHandler(
      fetchSongUrlOverride:
          ({required songId, required platform, quality, format}) async {
            resolved.add(songId);
            if (songId != 'song-999' && !nextPreload.isCompleted) {
              nextPreload.complete();
            }
            return {'url': 'https://audio.example.com/$songId.mp3'};
          },
      fetchRadioSongsOverride:
          ({required id, required platform, pageIndex = 1, pageSize = 50}) =>
              pageIndex == 2 ? page.future : Future.value(const []),
      setAudioSourceOverride: (_, _) async => null,
      playOverride: (_) async {},
      disposeOverride: (_) async {},
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(
      _remoteQueue(1000),
      initialIndex: 999,
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );
    expect(resolved, ['song-999']);

    page.complete([_radioSong('song-1000')]);
    await nextPreload.future.timeout(const Duration(seconds: 2));
    expect(resolved, ['song-999', 'song-1000']);
    expect(handler.playbackState.value.queueIndex, 998);
    expect(handler.queue.value, hasLength(1000));
    await handler.handlePlaybackCompletedForTesting();
    expect(handler.mediaItem.value?.id, 'song-1000');
    expect(resolved, ['song-999', 'song-1000']);
  });

  test('诊断日志包含事务字段但不包含完整 URL 或凭证', () async {
    final logs = <String>[];
    final handler = HeAudioHandler(
      logOverride: logs.add,
      fetchSongUrlOverride:
          ({
            required String songId,
            required String platform,
            int? quality,
            String? format,
          }) async => <String, dynamic>{
            'url': 'https://audio.example.com/$songId.mp3?token=secret-token',
          },
      setAudioSourceOverride: (source, player) async => null,
      disposeOverride: (player) async {},
    );
    addTearDown(handler.disposeHandler);

    await handler.setQueueData(_remoteQueue(1));

    final output = logs.join('\n');
    expect(output, contains('transitionId='));
    expect(output, contains('sourceGeneration='));
    expect(output, isNot(contains('https://')));
    expect(output, isNot(contains('secret-token')));
    expect(output, isNot(contains('Bearer')));
  });

  test('重新打开同一电台后，旧队列的迟到分页不能被复用', () async {
    final oldPage = Completer<List<SongInfo>>();
    final newPage = Completer<List<SongInfo>>();
    final freshRequest = Completer<void>();
    var requests = 0;
    final handler = HeAudioHandler(
      fetchSongUrlOverride:
          ({required songId, required platform, quality, format}) async => {
            'url': 'https://audio.example.com/$songId.mp3',
          },
      fetchRadioSongsOverride:
          ({required id, required platform, pageIndex = 1, pageSize = 50}) {
            if (pageIndex != 2) return Future.value(const []);
            if (++requests == 1) return oldPage.future;
            freshRequest.complete();
            return newPage.future;
          },
      setAudioSourceOverride: (_, _) async => null,
      disposeOverride: (_) async {},
    );
    addTearDown(handler.disposeHandler);
    Future<void> openRadio(AudioTrack first) => handler.setQueueData(
      [first],
      isRadioMode: true,
      currentRadioId: 'radio-1',
      currentRadioPlatform: 'qq',
      currentRadioPageIndex: 1,
    );

    final [first, replacement] = _remoteQueue(2);
    await openRadio(first);
    await openRadio(replacement);
    await freshRequest.future.timeout(const Duration(seconds: 2));
    oldPage.complete([_radioSong('stale')]);
    newPage.complete([_radioSong('fresh')]);
    await handler.queue.firstWhere(
      (items) => items.any((item) => item.id == 'fresh'),
    );
    expect(handler.queue.value.map((item) => item.id), [
      replacement.id,
      'fresh',
    ]);
  });

  test('切歌复用进行中的预解析，并等到播放器实际 ready 才记录耗时', () async {
    final player = _TimingPlayer();
    final logs = <String>[];
    final preloading = Completer<void>();
    final joining = Completer<void>();
    final url = Completer<Map<String, dynamic>>();
    final handler = HeAudioHandler(
      player: player,
      fetchSongUrlOverride:
          ({required songId, required platform, quality, format}) async {
            if (songId == 'song-1') {
              preloading.complete();
              return url.future;
            }
            return {'url': 'https://audio.example.com/$songId.mp3'};
          },
      setAudioSourceOverride: (_, _) async => null,
      playOverride: (_) async => player.update(ProcessingState.buffering),
      logOverride: (message) {
        logs.add(message);
        if (message.startsWith('url.inflight.join')) joining.complete();
      },
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_remoteQueue(2));
    await preloading.future.timeout(const Duration(seconds: 2));
    final change = handler.playIndex(1);
    await joining.future.timeout(const Duration(seconds: 2));
    url.complete({'url': 'https://audio.example.com/song-1.mp3'});
    await change;
    expect(
      logs,
      contains(
        matches(r'^url\.inflight\.success .*elapsedMs=\d+ detail=playback$'),
      ),
    );
    expect(
      logs.where((line) => line.startsWith('load.playback.ready')),
      isEmpty,
    );

    player.update(ProcessingState.ready);
    player.update(ProcessingState.ready);
    expect(logs.where((line) => line.startsWith('load.playback.ready')), [
      matches(
        r'^load\.playback\.ready .*track=song-1\|qq .*elapsedMs=\d+ totalMs=\d+$',
      ),
    ]);
  });

  test('play Future 不完成也不阻塞切歌事务提交', () async {
    final playCompleter = Completer<void>();
    final handler = _buildLocalHandler(
      setAudioSource: (source, player) async => null,
      play: (player) => playCompleter.future,
    );
    addTearDown(handler.disposeHandler);
    await handler.setQueueData(_localQueue(2));

    await handler.playIndex(1).timeout(const Duration(milliseconds: 100));

    expect(handler.mediaItem.value?.id, 'song-1');
    expect(playCompleter.isCompleted, isFalse);
  });

  test('play 请求应立即把 just_audio playing 状态广播给 AudioService', () async {
    final player = AudioPlayer();
    final handler = HeAudioHandler(player: player);
    addTearDown(handler.disposeHandler);
    final playing = handler.playingStream.firstWhere((value) => value);

    await handler.play();

    await expectLater(
      playing.timeout(const Duration(milliseconds: 200)),
      completion(isTrue),
    );
    expect(handler.playbackState.value.playing, isTrue);
  });

  test(
    'deferred restored position follows its track when queue item changes',
    () async {
      final seeks = <Duration>[];
      final handler = _buildLocalHandler(
        setAudioSource: (_, player) async => null,
        seek: (position, player) async {
          seeks.add(position);
        },
      );
      addTearDown(handler.disposeHandler);

      await handler.setQueueData(_localQueue(2), deferCurrentSource: true);
      await handler.seek(const Duration(seconds: 45));
      await handler.skipToQueueItem(1);

      expect(handler.mediaItem.value?.id, 'song-1');
      expect(seeks, isEmpty);
    },
  );

  test(
    'deferred restored position is not used for a replacement queue',
    () async {
      final seeks = <Duration>[];
      final handler = _buildLocalHandler(
        setAudioSource: (_, player) async => null,
        seek: (position, player) async {
          seeks.add(position);
        },
      );
      addTearDown(handler.disposeHandler);
      final [first, second] = _localQueue(2);

      await handler.setQueueData([first], deferCurrentSource: true);
      await handler.seek(const Duration(seconds: 45));
      await handler.setQueueData([second]);

      expect(handler.mediaItem.value?.id, 'song-1');
      expect(seeks, isEmpty);
    },
  );

  test(
    'deferred queue loads and seeks the restored track only on play',
    () async {
      var sourceLoads = 0;
      final seeks = <Duration>[];
      final handler = _buildLocalHandler(
        setAudioSource: (_, player) async {
          sourceLoads += 1;
          return null;
        },
        seek: (position, player) async {
          seeks.add(position);
        },
      );
      addTearDown(handler.disposeHandler);

      await handler.setQueueData(_localQueue(1), deferCurrentSource: true);
      await handler.seek(const Duration(seconds: 45));
      expect(sourceLoads, 0);
      expect(seeks, isEmpty);

      await handler.play();
      expect(sourceLoads, 1);
      expect(seeks, <Duration>[const Duration(seconds: 45)]);
    },
  );
}

HeAudioHandler _buildLocalHandler({
  required HeAudioHandlerSetAudioSource setAudioSource,
  HeAudioHandlerPlay? play,
  HeAudioHandlerPause? pause,
  HeAudioHandlerSeek? seek,
}) {
  return HeAudioHandler(
    setAudioSourceOverride: setAudioSource,
    playOverride: play ?? (player) async {},
    pauseOverride: pause,
    seekOverride: seek,
    disposeOverride: (player) async {},
  );
}

List<AudioTrack> _localQueue(int length) {
  return List<AudioTrack>.generate(
    length,
    (index) => AudioTrack(
      id: 'song-$index',
      title: '歌曲 $index',
      url: '',
      path: '/tmp/song-$index.mp3',
      platform: 'local',
    ),
  );
}

List<AudioTrack> _remoteQueue(int length) {
  return List<AudioTrack>.generate(
    length,
    (index) => AudioTrack(
      id: 'song-$index',
      title: '歌曲 $index',
      url: '',
      platform: 'qq',
    ),
  );
}

SongInfo _radioSong(String id) => SongInfo(
  name: id,
  subtitle: '',
  id: id,
  duration: 180,
  mvId: '',
  album: null,
  artists: const [],
  links: const [],
  platform: 'qq',
  cover: '',
);

String _sourceId(AudioSource source) {
  return ((source as UriAudioSource).tag as MediaItem).id;
}

class _TimingPlayer extends AudioPlayer {
  final _states = StreamController<PlayerState>.broadcast(sync: true);
  PlayerState _state = PlayerState(false, ProcessingState.idle);

  @override
  PlayerState get playerState => _state;

  @override
  Stream<PlayerState> get playerStateStream => _states.stream;

  void update(ProcessingState state) {
    _state = PlayerState(true, state);
    _states.add(_state);
  }

  @override
  Future<void> dispose() async {
    await _states.close();
    await super.dispose();
  }
}

StreamSubscription<dynamic> _recordManualSkipTargets(
  HeAudioHandler handler,
  List<Map<dynamic, dynamic>> events,
) {
  return handler.customEvent.listen((event) {
    if (event is Map && event['type'] == 'manualSkipTarget') {
      events.add(event);
    }
  });
}

StreamSubscription<dynamic> _recordSleepTimerStates(
  HeAudioHandler handler,
  List<SleepTimerState> states,
) {
  return handler.customEvent.listen((event) {
    final state = SleepTimerState.fromCustomEvent(event);
    if (state != null) {
      states.add(state);
    }
  });
}
