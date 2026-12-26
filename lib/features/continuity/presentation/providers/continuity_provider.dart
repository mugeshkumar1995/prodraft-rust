import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/continuity_entry.dart';
import '../../data/repository.dart';

/// Provider for the singleton ContinuityRepository.
final continuityRepositoryProvider = Provider<ContinuityRepository>((ref) {
  return ContinuityRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of all continuity entries for a project.
final continuityEntriesProvider =
    StreamProvider.family<List<ContinuityEntry>, String>((ref, projectId) {
  final repository = ref.watch(continuityRepositoryProvider);
  return repository.watchEntries(projectId);
});

/// One tracked item's continuity history plus its computed "last seen"
/// entry, for rendering the grouped Continuity tab.
class ContinuityItemGroup {
  final String itemName;
  final String category;
  final List<ContinuityEntry> entries;

  const ContinuityItemGroup({
    required this.itemName,
    required this.category,
    required this.entries,
  });

  /// The most recent sighting: highest day number first (undated entries
  /// last), latest edit as the tiebreaker.
  ContinuityEntry get lastSeen => entries.first;
}

int _compareEntriesLatestFirst(ContinuityEntry a, ContinuityEntry b) {
  final dayA = a.dayNumber;
  final dayB = b.dayNumber;
  if (dayA != null && dayB != null && dayA != dayB) {
    return dayB.compareTo(dayA);
  }
  if ((dayA == null) != (dayB == null)) {
    return dayA == null ? 1 : -1;
  }
  return b.updatedAt.compareTo(a.updatedAt);
}

/// Entries grouped by item name (case-insensitive), each group sorted
/// latest-sighting-first, groups sorted alphabetically.
final continuityItemGroupsProvider =
    Provider.family<List<ContinuityItemGroup>, String>((ref, projectId) {
  final entries =
      ref.watch(continuityEntriesProvider(projectId)).valueOrNull ?? [];

  final byItem = <String, List<ContinuityEntry>>{};
  for (final entry in entries) {
    byItem.putIfAbsent(entry.itemName.trim().toLowerCase(), () => []).add(entry);
  }

  final groups = <ContinuityItemGroup>[];
  for (final itemEntries in byItem.values) {
    itemEntries.sort(_compareEntriesLatestFirst);
    final latest = itemEntries.first;
    groups.add(ContinuityItemGroup(
      itemName: latest.itemName,
      category: latest.category,
      entries: itemEntries,
    ));
  }
  groups.sort((a, b) =>
      a.itemName.toLowerCase().compareTo(b.itemName.toLowerCase()));
  return groups;
});

/// Distinct categories present in the log, for the filter dropdown.
final continuityCategoriesProvider =
    Provider.family<List<String>, String>((ref, projectId) {
  final entries =
      ref.watch(continuityEntriesProvider(projectId)).valueOrNull ?? [];
  final categories = <String>{};
  for (final entry in entries) {
    if (entry.category.trim().isNotEmpty) {
      categories.add(entry.category.trim());
    }
  }
  return categories.toList()..sort();
});
