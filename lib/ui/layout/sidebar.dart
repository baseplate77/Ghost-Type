import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

enum SidebarItem {
  modes,
  aiModels,
  replacements,
  vocabulary,
  configuration,
  sound,
  history,
  license,
  about,
}

class Sidebar extends StatelessWidget {
  final SidebarItem selectedItem;
  final ValueChanged<SidebarItem> onItemSelected;

  const Sidebar({
    super.key,
    required this.selectedItem,
    required this.onItemSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 250,
      color: const Color(0xFFF3F2ED), // Light beige background like in image
      child: Column(
        children: [
          const SizedBox(height: 40), // Top padding for window controls
          _buildNavItem(
            icon: CupertinoIcons.sparkles,
            label: "Modes",
            item: SidebarItem.modes,
          ),
          _buildNavItem(
            icon: CupertinoIcons.cube_box,
            label: "Models",
            item: SidebarItem.aiModels,
          ),

          _buildNavItem(
            icon: CupertinoIcons.text_cursor,
            label: "Replacements",
            item: SidebarItem.replacements,
          ),
          _buildNavItem(
            icon: CupertinoIcons.book_fill,
            label: "Vocabulary",
            item: SidebarItem.vocabulary,
          ),
          const SizedBox(height: 16),
          _buildNavItem(
            icon: CupertinoIcons.settings,
            label: "Configuration",
            item: SidebarItem.configuration,
          ),
          _buildNavItem(
            icon: CupertinoIcons.speaker_2_fill,
            label: "Sound",
            item: SidebarItem.sound,
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required SidebarItem item,
    bool hasExternalLink = false,
  }) {
    final isSelected = selectedItem == item;
    return GestureDetector(
      onTap: () => onItemSelected(item),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? Colors.white : Colors.black54,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.black87,
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (hasExternalLink)
              Icon(
                CupertinoIcons.arrow_up_right,
                size: 14,
                color: isSelected ? Colors.white : Colors.black54,
              ),
          ],
        ),
      ),
    );
  }
}
