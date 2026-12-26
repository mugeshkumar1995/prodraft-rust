import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../data/models/project.dart';

/// Stream of all projects from the database
final projectListProvider = StreamProvider<List<Project>>((ref) {
  final repository = ref.watch(shotListRepositoryProvider);
  return repository.watchProjects();
});

/// Watch a single project by ID
final projectProvider = Provider.family<Project?, String>((ref, String projectId) {
  final projectsAsync = ref.watch(projectListProvider);
  return projectsAsync.when(
    data: (projects) {
      for (final p in projects) {
        if (p.id == projectId) {
          return p;
        }
      }
      return null;
    },
    loading: () => null,
    error: (_, __) => null,
  );
});
