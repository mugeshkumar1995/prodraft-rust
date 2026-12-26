import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/option_value.dart';
import '../../data/models/shot.dart';
import '../../data/repository.dart';
import 'option_providers.dart';

final _logger = Logger();

/// Provider for the singleton ShotListRepository
/// Used by all other providers to access local SQLite data
final shotListRepositoryProvider = Provider<ShotListRepository>((ref) {
  _logger.i('Initializing ShotListRepository');
  return ShotListRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of all shots for a project, ordered by scene and orderIndex
///
/// Family parameter: projectId (String)
/// Returns: AsyncValue<List<Shot>>
///
/// Usage:
/// ```dart
/// final shots = ref.watch(shotListProvider(projectId));
/// shots.when(
///   data: (shots) => ListView(children: ...),
///   loading: () => const CircularProgressIndicator(),
///   error: (error, stack) => Text('Error: $error'),
/// );
/// ```
final shotListProvider = StreamProvider.family<List<Shot>, String>(
  (ref, String projectId) {
    _logger.i('Setting up shotListProvider for project: $projectId');

    final repository = ref.watch(shotListRepositoryProvider);
    return repository.watchShotsByProject(projectId);
  },
);

/// Fetches all shots for a project without streaming (one-time fetch)
///
/// Useful when you don't need real-time updates
/// Returns: FutureProvider<List<Shot>>
final fetchAllShotsProvider = FutureProvider.family<List<Shot>, String>(
  (ref, String projectId) async {
    final repository = ref.watch(shotListRepositoryProvider);
    return repository.fetchShotsByProject(projectId);
  },
);

/// Gets unique locations across all shots in a project
///
/// Derived from shotListProvider, updates automatically
/// Returns: Provider<List<String>>
final uniqueLocationsProvider = Provider.family<List<String>, String>(
  (ref, String projectId) {
    final shotsAsync = ref.watch(shotListProvider(projectId));

    return shotsAsync.when(
      data: (shots) => ShotListRepository.getUniqueLocations(shots),
      loading: () => [],
      error: (_, __) => [],
    );
  },
);

/// Gets unique characters across all shots in a project
///
/// Derived from shotListProvider, updates automatically
/// Returns: Provider<List<String>>
final uniqueCharactersProvider = Provider.family<List<String>, String>(
  (ref, String projectId) {
    final shotsAsync = ref.watch(shotListProvider(projectId));

    return shotsAsync.when(
      data: (shots) => ShotListRepository.getUniqueCharacters(shots),
      loading: () => [],
      error: (_, __) => [],
    );
  },
);

/// Gets total estimated duration for all shots in a project
///
/// Derived from shotListProvider, updates automatically
/// Returns: Provider<int> (duration in seconds)
final totalProjectDurationProvider = Provider.family<int, String>(
  (ref, String projectId) {
    final shotsAsync = ref.watch(shotListProvider(projectId));

    return shotsAsync.when(
      data: (shots) => ShotListRepository.calculateTotalDuration(shots),
      loading: () => 0,
      error: (_, __) => 0,
    );
  },
);

/// Gets shots for a specific scene
///
/// Derived from shotListProvider
/// Family parameters: projectId (String), sceneNumber (String)
/// Returns: Provider<List<Shot>>
final shotsInSceneProvider =
    Provider.family<List<Shot>, (String projectId, String sceneNumber)>(
  (ref, params) {
    final (projectId, sceneNumber) = params;
    final shotsAsync = ref.watch(shotListProvider(projectId));

    return shotsAsync.when(
      data: (shots) =>
          shots.where((shot) => shot.sceneNumber == sceneNumber).toList(),
      loading: () => [],
      error: (_, __) => [],
    );
  },
);

/// Gets shots for a specific shoot day
///
/// Derived from shotListProvider
/// Family parameters: projectId (String), dayNumber (int)
/// Returns: Provider<List<Shot>>
final shotsOnDayProvider =
    Provider.family<List<Shot>, (String projectId, int dayNumber)>(
  (ref, params) {
    final (projectId, dayNumber) = params;
    final shotsAsync = ref.watch(shotListProvider(projectId));

    return shotsAsync.when(
      data: (shots) =>
          shots.where((shot) => shot.dayNumber == dayNumber).toList(),
      loading: () => [],
      error: (_, __) => [],
    );
  },
);

/// Gets total estimated duration for a specific shoot day
///
/// Derived from shotsOnDayProvider
/// Family parameters: projectId (String), dayNumber (int)
/// Returns: Provider<int> (duration in seconds)
final dayTotalDurationProvider =
    Provider.family<int, (String projectId, int dayNumber)>(
  (ref, params) {
    final (projectId, dayNumber) = params;
    final shots = ref.watch(shotsOnDayProvider((projectId, dayNumber)));

    return ShotListRepository.calculateTotalDuration(shots);
  },
);

/// Gets all unique scenes in a project
///
/// Derived from shotListProvider
/// Returns: Provider<List<String>>
final uniqueScenesProvider = Provider.family<List<String>, String>(
  (ref, String projectId) {
    final shotsAsync = ref.watch(shotListProvider(projectId));

    return shotsAsync.when(
      data: (shots) {
        final scenes = <String>{};
        for (final shot in shots) {
          scenes.add(shot.sceneNumber);
        }
        return scenes.toList()..sort();
      },
      loading: () => [],
      error: (_, __) => [],
    );
  },
);

/// Gets all unique shoot days in a project
///
/// Derived from shotListProvider
/// Returns: Provider<List<int>>
final uniqueDaysProvider = Provider.family<List<int>, String>(
  (ref, String projectId) {
    final shotsAsync = ref.watch(shotListProvider(projectId));

    return shotsAsync.when(
      data: (shots) {
        final days = <int>{};
        for (final shot in shots) {
          if (shot.dayNumber != null) {
            days.add(shot.dayNumber!);
          }
        }
        return days.toList()..sort();
      },
      loading: () => [],
      error: (_, __) => [],
    );
  },
);

/// Gets shot count grouped by status
///
/// Derived from shotListProvider
/// Returns: Provider<Map<String, int>>
final shotCountByStatusProvider = Provider.family<Map<String, int>, String>(
  (ref, String projectId) {
    final shotsAsync = ref.watch(shotListProvider(projectId));
    final statusOptions = ref.watch(statusOptionsProvider(projectId));

    return shotsAsync.when(
      data: (shots) {
        final counts = <String, int>{};
        for (final shot in shots) {
          final statusLabel = statusOptions.labelFor(shot.status);
          counts[statusLabel] = (counts[statusLabel] ?? 0) + 1;
        }
        return counts;
      },
      loading: () => {},
      error: (_, __) => {},
    );
  },
);
