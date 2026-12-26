import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/tag_category.dart';
import '../../data/models/tag_value.dart';
import '../../data/repository.dart';

/// Singleton repository backing the Cast/Location/custom-category master
/// lists.
final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return TagRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Every tag category (Cast, Location, and every custom category) for a
/// project, live from the database.
final tagCategoriesProvider = StreamProvider.family<List<TagCategory>, String>(
  (ref, projectId) => ref.watch(tagRepositoryProvider).watchCategories(projectId),
);

/// Just the user-defined categories, in display order -- these back the
/// shot list's dynamic extra columns.
final customTagCategoriesProvider =
    Provider.family<List<TagCategory>, String>((ref, projectId) {
  final categories = ref.watch(tagCategoriesProvider(projectId)).valueOrNull ?? const [];
  final custom = categories
      .where((category) => category.kind == TagCategoryKind.custom)
      .toList()
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  return custom;
});

/// The project's built-in Cast category, once loaded.
final castCategoryProvider = Provider.family<TagCategory?, String>((ref, projectId) {
  final categories = ref.watch(tagCategoriesProvider(projectId)).valueOrNull ?? const [];
  for (final category in categories) {
    if (category.kind == TagCategoryKind.cast) return category;
  }
  return null;
});

/// The project's built-in Location category, once loaded.
final locationCategoryProvider =
    Provider.family<TagCategory?, String>((ref, projectId) {
  final categories = ref.watch(tagCategoriesProvider(projectId)).valueOrNull ?? const [];
  for (final category in categories) {
    if (category.kind == TagCategoryKind.location) return category;
  }
  return null;
});

/// Live values for a given category (Cast, Location, or a custom category),
/// in display order. This is what every dropdown in the shot list watches.
final tagValuesProvider = StreamProvider.family<List<TagValue>, String>(
  (ref, categoryId) => ref.watch(tagRepositoryProvider).watchValues(categoryId),
);

/// Convenience: the project's Cast values.
final castTagValuesProvider = Provider.family<List<TagValue>, String>((ref, projectId) {
  final category = ref.watch(castCategoryProvider(projectId));
  if (category == null) return const [];
  return ref.watch(tagValuesProvider(category.id)).valueOrNull ?? const [];
});

/// Convenience: the project's Location values.
final locationTagValuesProvider =
    Provider.family<List<TagValue>, String>((ref, projectId) {
  final category = ref.watch(locationCategoryProvider(projectId));
  if (category == null) return const [];
  return ref.watch(tagValuesProvider(category.id)).valueOrNull ?? const [];
});
