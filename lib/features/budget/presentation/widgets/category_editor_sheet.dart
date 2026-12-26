import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../data/models/budget_category.dart';
import '../providers/budget_provider.dart';

/// Opens the add/edit category dialog. Pass [category] to edit an existing
/// one.
Future<bool?> showCategoryEditorSheet(
  BuildContext context, {
  required String projectId,
  BudgetCategory? category,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => CategoryEditorSheet(
      projectId: projectId,
      category: category,
    ),
  );
}

class CategoryEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final BudgetCategory? category;

  const CategoryEditorSheet({
    Key? key,
    required this.projectId,
    this.category,
  }) : super(key: key);

  @override
  ConsumerState<CategoryEditorSheet> createState() =>
      _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends ConsumerState<CategoryEditorSheet> {
  late final TextEditingController _nameController;
  bool _saving = false;

  bool get _isEditing => widget.category != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.category?.name ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Category' : 'Add Category'),
      content: SizedBox(
        width: 380,
        child: FindReplaceTextField(
          controller: _nameController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Category name',
            hintText: 'Camera, Locations, Cast...',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.category;
    final category = BudgetCategory(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      name: name,
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(budgetRepositoryProvider);
    if (existing == null) {
      await repository.createCategory(category);
    } else {
      await repository.updateCategory(category);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
