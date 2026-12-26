import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/location.dart';
import '../../data/models/location_photo.dart';
import '../../data/repository.dart';

/// Provider for the singleton LocationRepository.
final locationRepositoryProvider = Provider<LocationRepository>((ref) {
  return LocationRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of scouted locations for a project.
final scoutedLocationsProvider =
    StreamProvider.family<List<Location>, String>((ref, projectId) {
  final repository = ref.watch(locationRepositoryProvider);
  return repository.watchLocations(projectId);
});

/// Real-time stream of all location photos for a project.
final locationPhotosProvider =
    StreamProvider.family<List<LocationPhoto>, String>((ref, projectId) {
  final repository = ref.watch(locationRepositoryProvider);
  return repository.watchPhotos(projectId);
});

/// Photos grouped by their location id, for rendering each location card's
/// thumbnail strip.
final photosByLocationProvider =
    Provider.family<Map<String, List<LocationPhoto>>, String>(
        (ref, projectId) {
  final photos = ref.watch(locationPhotosProvider(projectId)).valueOrNull ?? [];
  final byLocation = <String, List<LocationPhoto>>{};
  for (final photo in photos) {
    byLocation.putIfAbsent(photo.locationId, () => []).add(photo);
  }
  return byLocation;
});
