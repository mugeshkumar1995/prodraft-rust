import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../shared/utils/extensions.dart';
import '../../data/models/schedule_day.dart';

/// Header row for a shooting day: day number, date/call time/location,
/// and the rolled-up estimated total for the day.
class DayHeader extends StatelessWidget {
  final ScheduleDay day;
  final int totalMinutes;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const DayHeader({
    Key? key,
    required this.day,
    required this.totalMinutes,
    required this.onEdit,
    required this.onDelete,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final dateLabel =
        day.date != null ? DateFormat.yMMMd().format(day.date!) : 'No date set';

    return Container(
      color: Theme.of(context).colorScheme.primaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Text(
            'DAY ${day.dayNumber}',
            style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              [
                dateLabel,
                if (day.callTime != null) 'Call ${day.callTime}',
                if (day.location.isNotEmpty) day.location,
              ].join(' • '),
              style: const TextStyle(fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              (totalMinutes * 60).toHoursMinutesSeconds().substring(0, 5),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 12),
            tooltip: 'Edit day',
            onPressed: onEdit,
          ),
          IconButton(
            icon: Icon(Icons.delete_outline,
                size: 12, color: Theme.of(context).colorScheme.error),
            tooltip: 'Delete day',
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
