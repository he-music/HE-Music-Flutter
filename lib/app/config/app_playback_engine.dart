import 'package:flutter/foundation.dart';

enum AppPlaybackEngine {
  native,
  mpv;

  static AppPlaybackEngine? fromPreference(String? value) => switch (value) {
    'native' => native,
    'mpv' => mpv,
    _ => null,
  };

  static AppPlaybackEngine resolve(
    AppPlaybackEngine? preference, {
    required TargetPlatform platform,
    bool isWeb = false,
  }) {
    if (!canChoose(platform: platform, isWeb: isWeb)) return native;
    return preference ?? (platform == TargetPlatform.macOS ? mpv : native);
  }

  static bool canChoose({
    required TargetPlatform platform,
    bool isWeb = false,
  }) =>
      !isWeb &&
      switch (platform) {
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.macOS => true,
        _ => false,
      };

  bool supportsRealtimeSpectrum({
    required TargetPlatform platform,
    bool isWeb = false,
  }) =>
      canChoose(platform: platform, isWeb: isWeb) &&
      (this == mpv || platform != TargetPlatform.android);
}
