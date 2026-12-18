import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/core/audio/he_audio_handler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.ryanheise.audio_service.handler.methods');
  late HeAudioHandler handler;
  late List<MethodCall> calls;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    handler = HeAudioHandler(disposeOverride: (_) async {});
    calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
      return handler.disposeHandler();
    });
  });

  for (final processingState in [
    AudioProcessingState.ready,
    AudioProcessingState.buffering,
  ]) {
    test('requests a restored Android card while $processingState', () async {
      handler.mediaItem.add(const MediaItem(id: 'saved', title: 'Saved song'));
      handler.playbackState.add(
        PlaybackState(processingState: processingState),
      );

      await handler.showRestoredPausedNotification();

      final call = calls.single;
      expect(call.method, 'showRestoredPausedNotification');
      expect(call.arguments, {'mediaId': 'saved'});
      expect(handler.playbackState.value.playing, isFalse);
    });
  }

  test(
    'does not request when empty, loading, already playing, or on iOS',
    () async {
      handler.playbackState.add(
        PlaybackState(processingState: AudioProcessingState.ready),
      );
      await handler.showRestoredPausedNotification();

      handler.mediaItem.add(const MediaItem(id: 'saved', title: 'Saved song'));
      handler.playbackState.add(
        PlaybackState(processingState: AudioProcessingState.loading),
      );
      await handler.showRestoredPausedNotification();

      handler.playbackState.add(
        PlaybackState(
          processingState: AudioProcessingState.ready,
          playing: true,
        ),
      );
      await handler.showRestoredPausedNotification();

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      handler.playbackState.add(
        PlaybackState(processingState: AudioProcessingState.ready),
      );
      await handler.showRestoredPausedNotification();

      expect(calls, isEmpty);
    },
  );
}
