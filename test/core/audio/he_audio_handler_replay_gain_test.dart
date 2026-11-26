import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/core/audio/audio_handler_player_adapter.dart';
import 'package:he_music_flutter/core/audio/audio_track.dart';
import 'package:he_music_flutter/core/audio/flac_replay_gain.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';
import 'package:he_music_flutter/core/audio/track_replay_gain.dart';
import 'package:he_music_flutter/shared/models/he_music_models.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'local FLAC reads its own ReplayGain for a live setting change',
    () async {
      final directory = await Directory.systemTemp.createTemp('replay-local');
      addTearDown(() => directory.delete(recursive: true));
      final file = await File(
        'third_party/audiotags/test/fixtures/silence.flac',
      ).copy('${directory.path}/track.flac');
      await FlacReplayGain.update(
        file,
        fallback: TrackReplayGain.tryParse({'track_gain_db': -20}),
      );
      final player = AudioPlayer(handleInterruptions: false);
      final handler = _handler(player);
      addTearDown(handler.disposeHandler);
      await handler.setQueueData([
        AudioTrack(id: 'file', title: 'file', url: '', path: file.path),
        _track('legacy'),
      ]);
      expect(player.volume, 1);
      await AudioHandlerPlayerAdapter(
        handler,
      ).syncConfig(AppConfigState.initial.copyWith(enableReplayGain: true));
      expect(player.volume, closeTo(0.1, 1e-9));
      await handler.playIndex(1);
      expect(player.volume, 1);
    },
  );

  test(
    'live setting composes with user volume and mute without reloading',
    () async {
      final player = AudioPlayer(handleInterruptions: false);
      var loads = 0;
      final handler = _handler(
        player,
        setSource: (_, _) async {
          loads++;
          return null;
        },
      );
      addTearDown(handler.disposeHandler);
      final adapter = AudioHandlerPlayerAdapter(handler);
      await handler.setQueueData([_track('quiet')]);
      await handler.setVolumeValue(0.25);
      expect(player.volume, 0.25);

      final enabled = AppConfigState.initial.copyWith(enableReplayGain: true);
      await adapter.syncConfig(enabled);
      expect(player.volume, closeTo(0.5, 1e-9));
      await handler.setVolumeValue(0.75);
      expect(player.volume, 1.0);
      await handler.setVolumeValue(0);
      await adapter.syncConfig(AppConfigState.initial);
      await adapter.syncConfig(enabled);
      expect(player.volume, 0);
      await handler.setVolumeValue(0.75);
      await adapter.syncConfig(AppConfigState.initial);
      expect(player.volume, 0.75);
      expect(loads, 1);
    },
  );

  test(
    'quality, legacy URLs, local paths and clearing use their own gain',
    () async {
      final player = AudioPlayer(handleInterruptions: false);
      final handler = _handler(player, enabled: true);
      addTearDown(handler.disposeHandler);
      final quiet = _track(
        'quiet',
        links: [
          const LinkInfo(
            name: 'MP3',
            quality: 320,
            format: 'mp3',
            size: '',
            url: '',
          ),
          const LinkInfo(
            name: 'FLAC',
            quality: 999,
            format: 'flac',
            size: '',
            url: '',
          ),
        ],
      );
      await handler.setVolumeValue(0.4);
      await handler.setQueueData([
        quiet,
        _track('legacy'),
        _track('local', local: true),
      ]);
      expect(player.volume, closeTo(0.8, 1e-9));
      await handler.replaceCurrentTrack(quiet, forcedQualityName: 'FLAC');
      expect(player.volume, closeTo(0.04, 1e-9));
      await handler.playIndex(1);
      expect(player.volume, 0.4);
      await handler.playIndex(0);
      expect(player.volume, closeTo(0.8, 1e-9));
      await handler.playIndex(2);
      expect(player.volume, 0.4);
      await handler.playIndex(0);
      await handler.setQueueData([]);
      expect(player.volume, 0.4);
    },
  );

  test(
    'pending source stays inaudible and cannot undo an explicit pause or a newer source',
    () async {
      final player = AudioPlayer(handleInterruptions: false);
      final started = Completer<void>();
      final gate = Completer<Duration?>();
      var playCalls = 0;
      final handler = _handler(
        player,
        enabled: true,
        setSource: (source, _) async {
          if (((source as IndexedAudioSource).tag as MediaItem).id == 'loud') {
            started.complete();
            return gate.future;
          }
          return null;
        },
        onPlay: () => playCalls++,
      );
      addTearDown(handler.disposeHandler);
      await handler.setVolumeValue(0.4);
      await handler.setQueueData([
        _track('quiet'),
        _track('loud'),
        _track('legacy'),
      ]);
      final switching = handler.playIndex(1);
      await started.future;
      expect(player.volume, 0);
      await handler.pause();
      await handler.setVolumeValue(0.3);
      expect(player.volume, 0);
      await handler.playIndex(2);
      await handler.pause();
      final expectedCalls = playCalls;
      gate.complete(null);
      await switching;
      expect(handler.mediaItem.value?.id, 'legacy');
      expect(player.volume, 0.3);
      expect(playCalls, expectedCalls);
    },
  );

  test(
    'explicit pause during the latest load prevents deferred autoplay',
    () async {
      final player = AudioPlayer(handleInterruptions: false);
      final started = Completer<void>();
      final gate = Completer<Duration?>();
      var playCalls = 0;
      final handler = _handler(
        player,
        enabled: true,
        setSource: (source, _) async {
          if (((source as IndexedAudioSource).tag as MediaItem).id == 'loud') {
            started.complete();
            return gate.future;
          }
          return null;
        },
        onPlay: () => playCalls++,
      );
      addTearDown(handler.disposeHandler);
      await handler.setQueueData([_track('quiet'), _track('loud')]);
      final switching = handler.playIndex(1);
      await started.future;
      await handler.pause();
      gate.complete(null);
      await switching;
      expect(handler.mediaItem.value?.id, 'loud');
      expect(player.volume, closeTo(0.1, 1e-9));
      expect(playCalls, 0);
      await handler.play();
      expect(playCalls, 1);
    },
  );
}

HeAudioHandler _handler(
  AudioPlayer player, {
  bool enabled = false,
  HeAudioHandlerSetAudioSource? setSource,
  void Function()? onPlay,
}) => HeAudioHandler(
  player: player,
  initialConfig: AppConfigState.initial.copyWith(enableReplayGain: enabled),
  fetchSongUrlOverride:
      ({required songId, required platform, quality, format}) async => {
        'url': 'https://cdn.example/$songId.$format',
        if (songId == 'loud' || format == 'flac')
          'replay_gain': {'track_gain_db': -20}
        else if (songId == 'quiet')
          'replay_gain': {'track_gain_db': 12, 'track_peak': 0.5},
      },
  fetchLyricsOverride: ({required trackId, platform, localPath}) async =>
      throw StateError('no test lyrics'),
  setAudioSourceOverride: setSource ?? (_, _) async => null,
  playOverride: (_) async => onPlay?.call(),
);

AudioTrack _track(
  String id, {
  bool local = false,
  List<LinkInfo> links = const [],
}) => AudioTrack(
  id: id,
  title: id,
  url: local ? 'file:///tmp/local.mp3' : '',
  platform: local ? null : 'qq',
  links: links,
);
