//
//  FloatingPanel.swift
//  floating_panel
//

import AppKit
import AVFoundation

class FloatingPanel: NSPanel, AVAudioRecorderDelegate {
    
    // UI Elements
    private let stackView = NSStackView()
    private var transcriptScrollView: NSScrollView!
    private var transcriptTextView: NSTextView!
    private let recordButton = NSButton()
    
    // Audio
    private var audioRecorder: AVAudioRecorder?
    var onRecordingFinished: ((String) -> Void)?
    
    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel, .titled, .resizable],
            backing: .buffered,
            defer: false
        )
        
        setupWindow()
        setupContentView(size: size)
        setupUI()
    }
    
    private func setupWindow() {
        backgroundColor = NSColor.windowBackgroundColor
        isOpaque = true
        hasShadow = true
        level = .floating
        isMovableByWindowBackground = true
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary
        ]
    }
    
    private func setupContentView(size: NSSize) {
        let view = NSView(frame: NSRect(origin: .zero, size: size))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        
        self.contentView = view
        
        // Position at bottom-center of screen with padding
        if let screen = NSScreen.main {
            let padding: CGFloat = 60
            let screenFrame = screen.visibleFrame
            let xPosition = screenFrame.minX + (screenFrame.width - size.width) / 2
            let yPosition = screenFrame.minY + padding
            
            setFrameOrigin(NSPoint(x: xPosition, y: yPosition))
        }
    }
    
    private func setupUI() {
        guard let contentView = self.contentView else { return }
        
        // Stack View
        stackView.orientation = .vertical
        stackView.alignment = .centerX
        stackView.spacing = 10
        stackView.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        
        contentView.addSubview(stackView)
        
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: contentView.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        
        // Transcript Text View
        let scrollableTextView = NSTextView.scrollableTextView()
        transcriptScrollView = scrollableTextView
        transcriptTextView = (scrollableTextView.documentView as! NSTextView)
        
        transcriptScrollView.hasVerticalScroller = true
        transcriptScrollView.borderType = .bezelBorder
        
        transcriptTextView.isEditable = false
        transcriptTextView.isSelectable = true
        transcriptTextView.font = NSFont.systemFont(ofSize: 14)
        transcriptTextView.textColor = NSColor.labelColor
        transcriptTextView.drawsBackground = true
        transcriptTextView.backgroundColor = NSColor.textBackgroundColor
        
        stackView.addArrangedSubview(transcriptScrollView)
        
        // Constrain scroll view height
        transcriptScrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 100).isActive = true
        transcriptScrollView.widthAnchor.constraint(equalTo: stackView.widthAnchor, constant: -20).isActive = true
        
        // Record Button
        recordButton.title = "Start Recording"
        recordButton.bezelStyle = .rounded
        recordButton.target = self
        recordButton.action = #selector(toggleRecording)
        
        stackView.addArrangedSubview(recordButton)
    }
    
    @objc private func toggleRecording() {
        if let recorder = audioRecorder, recorder.isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }
    
    private func startRecording() {
        let tempDir = FileManager.default.temporaryDirectory
        // 16kHz WAV as required by Whisper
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
            
            DispatchQueue.main.async {
                self.recordButton.title = "Stop Recording"
                self.transcriptTextView.string = "Recording..."
            }
        } catch {
            print("Could not start recording: \(error)")
        }
    }
    
    private func stopRecording() {
        audioRecorder?.stop()
        audioRecorder = nil
        
        DispatchQueue.main.async {
            self.recordButton.title = "Start Recording"
            self.transcriptTextView.string = "Transcribing..."
        }
    }
    
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if flag {
            onRecordingFinished?(recorder.url.path)
        } else {
            DispatchQueue.main.async {
                self.transcriptTextView.string = "Recording failed."
            }
        }
    }
    
    func updateTranscript(text: String) {
        DispatchQueue.main.async {
            self.transcriptTextView.string = text
        }
    }
    
    func updateSize(_ size: NSSize) {
        setContentSize(size)
    }
    
    func updatePosition(_ position: NSPoint) {
        setFrameOrigin(position)
    }
}
