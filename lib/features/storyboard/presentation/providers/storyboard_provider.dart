import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../data/models/storyboard_panel.dart';
import '../../data/repository.dart';

/// Provider for the singleton StoryboardRepository.
final storyboardRepositoryProvider = Provider<StoryboardRepository>((ref) {
  return StoryboardRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of all storyboard panels for a project.
final storyboardPanelsProvider =
    StreamProvider.family<List<StoryboardPanel>, String>((ref, projectId) {
  final repository = ref.watch(storyboardRepositoryProvider);
  return repository.watchPanels(projectId);
});

/// Panels grouped by scene, ordered by scene then panel order
/// (same shape as shotsBySceneProvider).
final panelsBySceneProvider =
    Provider.family<Map<String, List<StoryboardPanel>>, String>(
        (ref, projectId) {
  final panelsAsync = ref.watch(storyboardPanelsProvider(projectId));

  return panelsAsync.when(
    data: (panels) {
      final grouped = <String, List<StoryboardPanel>>{};
      for (final panel in panels) {
        grouped.putIfAbsent(panel.sceneNumber, () => []).add(panel);
      }
      for (final scenePanels in grouped.values) {
        scenePanels.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      }
      final sortedKeys = grouped.keys.toList()..sort();
      return {for (final key in sortedKeys) key: grouped[key]!};
    },
    loading: () => {},
    error: (_, __) => {},
  );
});

/// Storyboard panels grouped by the shot they're linked to (panels with no
/// [StoryboardPanel.shotId] are omitted). Lets the Shot List show a
/// thumbnail/link-through for whichever shots already have a panel.
final panelsByShotIdProvider =
    Provider.family<Map<String, List<StoryboardPanel>>, String>(
        (ref, projectId) {
  final panelsAsync = ref.watch(storyboardPanelsProvider(projectId));

  return panelsAsync.when(
    data: (panels) {
      final grouped = <String, List<StoryboardPanel>>{};
      for (final panel in panels) {
        final shotId = panel.shotId;
        if (shotId != null) {
          grouped.putIfAbsent(shotId, () => []).add(panel);
        }
      }
      return grouped;
    },
    loading: () => {},
    error: (_, __) => {},
  );
});

/// Scene numbers available for the storyboard scene picker: union of
/// scenes that already have panels and scenes present in the shot list.
final storyboardSceneOptionsProvider =
    Provider.family<List<String>, String>((ref, projectId) {
  final shotScenes = ref.watch(uniqueScenesProvider(projectId));
  final panelScenes = ref.watch(panelsBySceneProvider(projectId)).keys;
  final union = <String>{...shotScenes, ...panelScenes};
  return union.toList()..sort();
});
