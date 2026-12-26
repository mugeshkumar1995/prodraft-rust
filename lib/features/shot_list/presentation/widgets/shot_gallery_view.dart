import 'package:flutter/material.dart';

import '../../../../config/app_theme.dart';
import '../../../schedule/data/models/schedule_enums.dart';
import '../../data/models/shot.dart';
import 'shot_reference_image.dart';

/// Card-grid view of shots, alternative to the spreadsheet-style table --
/// matches the design handoff's Gallery tab. Read-only (tap opens the same
/// editor the table row would); grouping/filtering is handled by the caller,
/// which passes in the already-filtered/grouped [shots] flattened to a
/// single list.
class ShotGalleryView extends StatelessWidget {
  final List<Shot> shots;
  final void Function(Shot shot) onTap;

  /// Resolves the linked storyboard panel image path for a shot (if any),
  /// used as a fallback when the shot has no reference image of its own.
  final String? Function(Shot shot)? linkedImagePathFor;

  const ShotGalleryView({
    Key? key,
    required this.shots,
    required this.onTap,
    this.linkedImagePathFor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.only(top: 4),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 260,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.82,
      ),
      itemCount: shots.length,
      itemBuilder: (context, index) => _ShotCard(
        shot: shots[index],
        onTap: () => onTap(shots[index]),
        linkedImagePath: linkedImagePathFor?.call(shots[index]),
      ),
    );
  }
}

class _ShotCard extends StatelessWidget {
  final Shot shot;
  final VoidCallback onTap;
  final String? linkedImagePath;

  const _ShotCard({
    required this.shot,
    required this.onTap,
    this.linkedImagePath,
  });

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ieTint = isDark ? AppColors.intExtTintDark : AppColors.intExtTintLight;
    final ieColor = isDark ? AppColors.intExtColorDark : AppColors.intExtColorLight;

    return Material(
      color: notion.card,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: notion.border),
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Builder(builder: (context) {
                        final displayImagePath =
                            (shot.referenceImageUrl != null &&
                                    shot.referenceImageUrl!.isNotEmpty)
                                ? shot.referenceImageUrl
                                : linkedImagePath;
                        return displayImagePath == null ||
                                displayImagePath.isEmpty
                            ? Container(color: notion.chip)
                            : ShotReferenceImage(
                                storedPath: displayImagePath,
                                width: double.infinity,
                                height: double.infinity,
                                borderRadius: BorderRadius.zero,
                              );
                      }),
                    ),
                    Positioned(
                      top: 9,
                      left: 9,
                      child: Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.6),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          'SC ${shot.sceneNumber} · SH ${shot.shotNumber}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(13, 12, 13, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        shot.description,
                        style: const TextStyle(
                            fontWeight: FontWeight.normal, fontSize: 12, height: 1.35),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          _chip(_cameraLabel(shot), notion.chip, notion.muted),
                          _chip(_sizeAbbrev(shot), notion.chip, notion.muted),
                          _chip('${shot.intExt.label} ${shot.dayNight.label}',
                              ieTint, ieColor),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg),
      ),
    );
  }

  String _cameraLabel(Shot shot) {
    for (final eq in shot.equipment) {
      final upper = eq.toUpperCase();
      if (upper.contains('CAM')) return eq;
    }
    return 'CAM A';
  }

  String _sizeAbbrev(Shot shot) {
    switch (shot.shotType) {
      case 'wideShot':
        return 'WS';
      case 'mediumShot':
        return 'MS';
      case 'closeUp':
        return 'CU';
      case 'extremeCloseUp':
        return 'ECU';
      case 'twoShot':
        return '2S';
      case 'overTheShoulder':
        return 'OTS';
      case 'pov':
        return 'POV';
      case 'establishing':
        return 'EST';
      case 'insert':
        return 'INS';
      default:
        return 'OTH';
    }
  }
}
