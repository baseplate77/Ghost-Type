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
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

Future<void> main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      print("Initializing...");

      // Must add this line.
      await hotKeyManager.unregisterAll();
      await windowManager.ensureInitialized();
      await trayManager.setIcon(
        'assets/images/app_icon.png',
      ); // Ensure this asset exists

      WindowOptions windowOptions = const WindowOptions(
        size: Size(800, 600),
        center: true,
        backgroundColor: Colors.transparent,
        skipTaskbar: false,
        titleBarStyle: TitleBarStyle.normal,
      );

      await windowManager.waitUntilReadyToShow(windowOptions, () async {
        await windowManager.show();
        await windowManager.focus();
        await windowManager.setPreventClose(
          true,
        ); // Prevent app from closing on 'x'
      });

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

class _MyAppState extends State<MyApp> with TrayListener, WindowListener {
  final _record = AudioRecorder();
  bool _isRecording = false;
  String _transcription = "Press Record to start...";
  String _status = "Ready";
  bool _isPanelVisible = false;

  @override
  void initState() {
    super.initState();
    trayManager.addListener(this);
    windowManager.addListener(this);
    _initTray();
    _initApp();
    _checkPanelVisibility();
    _setupHotKey();
  }

  @override
  void dispose() {
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    _record.dispose();
    super.dispose();
  }

  Future<void> _initTray() async {
    await trayManager.setIcon(
      Platform.isWindows
          ? 'assets/images/app_icon.ico'
          : 'assets/images/app_icon.png',
    );
    Menu menu = Menu(
      items: [
        MenuItem(key: 'show_window', label: 'Open'),
        MenuItem.separator(),
        MenuItem(key: 'exit_app', label: 'Quit'),
      ],
    );
    await trayManager.setContextMenu(menu);
  }

  @override
  void onTrayIconMouseDown() {
    windowManager.show();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    if (menuItem.key == 'show_window') {
      windowManager.show();
    } else if (menuItem.key == 'exit_app') {
      windowManager.destroy(); // Properly close the window
      exit(0); // Kill the process
    }
  }

  @override
  void onWindowClose() async {
    bool _isPreventClose = await windowManager.isPreventClose();
    if (_isPreventClose) {
      windowManager.hide(); // Hide instead of closing
    }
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
      // Using keyDownHandler for responsiveness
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
    await FloatingPanel.instance.hide();
    _checkPanelVisibility();
  }

  Future<void> _togglePanel() async {
    // Check actual native visibility to ensure state is in sync
    final bool isVisible = await FloatingPanel.instance.isVisible();
    setState(() {
      _isPanelVisible = isVisible;
    });

    if (isVisible) {
      await FloatingPanel.instance.stopRecording();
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
    final modelRootDir = Directory('${appDocDir.path}/parakeet-tdt-0.6b-v2');

    // Create directories
    if (!await modelRootDir.exists()) {
      await modelRootDir.create(recursive: true);
    }

    // Copy Parakeet Files
    final files = [
      'decoder.int8.onnx',
      'encoder.int8.onnx',
      'joint.enc.int8.onnx',
      'joint.joint_net.int8.onnx',
      'joint.pred.int8.onnx',
      'nemo128.onnx',
      'tokens.txt',
    ];

    for (var file in files) {
      await _copyAssetFile(
        'assets/parakeet-tdt-0.6b-v2/$file',
        '${modelRootDir.path}/$file',
      );
    }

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
          const SingleActivator(LogicalKeyboardKey.escape): () async {
            print("Escape pressed - Cancelling");
            await FloatingPanel.instance.cancelRecording();
            // Force hide panel if visible on native side, potentially via _hidePanel()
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
                          // Hide instead of quit when close button is pressed
                          windowManager.hide();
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

                // Permission Button
                FutureBuilder<bool>(
                  future: FloatingPanel.instance
                      .checkAccessibilityPermissions(),
                  builder: (context, snapshot) {
                    if (snapshot.hasData && snapshot.data == false) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: ElevatedButton.icon(
                          icon: const Icon(
                            Icons.lock_open,
                            color: Colors.white,
                          ),
                          label: const Text("Grant Accessibility Permission"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            await FloatingPanel.instance
                                .requestAccessibilityPermissions();
                            setState(() {}); // Rebuild to check again
                          },
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
