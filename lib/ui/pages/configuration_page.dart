import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:whisper_local/ui/widgets/hotkey_recorder.dart';

import 'package:whisper_local/floating_panel/floating_panel.dart';

class ConfigurationPage extends StatefulWidget {
  final HotKey? currentHotkey;
  final ValueChanged<HotKey> onHotkeyChanged;

  final HotKey? cancelHotkey;
  final ValueChanged<HotKey> onCancelHotkeyChanged;

  const ConfigurationPage({
    super.key,
    this.currentHotkey,
    required this.onHotkeyChanged,
    this.cancelHotkey,
    required this.onCancelHotkeyChanged,
  });

  @override
  State<ConfigurationPage> createState() => _ConfigurationPageState();
}

class _ConfigurationPageState extends State<ConfigurationPage>
    with WidgetsBindingObserver {
  bool _isEnabled = false;
  bool _isAccessibilityEnabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initLaunchAtStartup();
    _checkAccessibility();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAccessibility();
    }
  }

  Future<void> _checkAccessibility() async {
    bool granted = await FloatingPanel.instance.checkAccessibilityPermissions();
    if (mounted) {
      final old = _isAccessibilityEnabled;
      setState(() {
        _isAccessibilityEnabled = granted;
      });
      // Optionally notify user if it just got enabled?
      if (!old && granted) {
        print("Accessibility permission granted!");
      }
    }
  }

  Future<void> _requestAccessibility() async {
    // This will open System Settings if not granted
    await FloatingPanel.instance.requestAccessibilityPermissions();
    // We can't know when they come back exactly, but the observer will catch the resume.
  }

  Future<void> _initLaunchAtStartup() async {
    try {
      PackageInfo packageInfo = await PackageInfo.fromPlatform();

      print("[LaunchAtStartup] AppName: ${packageInfo.appName}");
      print("[LaunchAtStartup] Executable: ${Platform.resolvedExecutable}");

      launchAtStartup.setup(
        appName: packageInfo.appName,
        appPath: Platform.resolvedExecutable,
      );

      bool isEnabled = await launchAtStartup.isEnabled();
      print("[LaunchAtStartup] Current status: $isEnabled");

      if (mounted) {
        setState(() {
          _isEnabled = isEnabled;
        });
      }
    } catch (e) {
      print("[LaunchAtStartup] Error initializing: $e");
    }
  }

  Future<void> _updateLaunchAtStartup(bool value) async {
    try {
      if (value) {
        print("[LaunchAtStartup] Enabling...");
        await launchAtStartup.enable();
      } else {
        print("[LaunchAtStartup] Disabling...");
        await launchAtStartup.disable();
      }

      bool isEnabled = await launchAtStartup.isEnabled();
      print("[LaunchAtStartup] New status: $isEnabled");

      setState(() {
        _isEnabled = isEnabled;
      });
    } catch (e) {
      print("[LaunchAtStartup] Error updating: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        _buildSectionHeader("Keyboard Shortcuts"),
        const SizedBox(height: 16),
        HotkeyRecorder(
          title: "Toggle Recording",
          description: "Starts and stops recordings",
          initialHotkey: widget.currentHotkey,
          defaultHotkey: HotKey(
            key: PhysicalKeyboardKey.space,
            modifiers: [HotKeyModifier.control],
            scope: HotKeyScope.system,
          ),
          onHotkeyChanged: widget.onHotkeyChanged,
        ),
        const SizedBox(height: 12),
        HotkeyRecorder(
          title: "Cancel Recording",
          description: "Discards the active recording",
          initialHotkey: widget.cancelHotkey,
          defaultHotkey: HotKey(
            key: PhysicalKeyboardKey.escape,
            modifiers: [],
            scope: HotKeyScope.system,
          ),
          onHotkeyChanged: widget.onCancelHotkeyChanged,
        ),

        const SizedBox(height: 32),
        _buildSectionHeader("Application"),
        const SizedBox(height: 16),

        _buildAppSettingCard(
          title: "Launch on login",
          action: CupertinoSwitch(
            value: _isEnabled,
            onChanged: _updateLaunchAtStartup,
          ),
          showHelp: true,
        ),

        // Accessibility Section
        _buildAppSettingCard(
          title: "Accessibility Permission",
          action: _isAccessibilityEnabled
              ? const Row(
                  children: [
                    Icon(
                      CupertinoIcons.check_mark_circled_solid,
                      color: Colors.green,
                    ),
                    SizedBox(width: 6),
                    Text("Granted", style: TextStyle(color: Colors.green)),
                  ],
                )
              : CupertinoButton(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  color: Colors.blue,
                  minSize: 0,
                  onPressed: _requestAccessibility,
                  child: const Text("Grant", style: TextStyle(fontSize: 14)),
                ),
          showHelp: true,
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: Colors.black54,
      ),
    );
  }

  Widget _buildAppSettingCard({
    required String title,
    required Widget action,
    bool showHelp = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9F9),
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 14, color: Colors.black87),
            ),
          ),
          action,
          if (showHelp) ...[
            const SizedBox(width: 12),
            Tooltip(
              message: "Required to insert text into other apps",
              child: Icon(
                CupertinoIcons.question_circle,
                size: 16,
                color: Colors.grey.shade400,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
