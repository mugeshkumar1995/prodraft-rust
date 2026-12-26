import 'package:flutter/material.dart';

/// A bordered, PDF-style grid used for the call sheet's Scenes/Cast/Crew
/// tables: a header row of column labels, one row per data record (each
/// tappable to edit, with a trailing delete button), and an "Add" button.
class CallSheetTableSection extends StatelessWidget {
  final String title;
  final List<String> columnLabels;
  final List<int> columnFlex;
  final int rowCount;
  final List<String> Function(int index) cellsForRow;
  final void Function(int index) onEditRow;
  final void Function(int index) onDeleteRow;
  final VoidCallback onAddRow;
  final String addLabel;

  const CallSheetTableSection({
    Key? key,
    required this.title,
    required this.columnLabels,
    required this.columnFlex,
    required this.rowCount,
    required this.cellsForRow,
    required this.onEditRow,
    required this.onDeleteRow,
    required this.onAddRow,
    required this.addLabel,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final borderColor = Theme.of(context).dividerColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12)),
            TextButton.icon(
              onPressed: onAddRow,
              icon: const Icon(Icons.add, size: 12),
              label: Text(addLabel),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(border: Border.all(color: borderColor)),
          child: Column(
            children: [
              Container(
                color: Theme.of(context).colorScheme.surfaceVariant,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    for (var i = 0; i < columnLabels.length; i++)
                      Expanded(
                        flex: columnFlex[i],
                        child: Text(
                          columnLabels[i],
                          style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
                        ),
                      ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
              if (rowCount == 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No rows yet',
                    style: TextStyle(color: Theme.of(context).hintColor),
                  ),
                )
              else
                for (var row = 0; row < rowCount; row++)
                  InkWell(
                    onTap: () => onEditRow(row),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: borderColor)),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Row(
                        children: [
                          for (final (i, cell) in cellsForRow(row).indexed)
                            Expanded(
                              flex: columnFlex[i],
                              child: Text(cell, style: const TextStyle(fontSize: 12)),
                            ),
                          SizedBox(
                            width: 40,
                            child: IconButton(
                              icon: const Icon(Icons.close, size: 12),
                              tooltip: 'Delete',
                              onPressed: () => onDeleteRow(row),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
