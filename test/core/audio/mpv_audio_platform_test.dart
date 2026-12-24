import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/mpv_audio_platform.dart';
import 'package:he_music_flutter/core/audio/mpv_equalizer_settings.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

void main() {
  test('observes MPV audio info for the current load only', () async {
    final native = _FakeMpvPlayer();
    final platform = MpvAudioPlatform.withPlayer(() => native);
    addTearDown(() => platform.disposeAllPlayers(DisposeAllPlayersRequest()));
    final player = await platform.init(InitRequest(id: 'main'));
    Future<LoadResponse> load(String id) => player.load(
      LoadRequest(
        audioSourceMessage: ProgressiveAudioSourceMessage(
          id: id,
          uri: 'file:///$id.flac',
        ),
      ),
    );

    await load('first');
    final updates = StreamIterator(platform.watchAudioInfo('main'));
    addTearDown(updates.cancel);
    expect(await updates.moveNext(), isTrue);
    expect(updates.current, isNull);

    final firstMetadata = updates.moveNext();
    native.reportAudio(
      const mpv.FileState(
        audioParams: mpv.AudioParams(codec: 'flac', sampleRate: 48000),
        audioBitrate: 946200,
      ),
    );
    expect(await firstMetadata, isTrue);
    expect(updates.current, (
      codec: 'flac',
      sampleRateHz: 48000,
      bitrateKbps: 946,
      approximateBitrate: true,
    ));

    final average = updates.moveNext();
    native.reportAudio(
      const mpv.FileState(
        audioParams: mpv.AudioParams(codec: 'flac', sampleRate: 48000),
        audioBitrate: 971000,
      ),
    );
    native.reportAudio(
      const mpv.FileState(
        currentAudioTrack: mpv.MpvTrack(
          id: 1,
          type: 'audio',
          codec: 'flac',
          sampleRate: 44100,
          demuxBitrate: 932000,
        ),
        audioParams: mpv.AudioParams(codec: 'flac', sampleRate: 48000),
        audioBitrate: 971000,
      ),
    );
    expect(await average, isTrue);
    expect(updates.current, (
      codec: 'flac',
      sampleRateHz: 44100,
      bitrateKbps: 932,
      approximateBitrate: false,
    ));

    final oldSource = updates.moveNext();
    await load('second');
    final next = StreamIterator(platform.watchAudioInfo('main'));
    addTearDown(next.cancel);
    expect(await next.moveNext(), isTrue);
    expect(next.current, isNull);
    final nextMetadata = next.moveNext();
    native.reportAudio(
      const mpv.FileState(
        audioParams: mpv.AudioParams(codec: 'opus', sampleRate: 48000),
        audioBitrate: 120000,
      ),
    );
    expect(await oldSource, isTrue);
    expect(updates.current, isNull);
    expect(await nextMetadata, isTrue);
    expect(next.current?.codec, 'opus');
    expect(next.current?.bitrateKbps, 120);
  });

  test(
    'outgoing bass cut respects saved EQ and leaves incoming player alone',
    () async {
      final players = <_FakeMpvPlayer>[];
      final platform = MpvAudioPlatform.withPlayer(() {
        final player = _FakeMpvPlayer();
        players.add(player);
        return player;
      }, equalizer: MpvEqualizerSettings.off.withEnabled(true).withGain(0, 4));
      addTearDown(() => platform.disposeAllPlayers(DisposeAllPlayersRequest()));
      await platform.init(InitRequest(id: 'old'));
      await platform.init(InitRequest(id: 'new'));
      await platform.setMixBass('old', 6);
      final gains = players.first.effects.last
          .whereType<mpv.EqualizerEffect>()
          .map((e) => e.gain);
      expect(gains.take(4), [-2, -6, -6, 0]);
      expect(players.last.effects.single, players.first.effects.first);
    },
  );

  test(
    'restores the EQ to every player, changes a band and bypasses it',
    () async {
      final settings = MpvEqualizerSettings.off
          .withEnabled(true)
          .withPreset(MpvEqualizerPreset.rock);
      final created = <_FakeMpvPlayer>[];
      final platform = MpvAudioPlatform.withPlayer(() {
        final native = _FakeMpvPlayer();
        created.add(native);
        return native;
      }, equalizer: settings);
      addTearDown(() => platform.disposeAllPlayers(DisposeAllPlayersRequest()));

      await platform.init(InitRequest(id: 'first'));
      final effects = created.single.effects.single;
      final bands = effects.whereType<mpv.EqualizerEffect>();
      expect(
        bands.map((band) => band.frequency),
        MpvEqualizerSettings.frequencies,
      );
      expect(bands.map((band) => band.gain), settings.gains);
      expect(
        bands.map((band) => band.precision),
        everyElement(mpv.EqualizerPrecision.f64),
      );
      expect(
        effects.last,
        const mpv.AlimiterEffect(limit: 0.98, level: false, latency: true),
      );

      await platform.setEqualizer(settings.withGain(0, -6));
      expect((created[0].effects.last.first as mpv.EqualizerEffect).gain, -6);
      await platform.init(InitRequest(id: 'second'));
      expect(created[1].effects.single, created[0].effects.last);

      await platform.setEqualizer(settings.withEnabled(false));
      expect(created.map((native) => native.effects.last), [isEmpty, isEmpty]);
    },
  );

  test(
    'a refused update does not replace the setting for new players',
    () async {
      final created = <_FakeMpvPlayer>[];
      final platform = MpvAudioPlatform.withPlayer(() {
        final native = _FakeMpvPlayer();
        created.add(native);
        return native;
      });
      addTearDown(() => platform.disposeAllPlayers(DisposeAllPlayersRequest()));
      await platform.init(InitRequest(id: 'first'));
      created.single.rejectEffects = true;

      final enabled = MpvEqualizerSettings.off.withEnabled(true).withGain(0, 4);
      await expectLater(platform.setEqualizer(enabled), throwsStateError);
      await platform.init(InitRequest(id: 'second'));
      expect(created.last.effects, isEmpty);
    },
  );

  test(
    'a refused saved filter does not stop new players from starting',
    () async {
      final native = _FakeMpvPlayer()..rejectEffects = true;
      final platform = MpvAudioPlatform.withPlayer(
        () => native,
        equalizer: MpvEqualizerSettings.off.withEnabled(true).withGain(0, 4),
      );
      addTearDown(() => platform.disposeAllPlayers(DisposeAllPlayersRequest()));
      expect(
        await platform.init(InitRequest(id: 'first')),
        isA<AudioPlayerPlatform>(),
      );
    },
  );

  test('loading after EOF preserves playback intent until paused', () async {
    final native = _FakeMpvPlayer();
    final platform = MpvAudioPlatform.withPlayer(() => native);
    final request = InitRequest(id: 'mpv');
    final player = await platform.init(request);
    addTearDown(() => platform.disposeAllPlayers(DisposeAllPlayersRequest()));

    Future<LoadResponse> load(String id) => player.load(
      LoadRequest(
        audioSourceMessage: ProgressiveAudioSourceMessage(
          id: id,
          uri: 'file:///$id.wav',
        ),
      ),
    );

    await load('first');
    final firstPlay = player.play(PlayRequest());
    native.finishTrack();
    await firstPlay;
    await load('second');
    expect(native.playCalls, 2);

    native.finishTrack();
    await player.pause(PauseRequest());
    await load('third');
    expect(native.playCalls, 2);
  });

  test(
    'does not treat engine diagnostics during a seek as playback failures',
    () async {
      const errors = [
        mpv.LogError(
          prefix: 'ffmpeg/audio',
          level: mpv.LogLevel.error,
          text: 'Error decoding a frame',
        ),
        mpv.LogError(
          prefix: 'demux',
          level: mpv.LogLevel.fatal,
          text: 'Failed to seek',
        ),
      ];

      expect(
        await mpvPlaybackFailures(Stream.fromIterable(errors)).toList(),
        isEmpty,
      );
    },
  );

  test('still reports file termination and unavailable audio output', () async {
    const fileFailure = mpv.EndFileError(
      reason: mpv.MpvEndFileReason.error,
      code: mpv.MpvError.mpvErrorLoadingFailed,
      message: 'loading failed',
    );
    const outputFailure = mpv.LogError(
      prefix: 'mpv_audio_kit',
      level: mpv.LogLevel.error,
      text: 'Audio output failed to initialize: playback is silent',
    );
    const diagnostic = mpv.LogError(
      prefix: 'ffmpeg',
      level: mpv.LogLevel.error,
      text: 'Could not open input',
    );

    expect(
      await mpvPlaybackFailures(
        Stream.fromIterable([diagnostic, fileFailure, outputFailure]),
      ).toList(),
      [fileFailure, outputFailure],
    );
  });
}

class _FakeMpvPlayer extends Fake implements mpv.Player {
  @override
  final _FakeMpvStream stream = _FakeMpvStream();

  @override
  mpv.PlayerState state = const mpv.PlayerState();

  void reportAudio(mpv.FileState file) {
    state = mpv.PlayerState(playback: state.playback, file: file);
    stream.audioEvents.add(file.audioBitrate);
  }

  int playCalls = 0;
  bool rejectEffects = false;
  final effects = <List<mpv.AudioEffect>>[];

  @override
  Future<void> setAudioEffects(List<mpv.AudioEffect> effects) async {
    if (rejectEffects) throw StateError('Refused audio filters');
    this.effects.add(effects);
  }

  @override
  Future<void> open(mpv.Media media, {bool? play}) async {
    state = const mpv.PlayerState(
      playback: mpv.PlaybackState(duration: Duration(seconds: 1)),
    );
    stream.bufferingEvents.add(true);
    stream.bufferingEvents.add(false);
  }

  void finishTrack() {
    state = const mpv.PlayerState(playback: mpv.PlaybackState(completed: true));
    stream.completionEvents.add(true);
  }

  @override
  Future<void> play() async => playCalls++;

  @override
  Future<void> pause() async {}

  @override
  Future<void> dispose() async {
    await stream.bufferingEvents.close();
    await stream.completionEvents.close();
    await stream.audioEvents.close();
  }
}

class _FakeMpvStream extends Fake implements mpv.PlayerStream {
  final bufferingEvents = StreamController<bool>.broadcast(sync: true);
  final completionEvents = StreamController<bool>.broadcast(sync: true);
  final audioEvents = StreamController<double?>.broadcast(sync: true);
  @override
  Stream<double?> get audioBitrate => audioEvents.stream;
  @override
  Stream<mpv.AudioParams> get audioParams => const Stream.empty();
  @override
  Stream<mpv.MpvTrack?> get currentAudioTrack => const Stream.empty();

  @override
  Stream<bool> get buffering => bufferingEvents.stream;

  @override
  Stream<bool> get completed => completionEvents.stream;

  @override
  Stream<Duration> get position => const Stream.empty();

  @override
  Stream<Duration> get duration => const Stream.empty();

  @override
  Stream<Duration> get buffer => const Stream.empty();

  @override
  Stream<mpv.PlayerError> get error => const Stream.empty();
}
