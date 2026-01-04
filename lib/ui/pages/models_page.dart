import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class ModelsPage extends StatelessWidget {
  const ModelsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const Text(
          "Models",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          "Select the AI model used for transcription.",
          style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 32),
        _buildModelCard(
          title: "Parakeet 0.6B",
          subtitle: "Fast, accurate, and lightweight.",
          isSelected: true,
          tags: ["Recommended", "English Only"],
        ),
        const SizedBox(height: 16),
        _buildModelCard(
          title: "Moonshine",
          subtitle: "Alternative model for specific use cases.",
          isSelected: false,
          tags: ["Experimental"],
        ),
      ],
    );
  }

  Widget _buildModelCard({
    required String title,
    required String subtitle,
    required bool isSelected,
    List<String> tags = const [],
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isSelected ? Colors.white : const Color(0xFFF9F9F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? Colors.blue : Colors.grey.shade200,
          width: isSelected ? 2 : 1,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: Colors.blue.withOpacity(0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : [],
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isSelected ? Colors.blue : Colors.black87,
                      ),
                    ),
                    const SizedBox(width: 12),
                    ...tags.map(
                      (tag) => Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.blue.shade50
                              : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? Colors.blue.shade700
                                : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          if (isSelected)
            const Icon(
              CupertinoIcons.check_mark_circled_solid,
              color: Colors.blue,
            )
          else
            const Icon(CupertinoIcons.circle, color: Colors.grey),
        ],
      ),
    );
  }
}
