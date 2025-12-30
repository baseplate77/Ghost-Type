import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var floatingPanel: FloatingPanel?

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    let controller: FlutterViewController = mainFlutterWindow?.contentViewController as! FlutterViewController
    let channel = FlutterMethodChannel(name: "macos_floating_panel", binaryMessenger: controller.engine.binaryMessenger)
    
    channel.setMethodCallHandler({ [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) -> Void in
      self?.handle(call, result: result)
    })

    super.applicationDidFinishLaunching(notification)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "show":
      showPanel(arguments: call.arguments, result: result)
    case "hide":
      hidePanel(result: result)
    case "isVisible":
      result(floatingPanel?.isVisible ?? false)
    case "setSize":
      setSize(arguments: call.arguments, result: result)
    case "setPosition":
      setPosition(arguments: call.arguments, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func showPanel(arguments: Any?, result: @escaping FlutterResult) {
    // Default size
    var size = NSSize(width: 300, height: 400)

    // Parse arguments for custom size and position if provided
    if let args = arguments as? [String: Any] {
      if let width = args["width"] as? Double, let height = args["height"] as? Double {
        size = NSSize(width: width, height: height)
      }
    }

    // Create panel if it doesn't exist
    if floatingPanel == nil {
      floatingPanel = FloatingPanel(size: size)
      
      // Setup callback
      floatingPanel?.onRecordingFinished = { [weak self] path in
        let controller: FlutterViewController = self?.mainFlutterWindow?.contentViewController as! FlutterViewController
        let channel = FlutterMethodChannel(name: "macos_floating_panel", binaryMessenger: controller.engine.binaryMessenger)
        
        channel.invokeMethod("transcribe", arguments: path) { (result) in
             if let transcript = result as? String {
                 self?.floatingPanel?.updateTranscript(text: transcript)
             } else if let error = result as? FlutterError {
                 self?.floatingPanel?.updateTranscript(text: "Error: \(error.message ?? "Unknown error")")
             }
        }
      }
    } else {
      floatingPanel?.updateSize(size)
    }

    // Update position if provided
    if let args = arguments as? [String: Any] {
      if let x = args["x"] as? Double, let y = args["y"] as? Double {
        floatingPanel?.updatePosition(NSPoint(x: x, y: y))
      }
    }

    floatingPanel?.makeKeyAndOrderFront(nil)
    result(true)
  }

  private func hidePanel(result: @escaping FlutterResult) {
    floatingPanel?.orderOut(nil)
    result(true)
  }

  private func setSize(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let width = args["width"] as? Double,
          let height = args["height"] as? Double else {
      result(FlutterError(code: "INVALID_ARGUMENTS", message: "Width and height required", details: nil))
      return
    }

    floatingPanel?.updateSize(NSSize(width: width, height: height))
    result(true)
  }

  private func setPosition(arguments: Any?, result: @escaping FlutterResult) {
    guard let args = arguments as? [String: Any],
          let x = args["x"] as? Double,
          let y = args["y"] as? Double else {
      result(FlutterError(code: "INVALID_ARGUMENTS", message: "X and Y coordinates required", details: nil))
      return
    }

    floatingPanel?.updatePosition(NSPoint(x: x, y: y))
    result(true)
  }
}
