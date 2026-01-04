import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

class HotkeyRecorder extends StatefulWidget {
  final String title;
  final String description;
  final HotKey? initialHotkey;
  final HotKey? defaultHotkey;
  final ValueChanged<HotKey> onHotkeyChanged;

  const HotkeyRecorder({
    super.key,
    required this.title,
    required this.description,
    this.initialHotkey,
    this.defaultHotkey,
    required this.onHotkeyChanged,
  });

  @override
  State<HotkeyRecorder> createState() => _HotkeyRecorderState();
}

class _HotkeyRecorderState extends State<HotkeyRecorder> {
  bool _isRecording = false;
  HotKey? _currentHotkey;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _currentHotkey = widget.initialHotkey;
  }

  @override
  void didUpdateWidget(HotkeyRecorder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialHotkey != oldWidget.initialHotkey) {
      _currentHotkey = widget.initialHotkey;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _startRecording() {
    setState(() {
      _isRecording = true;
    });
    _focusNode.requestFocus();
  }

  void _stopRecording() {
    setState(() {
      _isRecording = false;
    });
    _focusNode.unfocus();
  }

  void _resetHotkey() {
    final defaultHotkey =
        widget.defaultHotkey ??
        HotKey(
          key: PhysicalKeyboardKey.space,
          modifiers: [HotKeyModifier.control],
          scope: HotKeyScope.system,
        );

    setState(() {
      _currentHotkey = defaultHotkey;
    });
    widget.onHotkeyChanged(defaultHotkey);
  }

  void _handleKeyEvent(KeyEvent event) {
    if (!_isRecording) return;
    if (event is! KeyDownEvent) return; // Only handle key down

    final key = event.physicalKey;

    // Ignore standalone modifiers
    // Ignore standalone modifiers
    if (key == PhysicalKeyboardKey.controlLeft ||
        key == PhysicalKeyboardKey.controlRight ||
        key == PhysicalKeyboardKey.altLeft ||
        key == PhysicalKeyboardKey.altRight ||
        key == PhysicalKeyboardKey.metaLeft ||
        key == PhysicalKeyboardKey.metaRight ||
        key == PhysicalKeyboardKey.shiftLeft ||
        key == PhysicalKeyboardKey.shiftRight) {
      return;
    }

    // Capture modifiers
    List<HotKeyModifier> modifiers = [];
    if (HardwareKeyboard.instance.isMetaPressed) {
      modifiers.add(HotKeyModifier.meta);
    }
    if (HardwareKeyboard.instance.isControlPressed) {
      modifiers.add(HotKeyModifier.control);
    }
    if (HardwareKeyboard.instance.isAltPressed) {
      modifiers.add(HotKeyModifier.alt);
    }
    if (HardwareKeyboard.instance.isShiftPressed) {
      modifiers.add(HotKeyModifier.shift);
    }

    // Limit to 2 keys (modifier + key) implicitly by how we define it?
    // User asked "only 2 key are allowed". This usually means 1 modifier + 1 key or 2 modifiers?
    // Let's assume standard HotKey structure: Modifiers + Key.
    // We will use the captured modifiers and the pressed key.

    final newHotkey = HotKey(
      key: key,
      modifiers: modifiers,
      scope: HotKeyScope.system,
    );

    setState(() {
      _currentHotkey = newHotkey;
    });

    widget.onHotkeyChanged(newHotkey);
    _stopRecording();
  }

  String _getModifierSymbol(HotKeyModifier modifier) {
    switch (modifier) {
      case HotKeyModifier.meta:
        return "⌘";
      case HotKeyModifier.control:
        return "⌃";
      case HotKeyModifier.alt:
        return "⌥";
      case HotKeyModifier.shift:
        return "⇧";
      default:
        return "";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _isRecording ? Colors.blue : Colors.grey.shade200,
          width: _isRecording ? 2 : 1,
        ),
      ),
      child: KeyboardListener(
        focusNode: _focusNode,
        onKeyEvent: _handleKeyEvent,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isRecording ? "Press keys..." : widget.description,
                    style: TextStyle(
                      fontSize: 13,
                      color: _isRecording ? Colors.blue : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            if (_isRecording)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              IconButton(
                onPressed: _resetHotkey,
                icon: Icon(
                  Icons.refresh,
                  size: 16,
                  color: Colors.grey.shade400,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            const SizedBox(width: 12),
            if (_isRecording)
              const Text(
                "Recording...",
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  color: Colors.grey,
                ),
              )
            else
              InkWell(
                onTap: _startRecording,
                borderRadius: BorderRadius.circular(6),
                child: _currentHotkey != null
                    ? Row(
                        children: [
                          ..._currentHotkey!.modifiers?.map(
                                (m) => _buildKeyChange(_getModifierSymbol(m)),
                              ) ??
                              [],
                          _buildKeyChange(_currentHotkey!.key.keyLabel),
                        ],
                      )
                    : const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          "None",
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeyChange(String label) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF333333),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }
}
