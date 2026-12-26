import 'package:flutter/material.dart';

import '../../../shot_list/presentation/widgets/shot_reference_image.dart';
import '../../data/models/storyboard_panel.dart';

/// A single storyboard panel row: thumbnail, panel number, shot link,
/// description, and a drag handle supplied by the parent list.
class PanelCard extends StatelessWidget {
  final StoryboardPanel panel;
  final int panelNumber;
  final String? shotLabel;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final Widget dragHandle;

  const PanelCard({
    Key? key,
    required this.panel,
    required this.panelNumber,
    this.shotLabel,
    required this.onTap,
    required this.onDelete,
    required this.dragHandle,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              dragHandle,
              const SizedBox(width: 8),
              ShotReferenceImage(
                storedPath: panel.imagePath,
                width: 120,
                height: 68,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Panel $panelNumber',
                          style: const TextStyle(
                            fontWeight: FontWeight.normal,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (shotLabel != null)
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                shotLabel!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      panel.description.isNotEmpty
                          ? panel.description
                          : 'No description',
                      style: TextStyle(
                        fontSize: 12,
                        color: panel.description.isNotEmpty
                            ? Colors.grey[700]
                            : Colors.grey,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (panel.cameraDirection.isNotEmpty)
                      _AnnotationLine(
                        icon: Icons.videocam_outlined,
                        text: panel.cameraDirection,
                      ),
                    if (panel.voiceover.isNotEmpty)
                      _AnnotationLine(
                        icon: Icons.record_voice_over_outlined,
                        text: panel.voiceover,
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.delete_outline,
                    size: 12, color: Theme.of(context).colorScheme.error),
                tooltip: 'Delete panel',
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A single icon + one-line annotation (camera direction or voiceover).
class _AnnotationLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _AnnotationLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 12, color: Colors.grey[600]),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
