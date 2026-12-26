import 'package:flutter/material.dart';

import '../../../../shared/widgets/find_replace_text_field.dart';

/// Result of the text label dialog.
class TextLabelResult {
  final String text;
  final bool deleted;

  const TextLabelResult(this.text, {this.deleted = false});
}

/// Dialog for creating or editing a text label. Pass [initialText] when
/// editing; a Delete action is shown in that case.
Future<TextLabelResult?> showTextLabelDialog(
  BuildContext context, {
  String? initialText,
}) {
  final controller = TextEditingController(text: initialText ?? '');
  final isEditing = initialText != null;

  return showDialog<TextLabelResult>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(isEditing ? 'Edit Text' : 'Add Text'),
      content: FindReplaceTextField(
        controller: controller,
        autofocus: true,
        maxLines: 3,
        minLines: 1,
        decoration: const InputDecoration(
          hintText: 'Label text',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        if (isEditing)
          TextButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              const TextLabelResult('', deleted: true),
            ),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            dialogContext,
            TextLabelResult(controller.text.trim()),
          ),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
