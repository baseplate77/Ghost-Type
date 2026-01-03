//
//  FloatingPanel.swift
//  floating_panel
//

import AppKit
import AVFoundation

class FloatingPanel: NSPanel, AVAudioRecorderDelegate {
    
    // UI Elements
    private let containerView = NSView()
    private let rootStackView = NSStackView() // Master vertical stack
    
    // Mode 1: Recording UI
    private let recordingStackView = NSStackView()
    private let recIndicator: NSView = {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.red.cgColor
        view.layer?.cornerRadius = 6
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    
    private let recLabel: NSTextField = {
        let label = NSTextField(labelWithString: "REC")
        label.font = NSFont.boldSystemFont(ofSize: 13)
        label.textColor = NSColor.labelColor
        return label
    }()
    
    private let timerLabel: NSTextField = {
        let label = NSTextField(labelWithString: "00:00")
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 24, weight: .semibold)
        label.textColor = NSColor.labelColor
        label.alignment = .center
        return label
    }()
    
    private let stopButton = FloatingPanelButton(title: "Stop recording", icon: nil)
    private let cancelButton = FloatingPanelButton(title: "Cancel", icon: nil)
    
    // Mode 2: Transcript UI
    private let transcriptStackView = NSStackView()
    private var transcriptScrollView: NSScrollView!
    private var transcriptTextView: NSTextView!
    
    private let transcriptActionStack = NSStackView()
    private let copyButton = FloatingPanelButton(title: "Copy", icon: nil)
    private let restartButton = FloatingPanelButton(title: "Record", icon: nil)
    
    // Logic
    private var audioRecorder: AVAudioRecorder?
    private var recordingTimer: Timer?
    private var recordingStartTime: Date?
    var onRecordingFinished: ((String) -> Void)?
    
    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], // Removed .titled to remove border
            backing: .buffered,
            defer: false
        )
        
        setupWindow()
        setupContentView(size: size)
        setupUI()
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
        return true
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
        
        // 1. Container Card
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.wantsLayer = true
        containerView.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        containerView.layer?.cornerRadius = 24
        containerView.layer?.shadowColor = NSColor.black.cgColor
        containerView.layer?.shadowOpacity = 0.2
        containerView.layer?.shadowOffset = CGSize(width: 0, height: -2)
        containerView.layer?.shadowRadius = 10
        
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
        // Padding: Top 8, Left 20, Bottom 8, Right 20
        recordingStackView.edgeInsets = NSEdgeInsets(top: 8, left: 20, bottom: 8, right: 20)
        
        // Left
        let leftStack = NSStackView()
        leftStack.orientation = .horizontal
        leftStack.spacing = 8
        recIndicator.widthAnchor.constraint(equalToConstant: 12).isActive = true
        recIndicator.heightAnchor.constraint(equalToConstant: 12).isActive = true
        leftStack.addArrangedSubview(recIndicator)
        leftStack.addArrangedSubview(recLabel)
        
        // Right
        let rightStack = NSStackView()
        rightStack.orientation = .horizontal
        rightStack.spacing = 12
        stopButton.target = self
        stopButton.action = #selector(onStopPressed)
        cancelButton.target = self
        cancelButton.action = #selector(onCancelPressed)
        rightStack.addArrangedSubview(stopButton)
        rightStack.addArrangedSubview(cancelButton)
        
        // Assemble Recording Stack
        recordingStackView.addArrangedSubview(leftStack)
        recordingStackView.addArrangedSubview(NSView()) // Spacer
        recordingStackView.addArrangedSubview(timerLabel)
        recordingStackView.addArrangedSubview(NSView()) // Spacer
        recordingStackView.addArrangedSubview(rightStack)
        recordingStackView.setHuggingPriority(.defaultLow, for: .horizontal)

        
        // --- SETUP TRANSCRIPT UI ---
        transcriptStackView.orientation = .vertical
        transcriptStackView.alignment = .centerX
        transcriptStackView.spacing = 12
        // Padding: Top 16, Left 16, Bottom 16, Right 16
        transcriptStackView.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        
        transcriptScrollView = NSTextView.scrollableTextView()
        transcriptScrollView.drawsBackground = false
        transcriptTextView = (transcriptScrollView.documentView as! NSTextView)
        transcriptTextView.isEditable = true
        transcriptTextView.isSelectable = true
        transcriptTextView.font = NSFont.systemFont(ofSize: 14)
        transcriptTextView.textColor = NSColor.labelColor
        transcriptTextView.drawsBackground = false
        
        // Actions
        transcriptActionStack.orientation = .horizontal
        transcriptActionStack.spacing = 10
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
        // Force Transcript Stack to fill width of Root Stack
        // Must be activated AFTER adding to view hierarchy
        transcriptStackView.widthAnchor.constraint(equalTo: rootStackView.widthAnchor).isActive = true
        
        // ScrollView width relative to Stack (taking into account 16px padding on each side = 32)
        transcriptScrollView.widthAnchor.constraint(equalTo: transcriptStackView.widthAnchor, constant: -32).isActive = true
        transcriptScrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 60).isActive = true
        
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
        resizeForRecording()
        
        DispatchQueue.main.async {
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
    
    func updateTranscript(text: String) {
        DispatchQueue.main.async {
            if self.transcriptStackView.isHidden {
                self.resizeForTranscript()
            }
            self.transcriptTextView.string = text
        }
    }
    
    // MARK: - Timer Logic
    
    private func startTimer() {
        recordingStartTime = Date()
        timerLabel.stringValue = "00:00"
        recordingTimer = Timer.scheduledTimer(timeInterval: 1.0, target: self, selector: #selector(updateTimer), userInfo: nil, repeats: true)
    }
    
    private func stopTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
        timerLabel.stringValue = "00:00"
    }
    
    @objc private func updateTimer() {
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
            // Only perform if we are not recording (i.e. showing transcript)
            // But usually Cmd+C works anytime. For this specific flow, let's copy whatever is in transcriptTextView if visible.
            
            if !transcriptStackView.isHidden {
                onCopyPressed()
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

// MARK: - Helper Classes

class FloatingPanelButton: NSButton {
    
    init(title: String, icon: NSImage?) {
        super.init(frame: .zero)
        self.title = title 
        self.translatesAutoresizingMaskIntoConstraints = false
        self.bezelStyle = .inline
        self.isBordered = false 
        self.wantsLayer = true
        self.layer?.backgroundColor = NSColor(white: 0.95, alpha: 1.0).cgColor 
        self.layer?.cornerRadius = 8
        self.contentTintColor = NSColor.black
        
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.black
        ]
        self.attributedTitle = NSAttributedString(string: title, attributes: attrs)
        
        self.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let widthConstraint = self.widthAnchor.constraint(greaterThanOrEqualToConstant: 60)
        widthConstraint.priority = .defaultHigh
        widthConstraint.isActive = true
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
