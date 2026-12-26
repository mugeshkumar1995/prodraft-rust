import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/option_value.dart';
import '../providers/option_providers.dart';

/// A key that can never collide with a real [OptionValue.key] (those are
/// uuids or built-in enum names), used as every Status/Shot Size/Shot
/// Type/Movement dropdown's "add new" sentinel value.
const addOptionSentinel = '__add_option__';

/// Prompts for a label and creates a new custom [OptionValue] for [field],
/// or returns null if the user cancels. Shared by every dropdown that lets
/// the user extend Status/Shot Size/Shot Type/Movement with their own
/// values (see the Lists & Settings tab, which manages the same values).
Future<OptionValue?> promptAddOption(
  BuildContext context,
  WidgetRef ref,
  OptionField field,
  String projectId,
) async {
  final controller = TextEditingController();
  final label = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Add value'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Label'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: const Text('Add'),
        ),
      ],
    ),
  );
  if (label == null || label.isEmpty) return null;
  return ref.read(optionRepositoryProvider).createValue(projectId, field, label);
}
