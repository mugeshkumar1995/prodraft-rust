import 'package:flutter/material.dart';

import '../../data/models/schedule_enums.dart';
import '../../data/models/schedule_strip.dart';

/// A single scene strip row, colored per industry convention
/// (INT/DAY white, EXT/DAY yellow, INT/NIGHT blue, EXT/NIGHT green).
class SceneStrip extends StatelessWidget {
  final ScheduleStrip strip;
  final int estimatedMinutes;
  final Widget dragHandle;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const SceneStrip({
    Key? key,
    required this.strip,
    required this.estimatedMinutes,
    required this.dragHandle,
    required this.onTap,
    required this.onDelete,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final color = stripColorFor(strip.intExt, strip.dayNight);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: Colors.black26),
        borderRadius: BorderRadius.circular(4),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              dragHandle,
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                child: Text(
                  'SC ${strip.sceneNumber}',
                  style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${strip.intExt.label} • ${strip.dayNight.label}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strip.description.isNotEmpty ? strip.description : 'No description',
                  style: const TextStyle(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${estimatedMinutes}m',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 12),
                onPressed: onDelete,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
