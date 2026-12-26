import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/database_provider.dart';
import '../../../call_sheet/presentation/providers/call_sheet_provider.dart';
import '../../../locations/data/models/location.dart';
import '../../../locations/presentation/providers/location_provider.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../data/models/reminder.dart';
import '../../data/repository.dart';
import 'availability_conflicts_provider.dart';

/// Provider for the singleton ReminderRepository.
final reminderRepositoryProvider = Provider<ReminderRepository>((ref) {
  return ReminderRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of reminders for a project.
final remindersProvider =
    StreamProvider.family<List<Reminder>, String>((ref, projectId) {
  final repository = ref.watch(reminderRepositoryProvider);
  return repository.watchReminders(projectId);
});

enum AlertSeverity { error, warning, info }

/// One row in the Overview tab's alerts panel, computed from project data
/// (permit expiries, upcoming shoot days, booking conflicts, reminders).
class ProjectAlert {
  final AlertSeverity severity;
  final IconData icon;
  final String message;

  const ProjectAlert({
    required this.severity,
    required this.icon,
    required this.message,
  });
}

int _severityRank(AlertSeverity severity) => switch (severity) {
      AlertSeverity.error => 0,
      AlertSeverity.warning => 1,
      AlertSeverity.info => 2,
    };

/// How far ahead each alert type looks.
const _permitExpiryWindow = Duration(days: 14);
const _reminderWindow = Duration(days: 7);
const _shootDayWindow = Duration(days: 3);
const _pendingPermitShootWindow = Duration(days: 7);

/// Everything that needs the user's attention, most severe first:
/// expired/expiring permits, pending permits with an imminent shoot day at
/// that location, cast/crew booking conflicts, due or overdue reminders,
/// and shoot days coming up in the next few days.
final projectAlertsProvider =
    Provider.family<List<ProjectAlert>, String>((ref, projectId) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final dateFormat = DateFormat.yMMMd();
  final alerts = <ProjectAlert>[];

  // Location permits: expired, expiring soon, or still pending right
  // before a shoot day at that location.
  final locations =
      ref.watch(scoutedLocationsProvider(projectId)).valueOrNull ?? [];
  final days = ref.watch(scheduleDaysProvider(projectId)).valueOrNull ?? [];
  for (final location in locations) {
    if (location.permitStatus == PermitStatus.none) continue;

    final expiry = location.permitExpiresAt;
    if (expiry != null) {
      final expiryDay = DateTime(expiry.year, expiry.month, expiry.day);
      if (expiryDay.isBefore(today)) {
        alerts.add(ProjectAlert(
          severity: AlertSeverity.error,
          icon: Icons.gavel_outlined,
          message: 'Permit for "${location.name}" expired '
              '${dateFormat.format(expiry)}.',
        ));
      } else if (!expiryDay.isAfter(today.add(_permitExpiryWindow))) {
        alerts.add(ProjectAlert(
          severity: AlertSeverity.warning,
          icon: Icons.gavel_outlined,
          message: 'Permit for "${location.name}" expires '
              '${dateFormat.format(expiry)}.',
        ));
      }
    }

    if (location.permitStatus == PermitStatus.pending) {
      final locationName = location.name.trim().toLowerCase();
      for (final day in days) {
        final date = day.date;
        if (date == null || locationName.isEmpty) continue;
        final shootDay = DateTime(date.year, date.month, date.day);
        if (shootDay.isBefore(today) ||
            shootDay.isAfter(today.add(_pendingPermitShootWindow))) {
          continue;
        }
        if (day.location.trim().toLowerCase() == locationName) {
          alerts.add(ProjectAlert(
            severity: AlertSeverity.warning,
            icon: Icons.gavel_outlined,
            message: 'Permit for "${location.name}" is still pending and '
                'Day ${day.dayNumber} shoots there '
                '${dateFormat.format(date)}.',
          ));
          break;
        }
      }
    }
  }

  // Cast/crew booking conflicts.
  for (final conflict in ref.watch(availabilityConflictsProvider(projectId))) {
    alerts.add(ProjectAlert(
      severity: AlertSeverity.warning,
      icon: Icons.person_off_outlined,
      message: conflict.detail,
    ));
  }

  // Reminders due soon or overdue.
  final reminders = ref.watch(remindersProvider(projectId)).valueOrNull ?? [];
  for (final reminder in reminders) {
    final due = reminder.dueDate;
    if (reminder.done || due == null) continue;
    final dueDay = DateTime(due.year, due.month, due.day);
    if (dueDay.isBefore(today)) {
      alerts.add(ProjectAlert(
        severity: AlertSeverity.error,
        icon: Icons.notifications_active_outlined,
        message: 'Overdue: ${reminder.title} '
            '(due ${dateFormat.format(due)}).',
      ));
    } else if (!dueDay.isAfter(today.add(_reminderWindow))) {
      alerts.add(ProjectAlert(
        severity: AlertSeverity.warning,
        icon: Icons.notifications_outlined,
        message: '${reminder.title} — due ${dateFormat.format(due)}.',
      ));
    }
  }

  // Upcoming shoot days (call sheets carry the call time when one exists).
  final callSheets =
      ref.watch(callSheetsProvider(projectId)).valueOrNull ?? [];
  final callTimeByDate = <DateTime, String>{};
  for (final sheet in callSheets) {
    final date = sheet.date;
    final callTime = sheet.generalCallTime;
    if (date == null || callTime == null || callTime.isEmpty) continue;
    callTimeByDate[DateTime(date.year, date.month, date.day)] = callTime;
  }
  for (final day in days) {
    final date = day.date;
    if (date == null) continue;
    final shootDay = DateTime(date.year, date.month, date.day);
    if (shootDay.isBefore(today) ||
        shootDay.isAfter(today.add(_shootDayWindow))) {
      continue;
    }
    final callTime = day.callTime ?? callTimeByDate[shootDay];
    final when = shootDay == today
        ? 'today'
        : shootDay == today.add(const Duration(days: 1))
            ? 'tomorrow'
            : dateFormat.format(date);
    alerts.add(ProjectAlert(
      severity: AlertSeverity.info,
      icon: Icons.videocam_outlined,
      message: 'Day ${day.dayNumber} shoots $when'
          '${day.location.isNotEmpty ? ' at ${day.location}' : ''}'
          '${callTime != null && callTime.isNotEmpty ? ' — call $callTime' : ''}.',
    ));
  }

  alerts.sort(
      (a, b) => _severityRank(a.severity).compareTo(_severityRank(b.severity)));
  return alerts;
});
