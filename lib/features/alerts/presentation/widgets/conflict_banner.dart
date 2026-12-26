import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/availability_conflicts_provider.dart';

const _warningColor = Color(0xFFC77D1E);

/// Amber banner listing cast/crew booking conflicts (unavailable or
/// double-booked), shown at the top of the Schedule and Call Sheet tabs.
/// Renders nothing when there are no conflicts.
class ConflictBanner extends ConsumerStatefulWidget {
  final String projectId;

  const ConflictBanner({Key? key, required this.projectId}) : super(key: key);

  @override
  ConsumerState<ConflictBanner> createState() => _ConflictBannerState();
}

class _ConflictBannerState extends ConsumerState<ConflictBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final conflicts =
        ref.watch(availabilityConflictsProvider(widget.projectId));
    if (conflicts.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      decoration: BoxDecoration(
        color: _warningColor.withOpacity(0.09),
        border: Border.all(color: _warningColor.withOpacity(0.45)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_outlined,
                      size: 12, color: _warningColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${conflicts.length} booking '
                      'conflict${conflicts.length == 1 ? '' : 's'} — cast or '
                      'crew unavailable or double-booked',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.normal,
                        color: _warningColor,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 12,
                    color: _warningColor,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(37, 0, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final conflict in conflicts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        conflict.detail,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.color
                              ?.withOpacity(0.85),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
