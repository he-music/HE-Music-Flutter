import Flutter
import UIKit

#if SWIFT_PACKAGE
import AudiotagsLinker

@objc(AudiotagsPlugin)
public final class AudiotagsPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    audiotags_link_rust()
    SwiftAudiotagsPlugin.register(with: registrar)
  }
}
#endif

public class SwiftAudiotagsPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "audiotags", binaryMessenger: registrar.messenger())
    let instance = SwiftAudiotagsPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    result("iOS " + UIDevice.current.systemVersion)
  }
}
