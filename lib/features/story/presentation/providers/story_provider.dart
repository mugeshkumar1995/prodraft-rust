import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/story_document.dart';
import '../../data/repository.dart';

/// Provider for the singleton StoryRepository.
final storyRepositoryProvider = Provider<StoryRepository>((ref) {
  return StoryRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// The project's story page, re-emitted on every save.
final storyDocumentProvider =
    StreamProvider.family<StoryDocument, String>((ref, projectId) {
  final repository = ref.watch(storyRepositoryProvider);
  return repository.watchDocument(projectId);
});
