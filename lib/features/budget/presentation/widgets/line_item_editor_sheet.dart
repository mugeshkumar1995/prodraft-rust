import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/date_field.dart';
import '../../../../shared/widgets/find_replace_text_field.dart';
import '../../data/models/budget_line_item.dart';
import '../providers/budget_provider.dart';

/// Opens the add/edit line item dialog. Pass [item] to edit an existing
/// one.
Future<bool?> showLineItemEditorSheet(
  BuildContext context, {
  required String projectId,
  required String categoryId,
  BudgetLineItem? item,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => LineItemEditorSheet(
      projectId: projectId,
      categoryId: categoryId,
      item: item,
    ),
  );
}

class LineItemEditorSheet extends ConsumerStatefulWidget {
  final String projectId;
  final String categoryId;
  final BudgetLineItem? item;

  const LineItemEditorSheet({
    Key? key,
    required this.projectId,
    required this.categoryId,
    this.item,
  }) : super(key: key);

  @override
  ConsumerState<LineItemEditorSheet> createState() =>
      _LineItemEditorSheetState();
}

class _LineItemEditorSheetState extends ConsumerState<LineItemEditorSheet> {
  late final TextEditingController _descriptionController;
  late final TextEditingController _budgetedController;
  late final TextEditingController _actualController;
  late final TextEditingController _notesController;
  DateTime? _actualDate;
  bool _saving = false;

  bool get _isEditing => widget.item != null;

  @override
  void initState() {
    super.initState();
    _descriptionController =
        TextEditingController(text: widget.item?.description ?? '');
    _budgetedController = TextEditingController(
        text: widget.item != null ? _formatAmount(widget.item!.budgetedAmount) : '');
    _actualController = TextEditingController(
        text: widget.item != null ? _formatAmount(widget.item!.actualAmount) : '');
    _notesController = TextEditingController(text: widget.item?.notes ?? '');
    _actualDate = widget.item?.actualDate;
  }

  String _formatAmount(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';

  @override
  void dispose() {
    _descriptionController.dispose();
    _budgetedController.dispose();
    _actualController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Line Item' : 'Add Line Item'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FindReplaceTextField(
              controller: _descriptionController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _budgetedController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Budgeted'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _actualController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Actual'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DateField(
              value: _actualDate,
              label: 'Spent on (for burn-rate report)',
              onChanged: (date) => setState(() => _actualDate = date),
            ),
            const SizedBox(height: 12),
            FindReplaceTextField(
              controller: _notesController,
              decoration: const InputDecoration(labelText: 'Notes'),
              maxLines: 2,
            ),
          ],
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
    final description = _descriptionController.text.trim();
    if (description.isEmpty) return;

    setState(() => _saving = true);
    final now = DateTime.now();
    final existing = widget.item;
    final item = BudgetLineItem(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      categoryId: widget.categoryId,
      description: description,
      budgetedAmount: double.tryParse(_budgetedController.text.trim()) ?? 0,
      actualAmount: double.tryParse(_actualController.text.trim()) ?? 0,
      actualDate: _actualDate,
      notes: _notesController.text.trim(),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final repository = ref.read(budgetRepositoryProvider);
    if (existing == null) {
      await repository.createLineItem(item);
    } else {
      await repository.updateLineItem(item);
    }
    if (mounted) {
      Navigator.pop(context, true);
    }
  }
}
