import 'package:flutter/services.dart';

/// A Flutter plugin for creating floating panels on macOS.
///
/// This plugin allows you to create a floating panel window that stays on top
/// of other windows and can be positioned anywhere on the screen.
class FloatingPanel {
  FloatingPanel._() {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  static final FloatingPanel instance = FloatingPanel._();

  final MethodChannel _channel = const MethodChannel('macos_floating_panel');
  Future<String> Function(String path)? _transcriptionHandler;

  void setTranscriptionHandler(Future<String> Function(String path) handler) {
    _transcriptionHandler = handler;
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'transcribe':
        if (_transcriptionHandler != null) {
          final String path = call.arguments as String;
          return await _transcriptionHandler!(path);
        }
        return "Error: No handler registered";
      default:
        throw MissingPluginException();
    }
  }

  /// Shows the floating panel.
  ///
  /// Optionally provide [width] and [height] to set the panel size.
  /// Optionally provide [x] and [y] to set the panel position.
  /// Returns true if the panel was shown successfully.
  Future<bool> show({
    double? width,
    double? height,
    double? x,
    double? y,
  }) async {
    final Map<String, dynamic> args = <String, dynamic>{};
    if (width != null) args['width'] = width;
    if (height != null) args['height'] = height;
    if (x != null) args['x'] = x;
    if (y != null) args['y'] = y;
    final bool? result = await _channel.invokeMethod<bool>('show', args);
    return result ?? false;
  }

  /// Hides the floating panel.
  ///
  /// Returns true if the panel was hidden successfully.
  Future<bool> hide() async {
    final bool? result = await _channel.invokeMethod<bool>('hide');
    return result ?? false;
  }

  /// Checks if the floating panel is currently visible.
  ///
  /// Returns true if the panel is visible, false otherwise.
  Future<bool> isVisible() async {
    final bool? result = await _channel.invokeMethod<bool>('isVisible');
    return result ?? false;
  }

  /// Sets the size of the floating panel.
  ///
  /// [width] and [height] are required parameters in points.
  /// Returns true if the size was set successfully.
  Future<bool> setSize(double width, double height) async {
    final bool? result = await _channel.invokeMethod<bool>(
      'setSize',
      <String, dynamic>{'width': width, 'height': height},
    );
    return result ?? false;
  }

  /// Sets the position of the floating panel.
  ///
  /// [x] and [y] are required parameters in points from the bottom-left corner.
  /// Returns true if the position was set successfully.
  Future<bool> setPosition(double x, double y) async {
    final bool? result = await _channel.invokeMethod<bool>(
      'setPosition',
      <String, dynamic>{'x': x, 'y': y},
    );
    return result ?? false;
  }

  /// Checks if the application has accessibility permissions.
  ///
  /// Returns true if permissions are granted.
  Future<bool> checkAccessibilityPermissions() async {
    final bool? result = await _channel.invokeMethod<bool>(
      'checkAccessibilityPermissions',
    );
    return result ?? false;
  }

  /// Requests accessibility permissions.
  ///
  /// Returns true if permissions are granted (or already were).
  Future<bool> requestAccessibilityPermissions() async {
    final bool? result = await _channel.invokeMethod<bool>(
      'requestAccessibilityPermissions',
    );
    return result ?? false;
  }

  /// Updates the transcript text in the floating panel.
  Future<void> updateTranscript(String text) async {
    await _channel.invokeMethod('updateTranscript', {'text': text});
  }

  /// Stops the recording (and triggers transcription).
  ///
  /// Returns true if successful.
  Future<bool> stopRecording() async {
    final bool? result = await _channel.invokeMethod<bool>('stopRecording');
    return result ?? false;
  }

  /// Cancels the recording (discards audio and closes panel).
  ///
  /// Returns true if successful.
  Future<bool> cancelRecording() async {
    final bool? result = await _channel.invokeMethod<bool>('cancelRecording');
    return result ?? false;
  }
}
