//
//  FloatingPanel.swift
//  floating_panel
//

import AppKit
import AVFoundation

class FloatingPanel: NSPanel, AVAudioRecorderDelegate, NSTextViewDelegate {
    
    // UI Elements
    private let containerView = NSView()
    private let visualEffectView = NSVisualEffectView()
    private let rootStackView = NSStackView() // Master vertical stack
    
    // Mode 1: Recording UI
    private let recordingStackView = NSStackView()
    private let recIndicator: NSView = {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.systemRed.cgColor
        view.layer?.cornerRadius = 4
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    
    private let recLabel: NSTextField = {
        let label = NSTextField(labelWithString: "REC")
        label.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        label.textColor = NSColor.secondaryLabelColor
        return label
    }()
    
    private let timerLabel: NSTextField = {
        let label = NSTextField(labelWithString: "00:00")
        // Monospaced for stable width, slightly smaller than before
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 20, weight: .medium)
        label.textColor = NSColor.labelColor
        label.alignment = .center
        return label
    }()
    
    private let stopButton = FloatingPanelButton(title: "Stop", iconName: "stop.fill", isPrimary: true)
    private let cancelButton = FloatingPanelButton(title: "Cancel", iconName: "xmark", isPrimary: false)
    
    // Mode 2: Transcript UI
    private let transcriptStackView = NSStackView()
    private var transcriptScrollView: NSScrollView!
    private var transcriptTextView: NSTextView!
    
    private let transcriptActionStack = NSStackView()
    private let copyButton = FloatingPanelButton(title: "Copy", iconName: "doc.on.doc", isPrimary: true)
    private let restartButton = FloatingPanelButton(title: "New", iconName: "arrow.counterclockwise", isPrimary: false)
    
    // Logic
    private var audioRecorder: AVAudioRecorder?
    private var recordingTimer: Timer?
    private var recordingStartTime: Date?
    var onRecordingFinished: ((String) -> Void)?
    
    // Store replacements: Each dict has "original" and "replacement"
    private var replacements: [[String: String]] = []
    
    var isRecording: Bool {
        return audioRecorder?.isRecording ?? false
    }
    
    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], 
            backing: .buffered,
            defer: false
        )
        
        setupWindow()
        setupContentView(size: size)
        setupUI()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupWindow() {
        backgroundColor = .clear 
        isOpaque = false
        hasShadow = true
        level = .floating
        isMovableByWindowBackground = true // Allow dragging by clicking background
        
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary
        ]
        
        isReleasedWhenClosed = false
    }
    
    override var canBecomeKey: Bool {
        return true
    }
    
    override var canBecomeMain: Bool {
        return false
    }
    
    public func setReplacements(_ newReplacements: [[String: String]]) {
        self.replacements = newReplacements
        print("Updated replacements in Swift: \(newReplacements.count)")
    }

    private func setupContentView(size: NSSize) {
        let view = NSView(frame: NSRect(origin: .zero, size: size))
        self.contentView = view
    }
    
    private func centerWindow(newSize: NSSize) {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        
        // Safety check
        if newSize.width <= 0 || newSize.height <= 0 { return }
        
        let xPosition = screenFrame.minX + (screenFrame.width - newSize.width) / 2
        let yPosition = screenFrame.minY + (screenFrame.height - newSize.height) / 2
        
        setFrameOrigin(NSPoint(x: xPosition, y: yPosition))
    }
    
    private func setupUI() {
        guard let contentView = self.contentView else { return }
        
        // 1. Container & Glass Effect
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.wantsLayer = true
        containerView.layer?.cornerRadius = 16
        containerView.layer?.masksToBounds = true
        containerView.layer?.borderWidth = 1.0
        containerView.layer?.borderColor = NSColor.separatorColor.cgColor
        
        // Visual Effect View (Blur/Glass)
        visualEffectView.translatesAutoresizingMaskIntoConstraints = false
        visualEffectView.material = .popover // Adaptive, modern material
        visualEffectView.blendingMode = .behindWindow
        visualEffectView.state = .active
        
        containerView.addSubview(visualEffectView)
        NSLayoutConstraint.activate([
            visualEffectView.topAnchor.constraint(equalTo: containerView.topAnchor),
            visualEffectView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            visualEffectView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            visualEffectView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        
        contentView.addSubview(containerView)
        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: contentView.topAnchor),
            containerView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            containerView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        
        // 2. Root Stack View
        rootStackView.translatesAutoresizingMaskIntoConstraints = false
        rootStackView.orientation = .vertical
        rootStackView.spacing = 0
        rootStackView.distribution = .fill
        
        containerView.addSubview(rootStackView)
        NSLayoutConstraint.activate([
            rootStackView.topAnchor.constraint(equalTo: containerView.topAnchor),
            rootStackView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            rootStackView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            rootStackView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])
        
        // --- SETUP RECORDING UI ---
        recordingStackView.orientation = .horizontal
        recordingStackView.alignment = .centerY
        recordingStackView.distribution = .fillProportionally
        recordingStackView.spacing = 16
        // Slimmer horizontal padding
        recordingStackView.edgeInsets = NSEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
        
        // Left: Indicator + Label
        let leftStack = NSStackView()
        leftStack.orientation = .horizontal
        leftStack.spacing = 6
        leftStack.alignment = .centerY
        
        recIndicator.widthAnchor.constraint(equalToConstant: 8).isActive = true
        recIndicator.heightAnchor.constraint(equalToConstant: 8).isActive = true
        leftStack.addArrangedSubview(recIndicator)
        leftStack.addArrangedSubview(recLabel)
        
        // Right: Buttons
        let rightStack = NSStackView()
        rightStack.orientation = .horizontal
        rightStack.spacing = 8
        stopButton.target = self
        stopButton.action = #selector(onStopPressed)
        cancelButton.target = self
        cancelButton.action = #selector(onCancelPressed)
        
        // Fix button width constraints internally in FloatingPanelButton
        rightStack.addArrangedSubview(stopButton)
        rightStack.addArrangedSubview(cancelButton)
        
        // Assemble Recording Stack
        recordingStackView.addArrangedSubview(leftStack)
        recordingStackView.addArrangedSubview(NSView()) // Flexible Spacer
        recordingStackView.addArrangedSubview(timerLabel)
        recordingStackView.addArrangedSubview(NSView()) // Flexible Spacer
        recordingStackView.addArrangedSubview(rightStack)
        
        // --- SETUP TRANSCRIPT UI ---
        transcriptStackView.orientation = .vertical
        transcriptStackView.alignment = .centerX
        transcriptStackView.spacing = 10
        transcriptStackView.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        
        transcriptScrollView = NSTextView.scrollableTextView()
        transcriptScrollView.drawsBackground = false
        transcriptTextView = (transcriptScrollView.documentView as! NSTextView)
        transcriptTextView.isEditable = true
        transcriptTextView.isSelectable = true
        transcriptTextView.font = NSFont.systemFont(ofSize: 14)
        transcriptTextView.textColor = NSColor.labelColor
        transcriptTextView.drawsBackground = false
        transcriptTextView.delegate = self // Set delegate
        
        // Actions
        transcriptActionStack.orientation = .horizontal
        transcriptActionStack.spacing = 12
        copyButton.target = self
        copyButton.action = #selector(onCopyPressed)
        restartButton.target = self
        restartButton.action = #selector(onRestartPressed)
        transcriptActionStack.addArrangedSubview(copyButton)
        transcriptActionStack.addArrangedSubview(restartButton)
        
        transcriptStackView.addArrangedSubview(transcriptScrollView)
        transcriptStackView.addArrangedSubview(transcriptActionStack)
        
        // Add both to Root
        rootStackView.addArrangedSubview(recordingStackView)
        rootStackView.addArrangedSubview(transcriptStackView)

        // Constraints
        transcriptStackView.widthAnchor.constraint(equalTo: rootStackView.widthAnchor).isActive = true
        
        // ScrollView width relative to Stack (taking into account 16px padding on each side = 32)
        transcriptScrollView.widthAnchor.constraint(equalTo: transcriptStackView.widthAnchor, constant: -32).isActive = true
        transcriptScrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
        
        // Ensure Text View tracks width for wrapping
        transcriptTextView.textContainer?.widthTracksTextView = true
        transcriptTextView.isHorizontallyResizable = false
        
        // Initial State
        startRecording()
    }
    
    // MARK: - Actions
    
    @objc private func onStopPressed() {
        stopRecording()
    }
    
    @objc private func onCancelPressed() {
        stopRecording(cancelled: true)
    }
    
    @objc private func onCopyPressed() {
        let text = transcriptTextView.string
        if !text.isEmpty {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
        }
        self.close()
    }
    
    @objc private func onRestartPressed() {
        startRecording()
    }
    
    // MARK: - Layout Helpers
    
    private func resizeForRecording() {
        DispatchQueue.main.async { 
            self.transcriptStackView.isHidden = true
            self.recordingStackView.isHidden = false
            self.layoutAndResize(animate: true)
        }
    }
    
    private func resizeForTranscript() {
        DispatchQueue.main.async {
            self.recordingStackView.isHidden = true
            self.transcriptStackView.isHidden = false
            self.layoutAndResize(animate: true)
        }
    }
    
    private func layoutAndResize(animate: Bool) {
        self.rootStackView.layoutSubtreeIfNeeded()
        self.containerView.layoutSubtreeIfNeeded()
        
        var newSize = self.rootStackView.fittingSize 
        if newSize.width < 400 { newSize.width = 400 }
        
        if let screen = NSScreen.main {
             let screenFrame = screen.visibleFrame
             let x = screenFrame.minX + (screenFrame.width - newSize.width) / 2
             let y = screenFrame.minY + (screenFrame.height - newSize.height) / 2
             
             self.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: newSize), display: true, animate: animate)
        }
    }

    // MARK: - Recording Logic
    
    func startRecording() {
        // Ensure previous resources are cleaned up to prevent leaks
        if audioRecorder?.isRecording == true {
            audioRecorder?.delegate = nil // Prevent callback from firing for discarded recording
            audioRecorder?.stop()
        }
        stopTimer()
        
        resizeForRecording()
        
        DispatchQueue.main.async {
            // Blinking animation for REC indicator
            self.recIndicator.layer?.removeAllAnimations()
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = 1.0
            animation.toValue = 0.4
            animation.duration = 0.8
            animation.autoreverses = true
            animation.repeatCount = .infinity
            self.recIndicator.layer?.add(animation, forKey: "pulse")
            
            self.transcriptTextView.string = ""
        }
        
        let tempDir = FileManager.default.temporaryDirectory
        let fileName = "rec_\(Int(Date().timeIntervalSince1970)).wav"
        let audioFilename = tempDir.appendingPathComponent(fileName)
        
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false
        ]
        
        do {
            audioRecorder = try AVAudioRecorder(url: audioFilename, settings: settings)
            audioRecorder?.delegate = self
            audioRecorder?.record()
            startTimer()
        } catch {
            print("Could not start recording: \(error)")
        }
    }
    
    func stopRecording(cancelled: Bool = false) {
        guard let recorder = audioRecorder, recorder.isRecording else { return }
        
        // Stop animation
        DispatchQueue.main.async {
            self.recIndicator.layer?.removeAllAnimations()
        }
        
        recorder.stop()
        stopTimer()
        audioRecorder = nil 
        
        if cancelled {
            try? FileManager.default.removeItem(at: recorder.url)
            print("Recording cancelled")
            self.close()
        } else {
             resizeForTranscript()
             DispatchQueue.main.async {
                self.transcriptTextView.string = "Transcribing..."
            }
        }
    }
    
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if flag {
             if FileManager.default.fileExists(atPath: recorder.url.path) {
                 onRecordingFinished?(recorder.url.path)
             }
        }
    }
    
    func applyReplacements(to text: String) -> String {
        var finalText = text
        
        // Apply replacements using Regex for whole word matching
        for item in self.replacements {
            if let rawOriginal = item["original"], let rawReplacement = item["replacement"] {
                let original = rawOriginal.trimmingCharacters(in: .whitespacesAndNewlines)
                let replacement = rawReplacement
                
                if original.isEmpty { continue }
                
                do {
                    let escapedOriginal = NSRegularExpression.escapedPattern(for: original)
                    let pattern = "\\b\(escapedOriginal)\\b"
                    let regex = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
                    
                    let range = NSRange(location: 0, length: finalText.utf16.count)
                    let newText = regex.stringByReplacingMatches(in: finalText, options: [], range: range, withTemplate: replacement)
                    
                    if newText != finalText {
                        print("Replaced '\(original)' with '\(replacement)'")
                        finalText = newText
                    }
                } catch {
                    print("Regex error for replacement \(original): \(error)")
                }
            }
        }
        return finalText
    }
    
    func updateTranscript(text: String) {
        DispatchQueue.main.async {
            if self.transcriptStackView.isHidden {
                self.resizeForTranscript()
            }
            
            let finalText = self.applyReplacements(to: text)
            print("Applying replacements to: '\(text)' -> '\(finalText)'")
            
            self.transcriptTextView.string = finalText
        }
    }
    
    // MARK: - Timer Logic
    
    private func startTimer() {
        stopTimer()
        recordingStartTime = Date()
        timerLabel.stringValue = "00:00"
        
        // Use block-based timer with [weak self] to prevent retain cycles
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateTimer()
        }
    }
    
    private func stopTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        timerLabel.stringValue = "00:00"
    }
    
    private func updateTimer() {
        guard let startTime = recordingStartTime else { return }
        let duration = Date().timeIntervalSince(startTime)
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        timerLabel.stringValue = String(format: "%02d:%02d", minutes, seconds)
    }
    
    func updateSize(_ size: NSSize) {}
    func updatePosition(_ position: NSPoint) {}
    
    override func makeKeyAndOrderFront(_ sender: Any?) {
        super.makeKeyAndOrderFront(sender)
        // Ensure accurate position on show
        if let currentSize = contentView?.frame.size {
             centerWindow(newSize: currentSize)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        if audioRecorder?.isRecording == true {
            stopRecording(cancelled: true)
        } else {
            self.close()
        }
    }
    
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Cmd + C
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "c" {
            if !transcriptStackView.isHidden {
                onCopyPressed()
                return true
            }
        }
        
        // Escape (KeyCode 53)
        if event.keyCode == 53 {
            cancelOperation(nil)
            return true
        }
        
        return super.performKeyEquivalent(with: event)
    }
    
    // MARK: - NSTextViewDelegate
    
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(cancelOperation(_:)) {
            self.cancelOperation(nil)
            return true
        }
        return false
    }
}

// MARK: - Helper Classes

class FloatingPanelButton: NSButton {
    
    init(title: String, iconName: String?, isPrimary: Bool) {
        super.init(frame: .zero)
        self.title = "" // Using attributed title or just title below
        self.translatesAutoresizingMaskIntoConstraints = false
        self.bezelStyle = .inline
        self.isBordered = false 
        self.wantsLayer = true
        self.layer?.cornerRadius = 6
        
        let color: NSColor = isPrimary ? .controlAccentColor : .secondaryLabelColor.withAlphaComponent(0.1)
        self.layer?.backgroundColor = isPrimary ? color.withAlphaComponent(0.1).cgColor : color.cgColor
        
        let tintColor: NSColor = isPrimary ? .controlAccentColor : .labelColor
        self.contentTintColor = tintColor
        
        // Create Content Stack
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        // stack.isUserInteractionEnabled = false // Removed: Not available in AppKit. NSStackView passes clicks by default if not handling them.
        
        if let iconName = iconName {
            // Try SF Symbol
            if let image = NSImage(systemSymbolName: iconName, accessibilityDescription: nil) {
                let imageView = NSImageView(image: image)
                imageView.contentTintColor = tintColor
                stack.addArrangedSubview(imageView)
                
                imageView.heightAnchor.constraint(equalToConstant: 12).isActive = true
                imageView.widthAnchor.constraint(equalToConstant: 12).isActive = true
            }
        }
        
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        label.textColor = tintColor
        stack.addArrangedSubview(label)
        
        self.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: self.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        ])
        
        self.heightAnchor.constraint(equalToConstant: 28).isActive = true
        let widthConstraint = self.widthAnchor.constraint(greaterThanOrEqualToConstant: 50)
        widthConstraint.priority = .defaultHigh
        widthConstraint.isActive = true
        
        // Add slightly more padding
        self.widthAnchor.constraint(greaterThanOrEqualTo: stack.widthAnchor, constant: 16).isActive = true
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
