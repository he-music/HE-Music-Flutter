import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var audioCacheCapacityChannel: FlutterMethodChannel?
  private var restartChannel: FlutterMethodChannel?
  private var restartInProgress = false

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let restartChannel = FlutterMethodChannel(
      name: "com.hemusic/app_restart",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    self.restartChannel = restartChannel
    restartChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "restart" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self, !self.restartInProgress else {
        result(FlutterError(code: "restart_unavailable", message: nil, details: nil))
        return
      }
      self.restartInProgress = true
      // Launch Services enforces single-instance mode. Reopen only after this
      // process exits, so the new engine loads without overlapping players.
      let relaunch = Process()
      relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
      relaunch.arguments = [
        "-c", #"""
        tries=0
        while kill -0 "$1" 2>/dev/null; do
          [ "$tries" -lt 150 ] || exit 1
          tries=$((tries + 1))
          sleep 0.1
        done
        exec /usr/bin/open "$2"
        """#,
        "relaunch", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath,
      ]
      do {
        try relaunch.run()
        result(nil)
        NSApp.terminate(nil)
      } catch {
        self.restartInProgress = false
        result(FlutterError(code: "restart_failed", message: error.localizedDescription, details: nil))
      }
    }

    let capacityChannel = FlutterMethodChannel(
      name: "com.hemusic/audio_cache_capacity",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    audioCacheCapacityChannel = capacityChannel
    capacityChannel.setMethodCallHandler { call, result in
      guard call.method == "availableBytes" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any],
            let path = arguments["cachePath"] as? String, !path.isEmpty else {
        result(FlutterError(code: "invalid_path", message: "Cache directory is required", details: nil))
        return
      }
      DispatchQueue.global(qos: .utility).async {
        let response: Any
        do {
          let directory = URL(fileURLWithPath: path, isDirectory: true)
            .standardizedFileURL.resolvingSymlinksInPath()
          let cache = try FileManager.default.url(for: .cachesDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
            .standardizedFileURL.resolvingSymlinksInPath()
          var isDirectory: ObjCBool = false
          guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory),
                isDirectory.boolValue,
                directory.path == cache.path || directory.path.hasPrefix(cache.path + "/") else {
            DispatchQueue.main.async {
              result(FlutterError(code: "invalid_path", message: "Not an application cache directory", details: nil))
            }
            return
          }
          let values = try directory.resourceValues(forKeys: [.volumeAvailableCapacityForOpportunisticUsageKey])
          if let bytes = values.volumeAvailableCapacityForOpportunisticUsage, bytes >= 0 {
            response = NSNumber(value: bytes)
          } else {
            response = NSNull()
          }
        } catch {
          response = FlutterError(code: "capacity_unavailable", message: "Cache capacity is unavailable", details: nil)
        }
        DispatchQueue.main.async { result(response) }
      }
    }

    // 限制最小窗口尺寸（桌面断点 840 + 两侧 padding）
    self.minSize = NSSize(width: 880, height: 540)
    self.setFrameAutosaveName("MainWindow")

    super.awakeFromNib()
  }
}
