import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/pitch_deck_slide.dart';
import '../../data/repository.dart';

/// Provider for the singleton PitchDeckRepository.
final pitchDeckRepositoryProvider = Provider<PitchDeckRepository>((ref) {
  return PitchDeckRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of a project's pitch deck slides, in slide order.
final pitchDeckSlidesProvider =
    StreamProvider.family<List<PitchDeckSlide>, String>((ref, projectId) {
  final repository = ref.watch(pitchDeckRepositoryProvider);
  return repository.watchSlides(projectId);
});
