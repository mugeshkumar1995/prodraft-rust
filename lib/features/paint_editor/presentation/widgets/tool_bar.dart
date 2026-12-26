import 'package:flutter/material.dart';

import '../../data/models/drawable.dart';

/// Tool selection row for the paint editor.
class PaintToolBar extends StatelessWidget {
  final PaintTool activeTool;
  final ValueChanged<PaintTool> onToolSelected;

  const PaintToolBar({
    Key? key,
    required this.activeTool,
    required this.onToolSelected,
  }) : super(key: key);

  static const _tools = [
    (PaintTool.brush, Icons.brush, 'Brush (B)'),
    (PaintTool.eraser, Icons.cleaning_services_outlined, 'Eraser (E)'),
    (PaintTool.line, Icons.horizontal_rule, 'Line (L)'),
    (PaintTool.arrow, Icons.north_east, 'Arrow (A)'),
    (PaintTool.rectangle, Icons.crop_square, 'Rectangle (R)'),
    (PaintTool.ellipse, Icons.circle_outlined, 'Ellipse (O)'),
    (PaintTool.sticker, Icons.emoji_people, 'Stickers (S)'),
    (PaintTool.table, Icons.grid_on, 'Table (G)'),
    (PaintTool.text, Icons.text_fields, 'Text (T)'),
    (PaintTool.image, Icons.image_outlined, 'Move/Resize Image (I)'),
    (PaintTool.crop, Icons.crop, 'Crop (C)'),
    (PaintTool.pan, Icons.pan_tool_alt_outlined, 'Pan / Zoom (P)'),
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 2,
      children: [
        for (final (tool, icon, tooltip) in _tools)
          IconButton(
            icon: Icon(icon),
            tooltip: tooltip,
            isSelected: activeTool == tool,
            style: IconButton.styleFrom(
              backgroundColor: activeTool == tool
                  ? colorScheme.primaryContainer
                  : Colors.transparent,
              foregroundColor: activeTool == tool
                  ? colorScheme.onPrimaryContainer
                  : colorScheme.onSurfaceVariant,
            ),
            onPressed: () => onToolSelected(tool),
          ),
      ],
    );
  }
}
