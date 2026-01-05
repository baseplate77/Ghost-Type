import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'package:whisper_local/src/rust/api.dart';
import 'package:whisper_local/src/rust/frb_generated.dart';
import 'package:whisper_local/floating_panel/floating_panel.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';
import 'package:whisper_local/ui/layout/main_layout.dart';
import 'package:whisper_local/utils/replacements_manager.dart';

Future<void> main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // Initialize Replacements (loads prefs and syncs to native)
      await ReplacementsManager().init();

      await WindowManager.instance.ensureInitialized();
      print("Initializing...");

      // Must add this line.
      await hotKeyManager.unregisterAll();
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
  HotKey? _toggleHotkey;
  HotKey? _cancelHotkey;

  @override
  void initState() {
    super.initState();
    trayManager.addListener(this);
    windowManager.addListener(this);
    _initTray();
    _initApp();
    _setupHotKey();
  }

  @override
  void dispose() {
    trayManager.removeListener(this);
    windowManager.removeListener(this);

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
    trayManager.popUpContextMenu();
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
    _toggleHotkey = HotKey(
      key: PhysicalKeyboardKey.space,
      modifiers: [HotKeyModifier.control],
      scope: HotKeyScope.system,
    );
    _cancelHotkey = HotKey(
      key: PhysicalKeyboardKey.escape,
      modifiers: [],
      scope: HotKeyScope.system,
    );

    await _registerHotkey(_toggleHotkey!, _togglePanel);
    await _registerHotkey(_cancelHotkey!, _cancelRecording);
  }

  Future<void> _registerHotkey(HotKey hotKey, VoidCallback handler) async {
    // Note: We're not calling unregisterAll() here anymore to avoid wiping other keys
    // when updating just one. Handled in update methods.

    await hotKeyManager.register(
      hotKey,
      keyDownHandler: (hotKey) {
        print('onKeyDown+${hotKey.toJson()}');
        handler();
      },
    );
  }

  Future<void> _updateToggleHotkey(HotKey newHotkey) async {
    if (_toggleHotkey != null) await hotKeyManager.unregister(_toggleHotkey!);
    setState(() {
      _toggleHotkey = newHotkey;
    });
    await _registerHotkey(newHotkey, _togglePanel);
  }

  Future<void> _updateCancelHotkey(HotKey newHotkey) async {
    if (_cancelHotkey != null) await hotKeyManager.unregister(_cancelHotkey!);
    setState(() {
      _cancelHotkey = newHotkey;
    });
    await _registerHotkey(newHotkey, _cancelRecording);
  }

  Future<void> _cancelRecording() async {
    // Implement cancel logic
    await FloatingPanel.instance.cancelRecording();
  }

  Future<void> _togglePanel() async {
    final bool isVisible = await FloatingPanel.instance.isVisible();
    if (isVisible) {
      await FloatingPanel.instance
          .hide(); // Or stopRecording, depending on desired global hotkey behavior
    } else {
      await FloatingPanel.instance.show(width: 300, height: 400);
    }
  }

  String? _modelPath;

  void _initApp() async {
    // 1. Prepare Model Assets (but don't load yet)
    try {
      final modelDir = await _copyAssets();
      print("Assets ready at: $modelDir");
      _modelPath = modelDir;
    } catch (e) {
      print("Asset Copy Error: $e");
    }

    // 2. Setup Floating Panel Handler
    FloatingPanel.instance.setTranscriptionHandler((path) async {
      print("Received transcription request for: $path");

      if (_modelPath == null) {
        return "Error: Model assets not found.";
      }

      try {
        // A. Load Model
        print("Loading model...");
        initModel(modelDir: _modelPath!);

        // B. Transcribe
        print("Transcribing...");
        final result = await transcribeAudio(audioPath: path);

        // C. Release Model
        print("Releasing model...");
        releaseModel();

        // D. Clean up Audio File
        final file = File(path);
        if (await file.exists()) {
          try {
            await file.delete();
            print("Deleted temporary audio file: $path");
          } catch (e) {
            print("Failed to delete audio file: $e");
          }
        }

        return result;
      } catch (e) {
        // Ensure model is released even on error
        try {
          releaseModel();
        } catch (_) {}

        // Clean up file on error too
        try {
          final file = File(path);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {}

        return "Error: $e";
      }
    });

    // Remove old eager initialization
    // initModel(modelDir: modelDir);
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
      final file = File(targetPath);
      if (await file.exists()) {
        print("File already exists at $targetPath, skipping copy.");
        return;
      }
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      await file.writeAsBytes(bytes);
      print("Copied $assetPath to $targetPath");
    } catch (e) {
      print("Error copying $assetPath: $e");
    }
  }

  // --- Audio Logic ---

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'SF Pro Display', // Assuming a macOS compatible font
        scaffoldBackgroundColor: const Color(0xFFF3F2ED),
        colorScheme: ColorScheme.fromSwatch(
          primarySwatch: Colors.blue,
          backgroundColor: const Color(0xFFF3F2ED),
        ),
        useMaterial3: true,
      ),
      home: MainLayout(
        currentHotkey: _toggleHotkey,
        onHotkeyChanged: _updateToggleHotkey,
        cancelHotkey: _cancelHotkey,
        onCancelHotkeyChanged: _updateCancelHotkey,
      ),
    );
  }
}
