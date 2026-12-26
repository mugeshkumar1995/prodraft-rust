import 'package:flutter/material.dart';

/// Row/column steppers shown while the Table tool is active, controlling
/// the grid used for the next table drawn on the canvas.
class TableSettings extends StatelessWidget {
  final int rows;
  final int columns;
  final ValueChanged<int> onRowsChanged;
  final ValueChanged<int> onColumnsChanged;

  const TableSettings({
    Key? key,
    required this.rows,
    required this.columns,
    required this.onRowsChanged,
    required this.onColumnsChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Stepper(
          label: 'Rows',
          value: rows,
          onChanged: onRowsChanged,
        ),
        _Stepper(
          label: 'Columns',
          value: columns,
          onChanged: onColumnsChanged,
        ),
        Text(
          'Drag on canvas to draw the table',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  const _Stepper({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label:', style: const TextStyle(fontSize: 12)),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline, size: 12),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
          visualDensity: VisualDensity.compact,
        ),
        Text('$value', style: const TextStyle(fontWeight: FontWeight.normal)),
        IconButton(
          icon: const Icon(Icons.add_circle_outline, size: 12),
          onPressed: value < 12 ? () => onChanged(value + 1) : null,
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}
