import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../data/models/tag_category.dart';
import '../../data/models/tag_value.dart';
import '../providers/tag_providers.dart';

/// Generic add/rename/delete/reorder screen for one category's master list.
///
/// Reused for Cast, Location, and every custom category -- whatever is
/// added here shows up immediately in the shot list's dropdown for this
/// category, since both read the same live [tagValuesProvider].
class TagValueListScreen extends ConsumerStatefulWidget {
  final TagCategory category;

  const TagValueListScreen({Key? key, required this.category}) : super(key: key);

  @override
  ConsumerState<TagValueListScreen> createState() => _TagValueListScreenState();
}

class _TagValueListScreenState extends ConsumerState<TagValueListScreen> {
  final _addController = TextEditingController();

  @override
  void dispose() {
    _addController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valuesAsync = ref.watch(tagValuesProvider(widget.category.id));
    final notion = context.notion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 18),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _addController,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Add ${widget.category.name.toLowerCase()}…',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add, size: 12),
                label: const Text('Add'),
              ),
            ],
          ),
        ),
        Expanded(
          child: valuesAsync.when(
            data: (values) => values.isEmpty
                ? Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.all(34),
                    decoration: BoxDecoration(
                      border: Border.all(color: notion.bstrong, style: BorderStyle.solid),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Center(
                      child: Text('No entries yet.',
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
                    child: ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      itemCount: values.length,
                      onReorder: (oldIndex, newIndex) =>
                          _reorder(values, oldIndex, newIndex),
                      itemBuilder: (context, index) {
                        final value = values[index];
                        return Container(
                          key: ValueKey(value.id),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 15, vertical: 10),
                          decoration: BoxDecoration(
                            border: Border(
                                bottom: BorderSide(color: notion.border)),
                          ),
                          child: Row(
                            children: [
                              ReorderableDragStartListener(
                                index: index,
                                child: Icon(Icons.drag_handle,
                                    size: 12, color: notion.faint),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(value.name,
                                    style: const TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w500)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 12),
                                tooltip: 'Rename',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _rename(value),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 12),
                                tooltip: 'Delete',
                                visualDensity: VisualDensity.compact,
                                color: Colors.red,
                                onPressed: () => _delete(value),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Error: $error')),
          ),
        ),
      ],
    );
  }

  Future<void> _add() async {
    final name = _addController.text.trim();
    if (name.isEmpty) return;
    await ref.read(tagRepositoryProvider).createValue(
          widget.category.id,
          widget.category.projectId,
          name,
        );
    _addController.clear();
  }

  Future<void> _reorder(
      List<TagValue> values, int oldIndex, int newIndex) async {
    final reordered = [...values];
    if (newIndex > oldIndex) newIndex -= 1;
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    await ref.read(tagRepositoryProvider).reorderValues(
          widget.category.id,
          reordered,
        );
  }

  Future<void> _rename(TagValue value) async {
    final controller = TextEditingController(text: value.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty && newName != value.name) {
      await ref.read(tagRepositoryProvider).renameValue(value, newName);
    }
  }

  Future<void> _delete(TagValue value) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete entry?'),
        content: Text(
          'Delete "${value.name}"? Shots that already use it will keep '
          'showing it, but it will no longer be selectable.',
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
      await ref.read(tagRepositoryProvider).deleteValue(value);
    }
  }
}
