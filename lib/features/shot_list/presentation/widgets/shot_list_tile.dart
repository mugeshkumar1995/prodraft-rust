import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/option_value.dart';
import '../../data/models/shot.dart';
import '../providers/option_providers.dart';
import 'shot_reference_image.dart';
import 'status_badge.dart';

/// Individual shot list tile
/// Displays a compact summary of a shot with key information
class ShotListTile extends ConsumerWidget {
  final String projectId;
  final Shot shot;
  final VoidCallback? onTap;
  final Function(ShotAction)? onAction;

  /// Image to display for this shot: the linked storyboard panel's image if
  /// one exists, otherwise the shot's own reference image.
  final String? displayImagePath;

  /// Tap handler for the thumbnail; prompts for an image source (local file
  /// vs. Storyboard) or, if a panel is already linked, view/replace options.
  final VoidCallback? onImageTap;

  const ShotListTile({
    Key? key,
    required this.projectId,
    required this.shot,
    this.onTap,
    this.onAction,
    this.displayImagePath,
    this.onImageTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shotSizeOptions = ref.watch(shotSizeOptionsProvider(projectId));
    final shotTypeOptions = ref.watch(shotTypeOptionsProvider(projectId));
    final movementOptions = ref.watch(movementOptionsProvider(projectId));
    final statusOptions = ref.watch(statusOptionsProvider(projectId));
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Shot thumbnail (linked storyboard image, falling back to the
              // shot's own reference image) with the shot number overlaid.
              _buildThumbnail(context, shot, displayImagePath, onImageTap),
              const SizedBox(width: 10),

              // Main content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: Shot type, angle, movement
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ShotTypeBadge(
                          label: shotSizeOptions.labelFor(shot.shotType),
                          colorValue: shotSizeOptions.colorFor(shot.shotType),
                          isCompact: true,
                        ),
                        CameraAngleBadge(
                          label: shotTypeOptions.labelFor(shot.cameraAngle),
                        ),
                        CameraMovementBadge(
                          label: movementOptions.labelFor(shot.cameraMovement),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Row 2: Description
                    Text(
                      shot.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),

                    // Row 3: Location and duration
                    if (shot.location.isNotEmpty || shot.estimatedDuration > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        // Wrap, not Row: on a phone the content column is
                        // only ~85dp wide, which is not enough for the
                        // location and the duration chip side by side -- the
                        // chip drops to its own line instead of overflowing.
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (shot.location.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.location_on_outlined,
                                    size: 12,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(width: 2),
                                  Flexible(
                                    child: Text(
                                      shot.location,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            if (shot.estimatedDuration > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  shot.durationDisplay,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.orange,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(width: 10),

              // Status badge (right side)
              StatusBadge(
                label: statusOptions.labelFor(shot.status),
                colorValue: statusOptions.colorFor(shot.status),
                isCompact: true,
              ),

              // More options menu
              PopupMenuButton<ShotAction>(
                onSelected: (action) {
                  onAction?.call(action);
                },
                itemBuilder: (BuildContext context) => [
                  const PopupMenuItem(
                    value: ShotAction.edit,
                    child: Text('Edit'),
                  ),
                  const PopupMenuItem(
                    value: ShotAction.duplicate,
                    child: Text('Duplicate'),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: ShotAction.delete,
                    child: Text(
                      'Delete',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ],
                icon: const Icon(Icons.more_vert, size: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _buildThumbnail(BuildContext context, Shot shot,
    String? displayImagePath, VoidCallback? onImageTap) {
  final thumbnail = Container(
    width: 56,
    height: 56,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: Colors.blue.withOpacity(0.3)),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (displayImagePath != null)
          ShotReferenceImage(
            storedPath: displayImagePath,
            width: 56,
            height: 56,
          )
        else
          Container(color: Colors.blue.withOpacity(0.1)),
        Positioned(
          left: 0,
          bottom: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 2),
            color: Colors.black.withOpacity(0.55),
            child: Text(
              '#${shot.shotNumber}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  if (onImageTap == null) return thumbnail;
  return Tooltip(
    message: displayImagePath != null
        ? 'Linked storyboard panel — tap for options'
        : 'Tap to add an image',
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onImageTap,
      child: thumbnail,
    ),
  );
}

/// Actions available on a shot tile
enum ShotAction {
  edit,
  editDetails,
  duplicate,
  delete,
}
