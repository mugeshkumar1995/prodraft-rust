import 'package:flutter/material.dart';

/// Result of the stamp editor dialog.
class StampEditorResult {
  final double width;
  final bool deleted;

  /// Null when the dialog had no flip control (images can't be mirrored).
  final bool? flipX;

  const StampEditorResult(this.width, {this.deleted = false, this.flipX});
}

/// Dialog for resizing, mirroring, or deleting an already-placed
/// sticker/image. Pass [initialFlipX] to show the flip control — omit it
/// for images, which have no mirror support.
Future<StampEditorResult?> showStampEditorSheet(
  BuildContext context, {
  required double initialWidth,
  bool? initialFlipX,
  String title = 'Sticker',
}) {
  return showDialog<StampEditorResult>(
    context: context,
    builder: (dialogContext) => _StampEditorDialog(
      initialWidth: initialWidth,
      initialFlipX: initialFlipX,
      title: title,
    ),
  );
}

class _StampEditorDialog extends StatefulWidget {
  final double initialWidth;
  final bool? initialFlipX;
  final String title;

  const _StampEditorDialog({
    required this.initialWidth,
    required this.initialFlipX,
    required this.title,
  });

  @override
  State<_StampEditorDialog> createState() => _StampEditorDialogState();
}

class _StampEditorDialogState extends State<_StampEditorDialog> {
  late double _width;
  late double _minWidth;
  late double _maxWidth;
  late bool _flipX;

  @override
  void initState() {
    super.initState();
    _width = widget.initialWidth;
    _minWidth = _width < 30 ? _width : 30;
    _maxWidth = _width > 400 ? _width * 2 : 400;
    _flipX = widget.initialFlipX ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Size'),
          Slider(
            value: _width.clamp(_minWidth, _maxWidth),
            min: _minWidth,
            max: _maxWidth,
            label: _width.round().toString(),
            onChanged: (value) => setState(() => _width = value),
          ),
          if (widget.initialFlipX != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _flipX,
              title: const Text('Flip horizontally'),
              subtitle: const Text('Mirrors which way it faces'),
              secondary: const Icon(Icons.flip, size: 20),
              onChanged: (value) => setState(() => _flipX = value),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            const StampEditorResult(0, deleted: true),
          ),
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: const Text('Delete'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            StampEditorResult(
              _width,
              flipX: widget.initialFlipX == null ? null : _flipX,
            ),
          ),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
