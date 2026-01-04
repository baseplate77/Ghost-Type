import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:whisper_local/models/replacement.dart';
import 'package:whisper_local/utils/replacements_manager.dart';

class ReplacementsPage extends StatefulWidget {
  const ReplacementsPage({super.key});

  @override
  State<ReplacementsPage> createState() => _ReplacementsPageState();
}

class _ReplacementsPageState extends State<ReplacementsPage> {
  final _manager = ReplacementsManager();

  @override
  void initState() {
    super.initState();
    // Refresh to ensure we have latest data (init called in main, but safe to just read list)
    setState(() {});
  }

  void _showAddDialog() {
    final originalController = TextEditingController();
    final replacementController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("New Replacement"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Replace this:",
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: originalController,
              decoration: const InputDecoration(
                hintText: "Original",
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "With this:",
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: replacementController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: "Replacement",
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              if (originalController.text.trim().isNotEmpty &&
                  replacementController.text.isNotEmpty) {
                final newItem = Replacement(
                  id: DateTime.now().millisecondsSinceEpoch
                      .toString(), // Simple ID
                  original: originalController.text.trim(),
                  replacement: replacementController.text,
                );
                await _manager.add(newItem);
                setState(() {}); // Refresh list
                if (context.mounted) Navigator.pop(context);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
            ),
            child: const Text("Create"),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteItem(String id) async {
    await _manager.remove(id);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final replacements = _manager.replacements;

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Text Replacements",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Correct spelling, inject links, expand acronyms and create useful macros and snippets.",
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              ElevatedButton.icon(
                onPressed: _showAddDialog,
                icon: const Icon(CupertinoIcons.add, size: 16),
                label: const Text("Create"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          const Text(
            "REPLACEMENTS", // Changed from EXAMPLES
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF9F9F9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: replacements.isEmpty
                  ? const Center(
                      child: Text(
                        "No replacements yet",
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      itemCount: replacements.length,
                      itemBuilder: (context, index) {
                        return _buildReplacementItem(replacements[index]);
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplacementItem(Replacement item) {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              item.original,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: Text(
              item.replacement,
              style: const TextStyle(fontSize: 14, color: Colors.blue),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(
              CupertinoIcons.trash,
              size: 16,
              color: Colors.grey,
            ),
            onPressed: () => _deleteItem(item.id),
          ),
        ],
      ),
    );
  }
}
