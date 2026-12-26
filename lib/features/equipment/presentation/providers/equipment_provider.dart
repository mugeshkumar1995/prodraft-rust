import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/equipment_item.dart';
import '../../data/repository.dart';

/// Provider for the singleton EquipmentRepository.
final equipmentRepositoryProvider = Provider<EquipmentRepository>((ref) {
  return EquipmentRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of all equipment items for a project.
final equipmentItemsProvider =
    StreamProvider.family<List<EquipmentItem>, String>((ref, projectId) {
  final repository = ref.watch(equipmentRepositoryProvider);
  return repository.watchItems(projectId);
});

/// Items grouped by their schedule day id (null key = the General list),
/// for rendering the per-day sections in the Equipment tab.
final equipmentByDayProvider =
    Provider.family<Map<String?, List<EquipmentItem>>, String>(
        (ref, projectId) {
  final items = ref.watch(equipmentItemsProvider(projectId)).valueOrNull ?? [];
  final byDay = <String?, List<EquipmentItem>>{};
  for (final item in items) {
    byDay.putIfAbsent(item.dayId, () => []).add(item);
  }
  return byDay;
});
