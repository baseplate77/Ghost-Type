import 'package:flutter/material.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:whisper_local/ui/layout/sidebar.dart';
import 'package:whisper_local/ui/pages/configuration_page.dart';
import 'package:whisper_local/ui/pages/models_page.dart';
import 'package:whisper_local/ui/pages/replacements_page.dart';
import 'package:whisper_local/ui/pages/vocabulary_page.dart';

class MainLayout extends StatefulWidget {
  final HotKey? currentHotkey;
  final ValueChanged<HotKey> onHotkeyChanged;
  final HotKey? cancelHotkey;
  final ValueChanged<HotKey> onCancelHotkeyChanged;

  const MainLayout({
    super.key,
    this.currentHotkey,
    required this.onHotkeyChanged,
    this.cancelHotkey,
    required this.onCancelHotkeyChanged,
  });

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> {
  SidebarItem _selectedItem = SidebarItem.configuration;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          Sidebar(
            selectedItem: _selectedItem,
            onItemSelected: (item) {
              setState(() {
                _selectedItem = item;
              });
            },
          ),
          Expanded(
            child: Container(
              color: const Color(0xFFF3F2ED), // Match background
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(20),
                  bottomLeft: Radius.circular(20),
                ),
                child: Container(color: Colors.white, child: _buildContent()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    switch (_selectedItem) {
      case SidebarItem.aiModels:
        return const ModelsPage();
      case SidebarItem.configuration:
        return ConfigurationPage(
          currentHotkey: widget.currentHotkey,
          onHotkeyChanged: widget.onHotkeyChanged,
          cancelHotkey: widget.cancelHotkey,
          onCancelHotkeyChanged: widget.onCancelHotkeyChanged,
        );
      case SidebarItem.replacements:
        return const ReplacementsPage();
      case SidebarItem.vocabulary:
        return const VocabularyPage();
      default:
        return Center(
          child: Text("Page ${_selectedItem.name} not implemented yet"),
        );
    }
  }
}
