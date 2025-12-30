import 'dart:async';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:whisper_local/src/rust/api.dart';
import 'package:whisper_local/src/rust/frb_generated.dart';
import 'package:whisper_local/floating_panel/floating_panel.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

Future<void> main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      print("Initializing...");

      // Must add this line.
      await hotKeyManager.unregisterAll();

      print("Initializing RustLib...");
      await RustLib.init();
      print("RustLib initialized.");

      runApp(const MyApp());
    },
    (error, stack) {
      print("Global Error Caught: $error");
      print(stack);
    },
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _record = AudioRecorder();
  bool _isRecording = false;
  String _transcription = "Press Record to start...";
  String _status = "Ready";
  bool _isPanelVisible = false;

  @override
  void initState() {
    super.initState();
    _initApp();
    _checkPanelVisibility();
    _setupHotKey();
  }

  void _setupHotKey() async {
    HotKey hotKey = HotKey(
      key: PhysicalKeyboardKey.space,
      modifiers: [HotKeyModifier.control],
      scope: HotKeyScope.system, // Set as system-wide hotkey.
    );
    await hotKeyManager.register(
      hotKey,
      keyDownHandler: (hotKey) {
        print('onKeyDown+${hotKey.toJson()}');
        _togglePanel();
      },
    );
  }

  Future<void> _checkPanelVisibility() async {
    final visible = await FloatingPanel.instance.isVisible();
    setState(() {
      _isPanelVisible = visible;
    });
  }

  Future<void> _showPanel() async {
    await FloatingPanel.instance.show(width: 300, height: 400);
    _checkPanelVisibility();
  }

  Future<void> _hidePanel() async {
    // Note: The example used hide(), but the package might support close() or hide().
    // Assuming hide() based on user example.
    await FloatingPanel.instance.hide();
    _checkPanelVisibility();
  }

  Future<void> _togglePanel() async {
    if (_isPanelVisible) {
      await _hidePanel();
    } else {
      await _showPanel();
    }
  }

  void _initApp() async {
    // Setup Floating Panel Handler
    FloatingPanel.instance.setTranscriptionHandler((path) async {
      print("Received transcription request for: $path");
      try {
        final result = await transcribeAudio(audioPath: path);
        return result;
      } catch (e) {
        return "Error: $e";
      }
    });

    // Initialize Model
    try {
      setState(() => _status = "Initializing Model...");
      final modelDir = await _copyAssets();
      print("Initializing model with path: $modelDir");

      initModel(modelDir: modelDir);
      print("Model initialized.");
      setState(() => _status = "Ready");
    } catch (e) {
      print("Model Initialization Error: $e");
      setState(() => _status = "Model Init Error: $e");
    }
  }

  Future<String> _copyAssets() async {
    final appDocDir = await getApplicationDocumentsDirectory();
    final modelRootDir = Directory('${appDocDir.path}/moonshine-merge-onnx');

    // Create directories
    if (!await modelRootDir.exists()) {
      await modelRootDir.create(recursive: true);
    }
    final onnxDir = Directory('${modelRootDir.path}/onnx');
    if (!await onnxDir.exists()) {
      await onnxDir.create(recursive: true);
    }

    // Copy Files
    // Subdirectory files
    await _copyAssetFile(
      'assets/moonshine-merge-onnx/onnx/encoder_model.onnx',
      '${onnxDir.path}/encoder_model.onnx',
    );
    await _copyAssetFile(
      'assets/moonshine-merge-onnx/onnx/decoder_model_merged.onnx',
      '${onnxDir.path}/decoder_model_merged.onnx',
    );

    // Root model files
    await _copyAssetFile(
      'assets/moonshine-merge-onnx/tokenizer.json',
      '${modelRootDir.path}/tokenizer.json',
    );
    await _copyAssetFile(
      'assets/moonshine-merge-onnx/preprocessor_config.json',
      '${modelRootDir.path}/preprocessor_config.json',
    );
    // Config might be optional but good to have if present
    await _copyAssetFile(
      'assets/moonshine-merge-onnx/config.json',
      '${modelRootDir.path}/config.json',
    );

    return modelRootDir.path;
  }

  Future<void> _copyAssetFile(String assetPath, String targetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final file = File(targetPath);
      await file.writeAsBytes(bytes);
      print("Copied $assetPath to $targetPath");
    } catch (e) {
      print("Error copying $assetPath: $e");
    }
  }

  @override
  void dispose() {
    _record.dispose();
    super.dispose();
  }

  // --- Audio Logic ---
  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    try {
      if (await _record.hasPermission()) {
        final tempDir = await getTemporaryDirectory();
        final path =
            '${tempDir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.wav';

        await _record.start(
          const RecordConfig(
            encoder: AudioEncoder.wav,
            sampleRate: 16000,
            numChannels: 1,
            // bitRate is optional, let Encoder decide or default
          ),
          path: path,
        );

        setState(() {
          _isRecording = true;
          _status = "Recording...";
          _transcription = "";
        });
      }
    } catch (e) {
      setState(() => _status = "Error: $e");
    }
  }

  Future<void> _stopRecording() async {
    try {
      final path = await _record.stop();
      setState(() {
        _isRecording = false;
      });

      if (path != null) {
        setState(() => _status = "Transcribing...");
        try {
          final result = await transcribeAudio(audioPath: path);
          setState(() {
            _transcription = result;
            _status = "Done";
          });
        } catch (e) {
          setState(() => _status = "Error: $e");
        }
      }
    } catch (e) {
      setState(() {
        _isRecording = false;
        _status = "Stop Error: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData.light(),
      home: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () {
            // windowManager.hide(); // Disabled
            print("Escape pressed");
          },
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Colors.white.withValues(alpha: 0.95),
            body: Column(
              children: [
                // Header
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: Colors.grey)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Moonshine AI",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        icon: const Icon(CupertinoIcons.xmark),
                        onPressed: () {
                          // windowManager.hide(); // Disabled
                          print("Close button pressed (logic disabled)");
                          exit(
                            0,
                          ); // Optional: Quit app since hiding is not available
                        },
                      ),
                    ],
                  ),
                ),

                // Status
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    _status,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ),

                // Transcript Area
                Expanded(
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        _transcription,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
                ),

                // Controls
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isRecording ? Colors.red : Colors.blue,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                    ),
                    onPressed: _toggleRecording,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isRecording
                              ? CupertinoIcons.stop_fill
                              : CupertinoIcons.mic_fill,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isRecording ? "Stop Recording" : "Start Recording",
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _togglePanel,
                  child: Text(
                    _isPanelVisible
                        ? "Hide Floating Panel"
                        : "Show Floating Panel",
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
