import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../config/app_theme.dart';
import '../../data/models/reminder.dart';
import '../providers/alerts_provider.dart';
import 'reminder_editor_sheet.dart';

const _errorColor = Color(0xFFE0524A);
const _warningColor = Color(0xFFC77D1E);
const _infoColor = Color(0xFF2F8FE6);

Color _severityColor(AlertSeverity severity) => switch (severity) {
      AlertSeverity.error => _errorColor,
      AlertSeverity.warning => _warningColor,
      AlertSeverity.info => _infoColor,
    };

/// "Alerts & Reminders" section of the Overview tab: computed alerts
/// (permit expiries, booking conflicts, imminent shoot days, due
/// reminders) plus the project's reminder list with add/complete/delete.
class AlertsCard extends ConsumerWidget {
  final String projectId;

  const AlertsCard({Key? key, required this.projectId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final alerts = ref.watch(projectAlertsProvider(projectId));
    final reminders =
        ref.watch(remindersProvider(projectId)).valueOrNull ?? [];
    final openReminders = reminders.where((r) => !r.done).toList();
    final doneReminders = reminders.where((r) => r.done).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Alerts & Reminders',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
                letterSpacing: -0.1,
              ),
            ),
            if (alerts.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _severityColor(alerts.first.severity).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '${alerts.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                    color: _severityColor(alerts.first.severity),
                  ),
                ),
              ),
            ],
            const Spacer(),
            TextButton.icon(
              onPressed: () =>
                  showReminderEditorSheet(context, projectId: projectId),
              icon: const Icon(Icons.add_alert_outlined, size: 12),
              label: const Text('Add Reminder'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: notion.border),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            children: [
              if (alerts.isEmpty && reminders.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline,
                          size: 12, color: notion.faint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Nothing needs attention — permits, bookings, and '
                          'reminders are all clear.',
                          style:
                              TextStyle(fontSize: 12, color: notion.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              for (var i = 0; i < alerts.length; i++)
                _AlertRow(
                  alert: alerts[i],
                  notion: notion,
                  showDivider: i > 0,
                ),
              for (var i = 0; i < openReminders.length; i++)
                _ReminderRow(
                  projectId: projectId,
                  reminder: openReminders[i],
                  notion: notion,
                  showDivider: alerts.isNotEmpty || i > 0,
                ),
              for (var i = 0; i < doneReminders.length; i++)
                _ReminderRow(
                  projectId: projectId,
                  reminder: doneReminders[i],
                  notion: notion,
                  showDivider:
                      alerts.isNotEmpty || openReminders.isNotEmpty || i > 0,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AlertRow extends StatelessWidget {
  final ProjectAlert alert;
  final NotionColors notion;
  final bool showDivider;

  const _AlertRow({
    required this.alert,
    required this.notion,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context) {
    final color = _severityColor(alert.severity);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        border: showDivider
            ? Border(top: BorderSide(color: notion.border))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(alert.icon, size: 12, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              alert.message,
              style: const TextStyle(fontSize: 12, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReminderRow extends ConsumerWidget {
  final String projectId;
  final Reminder reminder;
  final NotionColors notion;
  final bool showDivider;

  const _ReminderRow({
    required this.projectId,
    required this.reminder,
    required this.notion,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.read(reminderRepositoryProvider);
    return InkWell(
      onTap: () => showReminderEditorSheet(
        context,
        projectId: projectId,
        reminder: reminder,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          border: showDivider
              ? Border(top: BorderSide(color: notion.border))
              : null,
        ),
        child: Row(
          children: [
            Checkbox(
              value: reminder.done,
              visualDensity: VisualDensity.compact,
              onChanged: (value) => repository.updateReminder(
                reminder.copyWith(done: value ?? false),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reminder.title,
                    style: TextStyle(
                      fontSize: 12,
                      decoration:
                          reminder.done ? TextDecoration.lineThrough : null,
                      color: reminder.done ? notion.faint : null,
                    ),
                  ),
                  if (reminder.dueDate != null)
                    Text(
                      'Due ${DateFormat.yMMMd().format(reminder.dueDate!)}',
                      style: TextStyle(fontSize: 12, color: notion.faint),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 12),
              tooltip: 'Delete reminder',
              onPressed: () =>
                  repository.deleteReminder(projectId, reminder.id),
            ),
          ],
        ),
      ),
    );
  }
}
