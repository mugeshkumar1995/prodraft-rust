import 'package:flutter/material.dart';

import '../../data/models/drawable.dart';

/// Row of built-in stamp choices shown while the Stickers tool is active.
/// Selecting one arms it for the next canvas tap.
class StickerPicker extends StatelessWidget {
  final StampKind selected;
  final bool flipX;
  final ValueChanged<StampKind> onSelected;
  final ValueChanged<bool> onFlipChanged;

  const StickerPicker({
    Key? key,
    required this.selected,
    required this.flipX,
    required this.onSelected,
    required this.onFlipChanged,
  }) : super(key: key);

  static const _icons = {
    StampKind.maleCharacter: Icons.man,
    StampKind.femaleCharacter: Icons.woman,
    StampKind.childCharacter: Icons.child_care,
    StampKind.elderlyCharacter: Icons.elderly,
    StampKind.seatedCharacter: Icons.airline_seat_recline_normal,
    StampKind.walkingCharacter: Icons.directions_walk,
    StampKind.characterFromBehind: Icons.switch_account,
    StampKind.headShot: Icons.account_circle_outlined,
    StampKind.crowdGroup: Icons.groups,
    StampKind.building: Icons.apartment,
    StampKind.park: Icons.park,
    StampKind.dialogueBubble: Icons.chat_bubble_outline,
    StampKind.cameraPan: Icons.swap_horiz,
    StampKind.cameraTilt: Icons.swap_vert,
    StampKind.cameraPush: Icons.center_focus_strong,
    StampKind.cameraIcon: Icons.videocam_outlined,
    StampKind.eyeline: Icons.visibility_outlined,
    StampKind.vanishingPoint: Icons.architecture,
  };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final sceneKinds =
        StampKind.values.where((kind) => !kind.isCameraNotation);
    final cameraKinds = StampKind.values.where((kind) => kind.isCameraNotation);

    return Wrap(
      spacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final kind in sceneKinds) _button(colorScheme, kind),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: SizedBox(
            height: 22,
            child: VerticalDivider(
              width: 1,
              color: colorScheme.outlineVariant,
            ),
          ),
        ),
        for (final kind in cameraKinds) _button(colorScheme, kind),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: SizedBox(
            height: 22,
            child: VerticalDivider(
              width: 1,
              color: colorScheme.outlineVariant,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.flip),
          tooltip: flipX
              ? 'Facing left — new stamps are mirrored'
              : 'Facing right — click to mirror new stamps',
          isSelected: flipX,
          style: IconButton.styleFrom(
            backgroundColor:
                flipX ? colorScheme.primaryContainer : Colors.transparent,
            foregroundColor: flipX
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          ),
          onPressed: () => onFlipChanged(!flipX),
        ),
        const SizedBox(width: 8),
        Text(
          'Tap canvas to place · tap a placed sticker to resize, flip, delete',
          style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _button(ColorScheme colorScheme, StampKind kind) {
    return IconButton(
      icon: Icon(_icons[kind]),
      tooltip: kind.label,
      isSelected: selected == kind,
      style: IconButton.styleFrom(
        backgroundColor: selected == kind
            ? colorScheme.primaryContainer
            : Colors.transparent,
        foregroundColor: selected == kind
            ? colorScheme.onPrimaryContainer
            : colorScheme.onSurfaceVariant,
      ),
      onPressed: () => onSelected(kind),
    );
  }
}
