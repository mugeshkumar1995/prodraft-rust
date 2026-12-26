import 'package:flutter/material.dart';

import '../../data/models/tag_value.dart';

/// A checkbox multi-select field backed by a live list of [TagValue]s.
///
/// Displayed as a tappable field showing the selected names comma-joined
/// (matching the shot list's existing `castDisplay`/`gearDisplay`
/// compact-text convention); tapping opens a checkbox picker dialog.
class TagMultiSelectField extends StatelessWidget {
  final String label;
  final List<TagValue> options;
  final List<String> selectedNames;
  final ValueChanged<List<String>> onChanged;

  /// When true, renders as a compact borderless field for use inside a
  /// spreadsheet-style table cell instead of a form.
  final bool dense;

  const TagMultiSelectField({
    Key? key,
    required this.label,
    required this.options,
    required this.selectedNames,
    required this.onChanged,
    this.dense = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final displayText = selectedNames.isEmpty ? '' : selectedNames.join(', ');

    return InkWell(
      onTap: () => _openPicker(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: dense ? null : label,
          hintText: dense ? label : null,
          isDense: true,
          border: const OutlineInputBorder(),
          contentPadding: dense
              ? const EdgeInsets.symmetric(horizontal: 6, vertical: 6)
              : null,
          suffixIcon: dense ? null : const Icon(Icons.arrow_drop_down),
        ),
        child: Text(
          displayText,
          maxLines: dense ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: dense ? const TextStyle(fontSize: 12) : null,
        ),
      ),
    );
  }

  Future<void> _openPicker(BuildContext context) async {
    final selected = {...selectedNames};
    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Select $label'),
          content: SizedBox(
            width: 360,
            child: options.isEmpty
                ? const Text(
                    'No entries yet. Add some from this project\'s Lists tab.')
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: options.map((option) {
                        return CheckboxListTile(
                          dense: true,
                          value: selected.contains(option.name),
                          title: Text(option.name),
                          onChanged: (checked) {
                            setDialogState(() {
                              if (checked ?? false) {
                                selected.add(option.name);
                              } else {
                                selected.remove(option.name);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, selected.toList()),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    if (result != null) onChanged(result);
  }
}
