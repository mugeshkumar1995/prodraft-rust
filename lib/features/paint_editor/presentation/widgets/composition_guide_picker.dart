import 'package:flutter/material.dart';

import '../../data/models/composition_guide.dart';

/// Toolbar control for the framing overlay: which guide to show, and how
/// strongly. Guides are view-only, so nothing here affects the saved image.
class CompositionGuidePicker extends StatelessWidget {
  final CompositionGuide guide;
  final double opacity;
  final ValueChanged<CompositionGuide> onGuideChanged;
  final ValueChanged<double> onOpacityChanged;

  const CompositionGuidePicker({
    Key? key,
    required this.guide,
    required this.opacity,
    required this.onGuideChanged,
    required this.onOpacityChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final active = guide != CompositionGuide.none;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<CompositionGuide>(
          tooltip: 'Composition guides — shown while drawing, never exported',
          initialValue: guide,
          onSelected: onGuideChanged,
          itemBuilder: (context) => [
            for (final value in CompositionGuide.values)
              PopupMenuItem<CompositionGuide>(
                value: value,
                child: Row(
                  children: [
                    Icon(
                      value == guide
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 16,
                    ),
                    const SizedBox(width: 10),
                    Text(value.label),
                  ],
                ),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: active ? colorScheme.primaryContainer : Colors.transparent,
              border: Border.all(color: colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.grid_3x3,
                  size: 16,
                  color: active
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  active ? guide.label : 'Guides',
                  style: TextStyle(
                    fontSize: 12,
                    color: active
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
                const Icon(Icons.arrow_drop_down, size: 16),
              ],
            ),
          ),
        ),
        if (active) ...[
          const SizedBox(width: 8),
          Icon(Icons.opacity, size: 14, color: colorScheme.onSurfaceVariant),
          SizedBox(
            width: 90,
            child: Slider(
              value: opacity.clamp(0.1, 1.0),
              min: 0.1,
              max: 1,
              divisions: 9,
              label: '${(opacity * 100).round()}%',
              onChanged: onOpacityChanged,
            ),
          ),
        ],
      ],
    );
  }
}
