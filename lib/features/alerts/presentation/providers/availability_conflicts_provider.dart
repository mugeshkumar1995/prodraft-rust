import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../call_sheet/presentation/providers/call_sheet_provider.dart';
import '../../../contacts/data/models/contact.dart';
import '../../../contacts/presentation/providers/contact_provider.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../../shot_list/presentation/providers.dart';

/// What kind of booking problem a conflict describes.
enum ConflictKind {
  /// The contact is marked unavailable on a date they are scheduled.
  unavailable,

  /// The contact appears on more than one call sheet for the same date.
  doubleBooked,
}

/// One cast/crew booking conflict, ready for display.
class AvailabilityConflict {
  final ConflictKind kind;
  final String contactName;
  final DateTime date;
  final String detail;

  const AvailabilityConflict({
    required this.kind,
    required this.contactName,
    required this.date,
    required this.detail,
  });
}

String _normalize(String value) => value.trim().toLowerCase();

/// Finds the contact a scheduled name refers to: matches the contact's own
/// name, or (for cast) the character they play, since shots and call sheets
/// may reference either.
Contact? _matchContact(List<Contact> contacts, String scheduledName) {
  final needle = _normalize(scheduledName);
  if (needle.isEmpty) return null;
  for (final contact in contacts) {
    if (_normalize(contact.name) == needle) return contact;
  }
  for (final contact in contacts) {
    if (contact.type == ContactType.cast &&
        _normalize(contact.role) == needle) {
      return contact;
    }
  }
  return null;
}

/// Every availability/double-booking conflict for a project, cross-checking
/// contact unavailable dates against dated call sheets (cast rows) and
/// dated schedule days (via the shots assigned to that day's characters).
final availabilityConflictsProvider =
    Provider.family<List<AvailabilityConflict>, String>((ref, projectId) {
  final contacts = ref.watch(contactsProvider(projectId)).valueOrNull ?? [];
  if (contacts.isEmpty) return const [];

  final callSheets = ref.watch(callSheetsProvider(projectId)).valueOrNull ?? [];
  final castRows = ref.watch(callSheetCastProvider(projectId)).valueOrNull ?? [];
  final days = ref.watch(scheduleDaysProvider(projectId)).valueOrNull ?? [];
  final shots = ref.watch(shotListProvider(projectId)).valueOrNull ?? [];

  final dateFormat = DateFormat.yMMMd();
  final conflicts = <AvailabilityConflict>[];
  final seen = <String>{};

  void addConflict(AvailabilityConflict conflict) {
    final key = '${conflict.kind.name}|${_normalize(conflict.contactName)}|'
        '${conflict.date.year}-${conflict.date.month}-${conflict.date.day}';
    if (seen.add(key)) {
      conflicts.add(conflict);
    }
  }

  // Call sheet cast rows vs. contact availability, plus double-bookings
  // (the same person on two call sheets that share a date).
  final sheetsById = {for (final sheet in callSheets) sheet.id: sheet};
  final sheetIdsByContactAndDate = <String, Set<String>>{};
  for (final row in castRows) {
    final sheet = sheetsById[row.callSheetId];
    final date = sheet?.date;
    if (sheet == null || date == null) continue;

    final contact = _matchContact(contacts, row.castName) ??
        _matchContact(contacts, row.character);
    if (contact == null) continue;

    if (contact.isUnavailableOn(date)) {
      addConflict(AvailabilityConflict(
        kind: ConflictKind.unavailable,
        contactName: contact.name,
        date: date,
        detail: '${contact.name} is on the Day ${sheet.dayNumber} call sheet '
            '(${dateFormat.format(date)}) but is marked unavailable that day.',
      ));
    }

    final key = '${_normalize(contact.name)}|'
        '${date.year}-${date.month}-${date.day}';
    final sheetIds = sheetIdsByContactAndDate.putIfAbsent(key, () => {});
    sheetIds.add(sheet.id);
    if (sheetIds.length > 1) {
      addConflict(AvailabilityConflict(
        kind: ConflictKind.doubleBooked,
        contactName: contact.name,
        date: date,
        detail: '${contact.name} appears on ${sheetIds.length} call sheets '
            'dated ${dateFormat.format(date)}.',
      ));
    }
  }

  // Schedule days vs. contact availability: shots assigned to a dated
  // shoot day name the characters needed on set that day.
  for (final day in days) {
    final date = day.date;
    if (date == null) continue;
    for (final shot in shots) {
      if (shot.dayNumber != day.dayNumber) continue;
      for (final character in shot.characters) {
        final contact = _matchContact(contacts, character);
        if (contact == null || !contact.isUnavailableOn(date)) continue;
        addConflict(AvailabilityConflict(
          kind: ConflictKind.unavailable,
          contactName: contact.name,
          date: date,
          detail: '${contact.name} is needed on shoot Day ${day.dayNumber} '
              '(${dateFormat.format(date)}, scene ${shot.sceneNumber}) but is '
              'marked unavailable that day.',
        ));
      }
    }
  }

  conflicts.sort((a, b) => a.date.compareTo(b.date));
  return conflicts;
});
