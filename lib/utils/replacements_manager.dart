import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whisper_local/models/replacement.dart';

class ReplacementsManager {
  static final ReplacementsManager _instance = ReplacementsManager._internal();
  factory ReplacementsManager() => _instance;
  ReplacementsManager._internal();

  static const String _storageKey = 'text_replacements';
  static const MethodChannel _platform = MethodChannel('macos_floating_panel');

  List<Replacement> _replacements = [];

  List<Replacement> get replacements => List.unmodifiable(_replacements);

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final String? jsonString = prefs.getString(_storageKey);

    if (jsonString != null) {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      _replacements = jsonList.map((j) => Replacement.fromJson(j)).toList();
    } else {
      // Add some defaults for demo if empty
      _replacements = [
        Replacement(id: '1', original: 'omw', replacement: 'On my way'),
      ];
      await _save();
    }

    // Sync to native on startup
    await syncToNative();
  }

  Future<void> add(Replacement item) async {
    _replacements.add(item);
    await _save();
    await syncToNative();
  }

  Future<void> remove(String id) async {
    _replacements.removeWhere((item) => item.id == id);
    await _save();
    await syncToNative();
  }

  Future<void> update(Replacement updatedItem) async {
    final index = _replacements.indexWhere((item) => item.id == updatedItem.id);
    if (index != -1) {
      _replacements[index] = updatedItem;
      await _save();
      await syncToNative();
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final String jsonString = jsonEncode(
      _replacements.map((e) => e.toJson()).toList(),
    );
    await prefs.setString(_storageKey, jsonString);
  }

  Future<void> syncToNative() async {
    try {
      final List<Map<String, String>> nativeData = _replacements
          .map((r) => {'original': r.original, 'replacement': r.replacement})
          .toList();

      await _platform.invokeMethod('setReplacements', {
        'replacements': nativeData,
      });
    } catch (e) {
      print("Failed to sync replacements to native: $e");
    }
  }
}
