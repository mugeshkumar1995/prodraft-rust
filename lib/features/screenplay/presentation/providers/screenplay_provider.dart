import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/screenplay_document.dart';
import '../../data/repository.dart';

/// Provider for the singleton ScreenplayRepository.
final screenplayRepositoryProvider = Provider<ScreenplayRepository>((ref) {
  return ScreenplayRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// The project's screenplay document, or null while none has been written.
/// Drives whether the Script tab shows the editor or its empty state.
final screenplayDocumentProvider =
    StreamProvider.family<ScreenplayDocument?, String>((ref, projectId) {
  final repository = ref.watch(screenplayRepositoryProvider);
  return repository.watchDocument(projectId);
});

/// Where the reader currently is in the open screenplay.
class ScreenplayPosition {
  final int page;
  final int totalPages;

  /// Scene the top of the viewport sits in, or 0 above the first heading.
  final int scene;

  const ScreenplayPosition({
    required this.page,
    required this.totalPages,
    required this.scene,
  });

  @override
  bool operator ==(Object other) =>
      other is ScreenplayPosition &&
      other.page == page &&
      other.totalPages == totalPages &&
      other.scene == scene;

  @override
  int get hashCode => Object.hash(page, totalPages, scene);
}

/// Published by the open screenplay editor as it scrolls, read by the
/// workspace status bar. Null whenever no editor is on screen.
final screenplayPositionProvider =
    StateProvider<ScreenplayPosition?>((ref) => null);
