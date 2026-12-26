import 'package:flutter/material.dart';

/// Preset palette used by the paint editor.
const paintPalette = <Color>[
  Color(0xFFF44336), // red
  Color(0xFFFF9800), // orange
  Color(0xFFFFEB3B), // yellow
  Color(0xFF4CAF50), // green
  Color(0xFF2196F3), // blue
  Color(0xFF9C27B0), // purple
  Color(0xFF000000), // black
  Color(0xFFFFFFFF), // white
];

/// Color swatch row + stroke width slider for the paint editor toolbar.
class ColorStrokePicker extends StatelessWidget {
  final Color color;
  final double strokeWidth;
  final ValueChanged<Color> onColorChanged;
  final ValueChanged<double> onStrokeWidthChanged;

  const ColorStrokePicker({
    Key? key,
    required this.color,
    required this.strokeWidth,
    required this.onColorChanged,
    required this.onStrokeWidthChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final swatch in paintPalette)
          InkWell(
            onTap: () => onColorChanged(swatch),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: swatch,
                shape: BoxShape.circle,
                border: Border.all(
                  color: swatch == color
                      ? Theme.of(context).colorScheme.primary
                      : Colors.grey,
                  width: swatch == color ? 3 : 1,
                ),
              ),
            ),
          ),
        SizedBox(
          width: 140,
          child: Slider(
            value: strokeWidth,
            min: 1,
            max: 24,
            divisions: 23,
            label: strokeWidth.round().toString(),
            onChanged: onStrokeWidthChanged,
          ),
        ),
      ],
    );
  }
}
