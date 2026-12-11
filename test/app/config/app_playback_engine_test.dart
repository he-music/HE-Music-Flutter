import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_playback_engine.dart';

void main() {
  test('macOS defaults to MPV and mobile defaults to native', () {
    expect(
      AppPlaybackEngine.resolve(null, platform: TargetPlatform.macOS),
      AppPlaybackEngine.mpv,
    );
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      expect(
        AppPlaybackEngine.resolve(null, platform: platform),
        AppPlaybackEngine.native,
      );
    }
  });

  test('an explicit choice overrides the platform default', () {
    expect(
      AppPlaybackEngine.resolve(
        AppPlaybackEngine.native,
        platform: TargetPlatform.macOS,
      ),
      AppPlaybackEngine.native,
    );
    expect(
      AppPlaybackEngine.resolve(
        AppPlaybackEngine.mpv,
        platform: TargetPlatform.android,
      ),
      AppPlaybackEngine.mpv,
    );
  });

  test('native spectrum is supported on Apple platforms, not Android', () {
    for (final platform in [
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    ]) {
      expect(
        AppPlaybackEngine.native.supportsRealtimeSpectrum(platform: platform),
        platform != TargetPlatform.android,
      );
      expect(
        AppPlaybackEngine.mpv.supportsRealtimeSpectrum(platform: platform),
        isTrue,
      );
    }
  });
}
