import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class AppRestart {
  static const _channel = MethodChannel('com.hemusic/app_restart');

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.macOS);

  static Future<void> restart() => _channel.invokeMethod<void>('restart');
}
