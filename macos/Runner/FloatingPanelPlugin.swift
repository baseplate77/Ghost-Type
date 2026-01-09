import Cocoa
import FlutterMacOS

public class FloatingPanelPlugin: NSObject, FlutterPlugin {
  private var floatingPanel: FloatingPanel?
  private var channel: FlutterMethodChannel?
  private var lastActiveApp: NSRunningApplication?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "macos_floating_panel", binaryMessenger: registrar.messenger)
    let instance = FloatingPanelPlugin()
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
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
    case "updateTranscript":
      if let args = call.arguments as? [String: Any], let text = args["text"] as? String {
         floatingPanel?.updateTranscript(text: text)
         result(true)
      } else {
         result(FlutterError(code: "INVALID_ARGUMENTS", message: "Text required", details: nil))
      }
    case "setReplacements":
        if let args = call.arguments as? [String: Any],
           let replacements = args["replacements"] as? [[String: String]] {
            self.pendingReplacements = replacements
            floatingPanel?.setReplacements(replacements)
            result(true)
        } else {
            result(FlutterError(code: "INVALID_ARGUMENTS", message: "Invalid replacements argument", details: nil))
        }
    case "cancelRecording":
        floatingPanel?.cancelOperation(nil)
        result(true)
    case "checkAccessibilityPermissions":
        result(AXIsProcessTrusted())
    case "requestAccessibilityPermissions":
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        result(AXIsProcessTrustedWithOptions(options as CFDictionary))
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func showPanel(arguments: Any?, result: @escaping FlutterResult) {
    // 1. Capture the currently active application BEFORE showing the panel
    if let frontApp = NSWorkspace.shared.frontmostApplication {
        // Avoid capturing ourselves if we are already frontmost (unlikely with this flow but safe to check)
        if frontApp.bundleIdentifier != Bundle.main.bundleIdentifier {
            self.lastActiveApp = frontApp
            print("Captured last active app: \(frontApp.localizedName ?? "Unknown")")
        }
    }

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
      floatingPanel?.setReplacements(pendingReplacements)
      
      // Wire up the recording finished callback
      floatingPanel?.onRecordingFinished = { [weak self] path in
          // Call Dart to transcribe
          // Note: "transcribe" method must be handled in Dart to return the text
          self?.channel?.invokeMethod("transcribe", arguments: path) { transcriptionResult in
              if let text = transcriptionResult as? String {
                  // Instead of just updating transcript, we now insert it
                  self?.handleTranscriptionResult(text)
              }
          }
      }
    } else {
      floatingPanel?.updateSize(size)
    }

    // Ensure we start fresh or in correct state
    floatingPanel?.startRecording()

    // Update position if provided
    if let args = arguments as? [String: Any] {
      if let x = args["x"] as? Double, let y = args["y"] as? Double {
        floatingPanel?.updatePosition(NSPoint(x: x, y: y))
      }
    }

    // Show panel WITHOUT stealing focus
    floatingPanel?.orderFront(nil)
    result(true)
  }

  private func handleTranscriptionResult(_ text: String) {
      DispatchQueue.main.async {
          // 1. Update the panel UI locally
          self.floatingPanel?.updateTranscript(text: text)
          
          // 2. Get the replaced text
          // We must call this on main thread as replacements array might be mutated there, 
          // and it's a UI helper method now.
          let replacedText = self.floatingPanel?.applyReplacements(to: text) ?? text
          
          // 3. Wait a moment for UI to update (optional) then insert and close
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
              self.insertTextByType(replacedText)
              self.floatingPanel?.orderOut(nil)
          }
      }
  }
    
  private func insertTextByType(_ text: String) {
      guard let app = lastActiveApp else {
          print("No last active application to insert text into.")
          return
      }
      
      print("Activating app: \(app.localizedName ?? "Unknown")")
      
      // 1. Activate the previous app
      app.activate(options: .activateIgnoringOtherApps)
      
      // 2. Wait for focus to shift back
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
          // 3. Copy text to clipboard
          let pasteboard = NSPasteboard.general
          pasteboard.clearContents()
          pasteboard.setString(text, forType: .string)
          
          // 4. Simulate Cmd+V
          let source = CGEventSource(stateID: .hidSystemState)
          
          let kVK_ANSI_V: CGKeyCode = 0x09
          let kVK_Command: CGKeyCode = 0x37
          
          let keyDown = CGEvent(keyboardEventSource: source, virtualKey: kVK_ANSI_V, keyDown: true)
          keyDown?.flags = .maskCommand
          
          let keyUp = CGEvent(keyboardEventSource: source, virtualKey: kVK_ANSI_V, keyDown: false)
          keyUp?.flags = .maskCommand
          
          keyDown?.post(tap: .cghidEventTap)
          keyUp?.post(tap: .cghidEventTap)
          
          print("Simulated Cmd+V")
      }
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

