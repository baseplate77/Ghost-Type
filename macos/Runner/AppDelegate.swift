import Cocoa
import FlutterMacOS
import ApplicationServices

@main
class AppDelegate: FlutterAppDelegate {
  private var floatingPanel: FloatingPanel?
  private var lastFocusedElement: AXUIElement?
  private var lastFocusedApp: NSRunningApplication?

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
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
    case "checkAccessibilityPermissions":
      result(AXIsProcessTrusted())
    case "requestAccessibilityPermissions":
      let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String : true]
      let accessEnabled = AXIsProcessTrustedWithOptions(options)
      
      if !accessEnabled {
          // If not enabled, try opening System Settings to the specific page
          let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
          NSWorkspace.shared.open(url)
      }
      
      result(accessEnabled)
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
    case "stopRecording":
      floatingPanel?.stopRecording(cancelled: false)
      result(true)
    case "cancelRecording":
      floatingPanel?.stopRecording(cancelled: true)
      result(true)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func showPanel(arguments: Any?, result: @escaping FlutterResult) {
    print("AppDelegate: showPanel called")
    
    // 1. Capture Focus
    captureFocusedElement()
  
    // Default size
    var size = NSSize(width: 600, height: 180) 

    // Parse arguments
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
                 // Logic: If we have a focused element, Paste and Close. Else show UI.
                 // Always show transcript as per user request
                 self?.floatingPanel?.updateTranscript(text: transcript)
             } else if let error = result as? FlutterError {
                 self?.floatingPanel?.updateTranscript(text: "Error: \(error.message ?? "Unknown error")")
             }
        }
      }
    } else {
      floatingPanel?.updateSize(size)
    }
    
    // Auto-Start Recording when showing panel
    floatingPanel?.startRecording()

    // Update position if provided
    if let args = arguments as? [String: Any] {
      if let x = args["x"] as? Double, let y = args["y"] as? Double {
        floatingPanel?.updatePosition(NSPoint(x: x, y: y))
      }
    }

    // Force application activation to ensure panel is visible above other apps
    NSApp.activate(ignoringOtherApps: true)
    floatingPanel?.makeKeyAndOrderFront(nil)
    result(true)
  }

  private func hidePanel(result: @escaping FlutterResult) {
    if floatingPanel?.isRecording == true {
        floatingPanel?.stopRecording(cancelled: false)
    } else {
        floatingPanel?.orderOut(nil)
    }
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
      result(FlutterError(code: "INVALID_ARGUMENTS", message: "X and Y required", details: nil))
      return
    }
    floatingPanel?.updatePosition(NSPoint(x: x, y: y))
    result(true)
  }
  
  // MARK: - Auto-Paste Logic
  
  private func captureFocusedElement() {
      // Clear previous
      lastFocusedElement = nil
      lastFocusedApp = nil
      
      // Get system wide element
      let systemWide = AXUIElementCreateSystemWide()
      var focusedElement: AnyObject?
      let result = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedElement)
      
      if result == .success {
          lastFocusedElement = (focusedElement as! AXUIElement)
          // Also capture the app to activate it back later
          lastFocusedApp = NSWorkspace.shared.frontmostApplication
      }
  }
  
  private func canAutoPaste() -> Bool {
      guard let element = lastFocusedElement else { return false }
      
      // Ideally check if editable. For now, assuming if we got a focused element it might be editable.
      // We can check roles if needed (AXTextArea, AXTextField).
      var role: AnyObject?
      AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
      // print("Focused Element Role: \(role ?? "Unknown" as AnyObject)")
      return true
  }
  
  private func pasteText(_ text: String) {
      // 1. Put text on clipboard
      let pasteboard = NSPasteboard.general
      pasteboard.clearContents()
      pasteboard.setString(text, forType: .string)
      
      // 2. Hide Panel (Activate previous app)
      floatingPanel?.orderOut(nil)
      
      if let app = lastFocusedApp {
          app.activate(options: .activateIgnoringOtherApps)
      }
      
      // 3. Simulate Cmd+V after delay
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
          self.simulatePaste()
      }
  }
  
  private func simulatePaste() {
      let source = CGEventSource(stateID: .hidSystemState)
      let vCode: CGKeyCode = 9 // 'v' key
      
      let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: vCode, keyDown: true)
      cmdDown?.flags = .maskCommand
      
      let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: vCode, keyDown: false)
      cmdUp?.flags = .maskCommand
      
      cmdDown?.post(tap: .cghidEventTap)
      cmdUp?.post(tap: .cghidEventTap)
  }
}
