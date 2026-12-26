import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../../../schedule/data/models/schedule_enums.dart';
import '../../data/models/shot.dart';
import 'option_providers.dart';
import 'shot_list_provider.dart';

final _logger = Logger();

/// Enum for sort options. Covers every data-bearing [ShotColumn] (see
/// `shot_columns.dart`) except S.NO (it *is* the sort result) and Image
/// (nothing to order by).
enum SortBy {
  scene,
  shot,
  day,
  status,
  priority,
  description,
  shotSize,
  shotType,
  movement,
  sceneSetting,
  sound,
  cast,
  gear,
  setupTime,
  shootTime,
  totalTime,
}

extension SortByLabel on SortBy {
  /// Friendly label for the sort picker.
  String get label {
    switch (this) {
      case SortBy.scene:
        return 'Scene Order';
      case SortBy.shot:
        return 'Shot Number';
      case SortBy.day:
        return 'Shoot Day';
      case SortBy.status:
        return 'Status';
      case SortBy.priority:
        return 'Priority';
      case SortBy.description:
        return 'Description';
      case SortBy.shotSize:
        return 'Shot Size';
      case SortBy.shotType:
        return 'Shot Type';
      case SortBy.movement:
        return 'Movement';
      case SortBy.sceneSetting:
        return 'Int/Ext';
      case SortBy.sound:
        return 'Sound';
      case SortBy.cast:
        return 'Cast';
      case SortBy.gear:
        return 'Gear';
      case SortBy.setupTime:
        return 'Setup Time';
      case SortBy.shootTime:
        return 'Shoot Time';
      case SortBy.totalTime:
        return 'Total Time';
    }
  }
}

/// Enum for how shots are visually grouped/sectioned in the shot list.
/// Scene is always shown as its own column (see [ShotColumn.scene]) and is
/// no longer a grouping option.
enum GroupBy {
  none,
  location,
  cast,
}

/// State holder for filter and sort preferences
class ShotFilterState {
  final String? statusFilter;
  final int? dayNumberFilter;
  final String? locationFilter;
  final List<String> charactersFilter;
  final String searchQuery;
  final SortBy sortBy;
  final GroupBy groupBy;

  // One filter per remaining data-bearing column (see `ShotColumn`), so
  // every filterable column in the table can also be filtered here.
  final int? priorityFilter;
  final String? shotSizeFilter;
  final String? shotTypeFilter;
  final String? movementFilter;
  final IntExt? intExtFilter;
  final DayNight? dayNightFilter;
  final bool? soundFilter;

  const ShotFilterState({
    this.statusFilter,
    this.dayNumberFilter,
    this.locationFilter,
    this.charactersFilter = const [],
    this.searchQuery = '',
    this.sortBy = SortBy.scene,
    this.groupBy = GroupBy.none,
    this.priorityFilter,
    this.shotSizeFilter,
    this.shotTypeFilter,
    this.movementFilter,
    this.intExtFilter,
    this.dayNightFilter,
    this.soundFilter,
  });

  /// Creates a copy with modified fields.
  ///
  /// Nullable filters use a sentinel-free "wrapper" pattern: passing null
  /// leaves the current value untouched, so a `_Unset` marker is used
  /// wherever a caller genuinely wants to clear a field back to null (see
  /// the `clear*` setters on [ShotFilterNotifier]).
  ShotFilterState copyWith({
    String? statusFilter,
    bool clearStatusFilter = false,
    int? dayNumberFilter,
    bool clearDayNumberFilter = false,
    String? locationFilter,
    bool clearLocationFilter = false,
    List<String>? charactersFilter,
    String? searchQuery,
    SortBy? sortBy,
    GroupBy? groupBy,
    int? priorityFilter,
    bool clearPriorityFilter = false,
    String? shotSizeFilter,
    bool clearShotSizeFilter = false,
    String? shotTypeFilter,
    bool clearShotTypeFilter = false,
    String? movementFilter,
    bool clearMovementFilter = false,
    IntExt? intExtFilter,
    bool clearIntExtFilter = false,
    DayNight? dayNightFilter,
    bool clearDayNightFilter = false,
    bool? soundFilter,
    bool clearSoundFilter = false,
  }) {
    return ShotFilterState(
      statusFilter: clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
      dayNumberFilter:
          clearDayNumberFilter ? null : (dayNumberFilter ?? this.dayNumberFilter),
      locationFilter:
          clearLocationFilter ? null : (locationFilter ?? this.locationFilter),
      charactersFilter: charactersFilter ?? this.charactersFilter,
      searchQuery: searchQuery ?? this.searchQuery,
      sortBy: sortBy ?? this.sortBy,
      groupBy: groupBy ?? this.groupBy,
      priorityFilter:
          clearPriorityFilter ? null : (priorityFilter ?? this.priorityFilter),
      shotSizeFilter:
          clearShotSizeFilter ? null : (shotSizeFilter ?? this.shotSizeFilter),
      shotTypeFilter:
          clearShotTypeFilter ? null : (shotTypeFilter ?? this.shotTypeFilter),
      movementFilter:
          clearMovementFilter ? null : (movementFilter ?? this.movementFilter),
      intExtFilter: clearIntExtFilter ? null : (intExtFilter ?? this.intExtFilter),
      dayNightFilter:
          clearDayNightFilter ? null : (dayNightFilter ?? this.dayNightFilter),
      soundFilter: clearSoundFilter ? null : (soundFilter ?? this.soundFilter),
    );
  }

  /// Returns true if any filter is active
  bool get hasActiveFilters =>
      statusFilter != null ||
      dayNumberFilter != null ||
      locationFilter != null ||
      charactersFilter.isNotEmpty ||
      searchQuery.isNotEmpty ||
      priorityFilter != null ||
      shotSizeFilter != null ||
      shotTypeFilter != null ||
      movementFilter != null ||
      intExtFilter != null ||
      dayNightFilter != null ||
      soundFilter != null;

  /// Clears all filters and reset sort
  ShotFilterState clearAll() {
    return const ShotFilterState();
  }
}

/// Notifier for managing filter state
class ShotFilterNotifier extends StateNotifier<ShotFilterState> {
  ShotFilterNotifier() : super(const ShotFilterState());

  void setStatusFilter(String? status) {
    _logger.i('Setting status filter: ${status ?? "none"}');
    state = state.copyWith(statusFilter: status, clearStatusFilter: status == null);
  }

  void setDayNumberFilter(int? dayNumber) {
    _logger.i('Setting day number filter: $dayNumber');
    state = state.copyWith(
        dayNumberFilter: dayNumber, clearDayNumberFilter: dayNumber == null);
  }

  void setLocationFilter(String? location) {
    _logger.i('Setting location filter: $location');
    state = state.copyWith(
        locationFilter: location, clearLocationFilter: location == null);
  }

  void setPriorityFilter(int? priority) {
    _logger.i('Setting priority filter: $priority');
    state = state.copyWith(
        priorityFilter: priority, clearPriorityFilter: priority == null);
  }

  void setShotSizeFilter(String? shotSizeKey) {
    _logger.i('Setting shot size filter: ${shotSizeKey ?? "none"}');
    state = state.copyWith(
        shotSizeFilter: shotSizeKey, clearShotSizeFilter: shotSizeKey == null);
  }

  void setShotTypeFilter(String? shotTypeKey) {
    _logger.i('Setting shot type filter: ${shotTypeKey ?? "none"}');
    state = state.copyWith(
        shotTypeFilter: shotTypeKey, clearShotTypeFilter: shotTypeKey == null);
  }

  void setMovementFilter(String? movementKey) {
    _logger.i('Setting movement filter: ${movementKey ?? "none"}');
    state = state.copyWith(
        movementFilter: movementKey, clearMovementFilter: movementKey == null);
  }

  void setIntExtFilter(IntExt? intExt) {
    _logger.i('Setting int/ext filter: ${intExt?.name ?? "none"}');
    state =
        state.copyWith(intExtFilter: intExt, clearIntExtFilter: intExt == null);
  }

  void setDayNightFilter(DayNight? dayNight) {
    _logger.i('Setting day/night filter: ${dayNight?.name ?? "none"}');
    state = state.copyWith(
        dayNightFilter: dayNight, clearDayNightFilter: dayNight == null);
  }

  void setSoundFilter(bool? soundRequired) {
    _logger.i('Setting sound filter: $soundRequired');
    state = state.copyWith(
        soundFilter: soundRequired, clearSoundFilter: soundRequired == null);
  }

  void setCharactersFilter(List<String> characters) {
    _logger.i('Setting characters filter: ${characters.length} characters');
    state = state.copyWith(charactersFilter: characters);
  }

  void addCharacterToFilter(String character) {
    if (!state.charactersFilter.contains(character)) {
      _logger.i('Adding character to filter: $character');
      state = state.copyWith(
        charactersFilter: [...state.charactersFilter, character],
      );
    }
  }

  void removeCharacterFromFilter(String character) {
    _logger.i('Removing character from filter: $character');
    state = state.copyWith(
      charactersFilter:
          state.charactersFilter.where((c) => c != character).toList(),
    );
  }

  void setSearchQuery(String query) {
    _logger.d('Setting search query: "$query"');
    state = state.copyWith(searchQuery: query.trim());
  }

  void setSortBy(SortBy sortBy) {
    _logger.i('Setting sort by: ${sortBy.name}');
    state = state.copyWith(sortBy: sortBy);
  }

  void setGroupBy(GroupBy groupBy) {
    _logger.i('Setting group by: ${groupBy.name}');
    state = state.copyWith(groupBy: groupBy);
  }

  void clearAllFilters() {
    _logger.i('Clearing all filters');
    state = state.clearAll();
  }

  void resetSortOnly() {
    _logger.i('Resetting sort to scene order');
    state = state.copyWith(sortBy: SortBy.scene);
  }
}

/// Provider for shot filter and sort state
final shotFilterProvider =
    StateNotifierProvider<ShotFilterNotifier, ShotFilterState>((ref) {
  return ShotFilterNotifier();
});

/// Applies filters and sorting to the shot list
///
/// Combines shotListProvider with shotFilterProvider to return filtered/sorted results
/// Family parameter: projectId (String)
/// Returns: Provider<List<Shot>>
///
/// Filters applied (all are AND conditions):
/// 1. Status filter (if set)
/// 2. Day number filter (if set)
/// 3. Location filter (substring match, case-insensitive)
/// 4. Characters filter (shot must contain all selected characters)
/// 5. Search query (searches in description, location, characters)
///
/// Sorts by:
/// - scene: by sceneNumber, then orderIndex
/// - day: by dayNumber, then orderIndex
/// - status: by status, then sceneNumber
final filteredShotListProvider =
    Provider.family<List<Shot>, String>((ref, String projectId) {
  _logger.d('Computing filtered shot list for project: $projectId');

  final shotsAsync = ref.watch(shotListProvider(projectId));
  final filterState = ref.watch(shotFilterProvider);
  // Status/Shot Size/Shot Type/Movement have no inherent order once they're
  // user-editable lists -- sort by the project's own display order (see the
  // Lists & Settings tab).
  final statusOrder = {
    for (final o in ref.watch(statusOptionsProvider(projectId)))
      o.key: o.orderIndex,
  };
  final shotSizeOrder = {
    for (final o in ref.watch(shotSizeOptionsProvider(projectId)))
      o.key: o.orderIndex,
  };
  final shotTypeOrder = {
    for (final o in ref.watch(shotTypeOptionsProvider(projectId)))
      o.key: o.orderIndex,
  };
  final movementOrder = {
    for (final o in ref.watch(movementOptionsProvider(projectId)))
      o.key: o.orderIndex,
  };

  return shotsAsync.when(
    data: (shots) {
      // Apply filters
      var filtered = shots.where((shot) {
        // Status filter
        if (filterState.statusFilter != null &&
            shot.status != filterState.statusFilter) {
          return false;
        }

        // Day number filter
        if (filterState.dayNumberFilter != null &&
            shot.dayNumber != filterState.dayNumberFilter) {
          return false;
        }

        // Location filter (substring match, case-insensitive)
        if (filterState.locationFilter != null &&
            filterState.locationFilter!.isNotEmpty) {
          if (!shot.location
              .toLowerCase()
              .contains(filterState.locationFilter!.toLowerCase())) {
            return false;
          }
        }

        // Priority filter
        if (filterState.priorityFilter != null &&
            shot.priority != filterState.priorityFilter) {
          return false;
        }

        // Shot Size filter
        if (filterState.shotSizeFilter != null &&
            shot.shotType != filterState.shotSizeFilter) {
          return false;
        }

        // Shot Type filter
        if (filterState.shotTypeFilter != null &&
            shot.cameraAngle != filterState.shotTypeFilter) {
          return false;
        }

        // Movement filter
        if (filterState.movementFilter != null &&
            shot.cameraMovement != filterState.movementFilter) {
          return false;
        }

        // Int/Ext filter
        if (filterState.intExtFilter != null &&
            shot.intExt != filterState.intExtFilter) {
          return false;
        }

        // Day/Night filter
        if (filterState.dayNightFilter != null &&
            shot.dayNight != filterState.dayNightFilter) {
          return false;
        }

        // Sound filter
        if (filterState.soundFilter != null &&
            shot.soundRequired != filterState.soundFilter) {
          return false;
        }

        // Characters filter (shot must contain all selected characters)
        if (filterState.charactersFilter.isNotEmpty) {
          for (final character in filterState.charactersFilter) {
            if (!shot.characters.contains(character)) {
              return false;
            }
          }
        }

        // Search query (searches description, location, and characters)
        if (filterState.searchQuery.isNotEmpty) {
          final query = filterState.searchQuery.toLowerCase();
          final matchesDescription =
              shot.description.toLowerCase().contains(query);
          final matchesLocation =
              shot.location.toLowerCase().contains(query);
          final matchesCharacters =
              shot.characters.any((c) => c.toLowerCase().contains(query));
          final matchesNotes =
              (shot.notes ?? '').toLowerCase().contains(query);

          if (!matchesDescription &&
              !matchesLocation &&
              !matchesCharacters &&
              !matchesNotes) {
            return false;
          }
        }

        return true;
      }).toList();

      // Apply sorting
      switch (filterState.sortBy) {
        case SortBy.scene:
          filtered.sort((a, b) {
            final sceneCompare = a.sceneNumber.compareTo(b.sceneNumber);
            if (sceneCompare != 0) return sceneCompare;
            return a.orderIndex.compareTo(b.orderIndex);
          });
          break;

        case SortBy.day:
          filtered.sort((a, b) {
            final dayA = a.dayNumber ?? 999;
            final dayB = b.dayNumber ?? 999;
            final dayCompare = dayA.compareTo(dayB);
            if (dayCompare != 0) return dayCompare;
            return a.orderIndex.compareTo(b.orderIndex);
          });
          break;

        case SortBy.status:
          filtered.sort((a, b) {
            final orderA = statusOrder[a.status] ?? 0;
            final orderB = statusOrder[b.status] ?? 0;
            final statusCompare = orderA.compareTo(orderB);
            if (statusCompare != 0) return statusCompare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.shot:
          filtered.sort((a, b) {
            final shotCompare = a.shotNumber.compareTo(b.shotNumber);
            if (shotCompare != 0) return shotCompare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.priority:
          filtered.sort((a, b) {
            // Unset priority sorts after every assigned priority.
            final priorityA = a.priority ?? 1 << 30;
            final priorityB = b.priority ?? 1 << 30;
            final priorityCompare = priorityA.compareTo(priorityB);
            if (priorityCompare != 0) return priorityCompare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.description:
          filtered.sort((a, b) {
            final descCompare = a.description
                .toLowerCase()
                .compareTo(b.description.toLowerCase());
            if (descCompare != 0) return descCompare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.shotSize:
          filtered.sort((a, b) {
            final orderA = shotSizeOrder[a.shotType] ?? 0;
            final orderB = shotSizeOrder[b.shotType] ?? 0;
            final compare = orderA.compareTo(orderB);
            if (compare != 0) return compare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.shotType:
          filtered.sort((a, b) {
            final orderA = shotTypeOrder[a.cameraAngle] ?? 0;
            final orderB = shotTypeOrder[b.cameraAngle] ?? 0;
            final compare = orderA.compareTo(orderB);
            if (compare != 0) return compare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.movement:
          filtered.sort((a, b) {
            final orderA = movementOrder[a.cameraMovement] ?? 0;
            final orderB = movementOrder[b.cameraMovement] ?? 0;
            final compare = orderA.compareTo(orderB);
            if (compare != 0) return compare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.sceneSetting:
          filtered.sort((a, b) {
            final intExtCompare = a.intExt.index.compareTo(b.intExt.index);
            if (intExtCompare != 0) return intExtCompare;
            return a.dayNight.index.compareTo(b.dayNight.index);
          });
          break;

        case SortBy.sound:
          filtered.sort((a, b) {
            // Sound required first.
            final soundCompare =
                (b.soundRequired ? 1 : 0).compareTo(a.soundRequired ? 1 : 0);
            if (soundCompare != 0) return soundCompare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.cast:
          filtered.sort((a, b) {
            final castCompare =
                a.castDisplay.toLowerCase().compareTo(b.castDisplay.toLowerCase());
            if (castCompare != 0) return castCompare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.gear:
          filtered.sort((a, b) {
            final gearCompare =
                a.gearDisplay.toLowerCase().compareTo(b.gearDisplay.toLowerCase());
            if (gearCompare != 0) return gearCompare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.setupTime:
          filtered.sort((a, b) {
            final compare =
                a.setupTimeTotalSeconds.compareTo(b.setupTimeTotalSeconds);
            if (compare != 0) return compare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.shootTime:
          filtered.sort((a, b) {
            final compare =
                a.shootTimeTotalSeconds.compareTo(b.shootTimeTotalSeconds);
            if (compare != 0) return compare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;

        case SortBy.totalTime:
          filtered.sort((a, b) {
            final compare = a.totalTimeSeconds.compareTo(b.totalTimeSeconds);
            if (compare != 0) return compare;
            return a.sceneNumber.compareTo(b.sceneNumber);
          });
          break;
      }

      _logger.d(
          'Filtered list: ${filtered.length}/${shots.length} shots (filters active: ${filterState.hasActiveFilters})');
      return filtered;
    },
    loading: () => [],
    error: (error, stack) {
      _logger.e('Error in filteredShotListProvider: $error');
      return [];
    },
  );
});

/// Grouped shots by scene for display in ShotListScreen
///
/// Returns a Map<String, List<Shot>> where keys are scene numbers
///
/// Kept for the PDF export, which always reports by scene regardless of the
/// on-screen [GroupBy] selection. On-screen grouping uses
/// [groupedShotsProvider] instead.
final shotsBySceneProvider =
    Provider.family<Map<String, List<Shot>>, String>((ref, String projectId) {
  _logger.d('Computing shots grouped by scene for project: $projectId');

  final shots = ref.watch(filteredShotListProvider(projectId));

  final grouped = <String, List<Shot>>{};
  for (final shot in shots) {
    if (!grouped.containsKey(shot.sceneNumber)) {
      grouped[shot.sceneNumber] = [];
    }
    grouped[shot.sceneNumber]!.add(shot);
  }

  return grouped;
});

/// Shots grouped for on-screen display, according to the current
/// [ShotFilterState.groupBy] selection (none / location / cast). Scene is
/// always shown as its own column rather than as a section.
///
/// Returns a Map<String, List<Shot>> where keys are the group labels
/// (already sorted alphabetically), each value preserving the sort order
/// from [filteredShotListProvider].
final groupedShotsProvider =
    Provider.family<Map<String, List<Shot>>, String>((ref, String projectId) {
  final shots = ref.watch(filteredShotListProvider(projectId));
  final groupBy = ref.watch(shotFilterProvider).groupBy;

  if (shots.isEmpty) {
    return {};
  }

  if (groupBy == GroupBy.none) {
    return {'All Shots': shots};
  }

  final grouped = <String, List<Shot>>{};
  for (final shot in shots) {
    final key = switch (groupBy) {
      GroupBy.location =>
        shot.location.trim().isEmpty ? 'Unassigned Location' : shot.location,
      GroupBy.cast =>
        shot.characters.isEmpty ? 'No Cast Assigned' : shot.castDisplay,
      GroupBy.none => 'All Shots',
    };
    grouped.putIfAbsent(key, () => []).add(shot);
  }

  final sortedKeys = grouped.keys.toList()..sort();
  return {for (final key in sortedKeys) key: grouped[key]!};
});

/// Maps each shot's id to its 1-based position in the overall filtered/sorted
/// list, independent of any on-screen grouping. Used to show a serial number
/// column so users can see the total shot count at a glance.
final shotSerialNumbersProvider =
    Provider.family<Map<String, int>, String>((ref, String projectId) {
  final shots = ref.watch(filteredShotListProvider(projectId));
  return {
    for (var i = 0; i < shots.length; i++) shots[i].id: i + 1,
  };
});

/// Total and completed shot counts for the current filter selection.
/// A shot counts as completed once its status reaches the built-in
/// "Edit Approved" status (key `editApproved`).
class ShotCounts {
  final int total;
  final int completed;

  const ShotCounts({required this.total, required this.completed});
}

final shotCountsProvider =
    Provider.family<ShotCounts, String>((ref, String projectId) {
  final shots = ref.watch(filteredShotListProvider(projectId));
  final completed = shots.where((s) => s.status == 'editApproved').length;
  return ShotCounts(total: shots.length, completed: completed);
});
