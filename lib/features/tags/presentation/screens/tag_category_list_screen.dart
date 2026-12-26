import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../shot_list/presentation/providers/shot_column_settings_provider.dart';
import '../../data/models/tag_category.dart';
import '../providers/tag_providers.dart';
import 'tag_value_list_screen.dart';

/// "Custom Categories" screen: lets the user define their own extra
/// categories (e.g. Props, Wardrobe) beyond the built-in Cast and Location.
///
/// Each category created here immediately appears as a new, hideable
/// multi-select column in the shot list.
class TagCategoryListScreen extends ConsumerWidget {
  final String projectId;

  const TagCategoryListScreen({Key? key, required this.projectId})
      : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(customTagCategoriesProvider(projectId));
    final notion = context.notion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Your own tags for grouping and filtering shots. Each one '
                  'becomes a multi-select column in the shot list.',
                  style: TextStyle(color: notion.muted, fontSize: 12, height: 1.4),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => _addCategory(context, ref),
                icon: const Icon(Icons.add, size: 12),
                label: const Text('Add Category'),
              ),
            ],
          ),
        ),
        Expanded(
          child: categories.isEmpty
              ? Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.all(34),
                  decoration: BoxDecoration(
                    border: Border.all(color: notion.bstrong),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Center(
                    child: Text('No custom categories yet.',
                        style: TextStyle(color: notion.faint, fontSize: 12)),
                  ),
                )
              : Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    border: Border.all(color: notion.border),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListView.builder(
                    itemCount: categories.length,
                    itemBuilder: (context, index) {
                      final category = categories[index];
                      return InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => Scaffold(
                              appBar: AppBar(title: Text(category.name)),
                              body: TagValueListScreen(category: category),
                            ),
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 15, vertical: 12),
                          decoration: BoxDecoration(
                            border: Border(
                                bottom: BorderSide(color: notion.border)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.label_outline,
                                  size: 12, color: notion.muted),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(category.name,
                                    style: const TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w500)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 12),
                                tooltip: 'Delete category',
                                visualDensity: VisualDensity.compact,
                                color: Colors.red,
                                onPressed: () =>
                                    _deleteCategory(context, ref, category),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _addCategory(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New Category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Category name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;

    final category =
        await ref.read(tagRepositoryProvider).createCustomCategory(projectId, name);
    ref
        .read(shotColumnSettingsProvider.notifier)
        .setCustomCategoryVisible(category.id, true);
  }

  Future<void> _deleteCategory(
      BuildContext context, WidgetRef ref, TagCategory category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete category?'),
        content: Text(
          'Delete "${category.name}" and all its values? This removes its '
          'column from the shot list. Shots keep whatever values they '
          'already had, but those values will no longer be shown or editable.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(tagRepositoryProvider).deleteCategory(category);
      ref
          .read(shotColumnSettingsProvider.notifier)
          .setCustomCategoryVisible(category.id, false);
    }
  }
}
