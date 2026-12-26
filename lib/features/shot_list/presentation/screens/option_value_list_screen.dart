import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../data/models/option_value.dart';
import '../providers/option_providers.dart';

/// Add/rename/reorder screen for one dropdown field's master list (Status,
/// Shot Size, Shot Type, or Movement).
///
/// Mirrors `TagValueListScreen`, adapted for [OptionValue]: built-in values
/// (shipped with the app) can be renamed and reordered but not deleted, so
/// every default stays available even after the user adds their own values.
class OptionValueListScreen extends ConsumerStatefulWidget {
  final String projectId;
  final OptionField field;
  final String description;

  const OptionValueListScreen({
    Key? key,
    required this.projectId,
    required this.field,
    required this.description,
  }) : super(key: key);

  @override
  ConsumerState<OptionValueListScreen> createState() =>
      _OptionValueListScreenState();
}

class _OptionValueListScreenState extends ConsumerState<OptionValueListScreen> {
  final _addController = TextEditingController();

  @override
  void dispose() {
    _addController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valuesAsync = ref.watch(
        optionValuesProvider((projectId: widget.projectId, field: widget.field)));
    final notion = context.notion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
          child: Text(
            widget.description,
            style: TextStyle(color: notion.muted, fontSize: 12, height: 1.4),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 18),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _addController,
                  onSubmitted: (_) => _add(),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Add a value…',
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
            data: (values) => Container(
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: notion.border)),
                    ),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: Icon(Icons.drag_handle,
                              size: 12, color: notion.faint),
                        ),
                        const SizedBox(width: 12),
                        if (value.colorValue != null) ...[
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: Color(value.colorValue!),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: Text(value.label,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w500)),
                        ),
                        if (value.isBuiltIn)
                          Tooltip(
                            message: 'Built-in default -- can be renamed but '
                                'not removed',
                            child: Icon(Icons.lock_outline,
                                size: 12, color: notion.faint),
                          ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 12),
                          tooltip: 'Rename',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _rename(value),
                        ),
                        if (!value.isBuiltIn)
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
    final label = _addController.text.trim();
    if (label.isEmpty) return;
    await ref
        .read(optionRepositoryProvider)
        .createValue(widget.projectId, widget.field, label);
    _addController.clear();
  }

  Future<void> _reorder(
      List<OptionValue> values, int oldIndex, int newIndex) async {
    final reordered = [...values];
    if (newIndex > oldIndex) newIndex -= 1;
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    await ref
        .read(optionRepositoryProvider)
        .reorderValues(widget.projectId, widget.field, reordered);
  }

  Future<void> _rename(OptionValue value) async {
    final controller = TextEditingController(text: value.label);
    final newLabel = await showDialog<String>(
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
    if (newLabel != null && newLabel.isNotEmpty && newLabel != value.label) {
      await ref.read(optionRepositoryProvider).renameValue(value, newLabel);
    }
  }

  Future<void> _delete(OptionValue value) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete value?'),
        content: Text(
          'Delete "${value.label}"? Shots that already use it will keep '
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
      await ref.read(optionRepositoryProvider).deleteValue(value);
    }
  }
}
