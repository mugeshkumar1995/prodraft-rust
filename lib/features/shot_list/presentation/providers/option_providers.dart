import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/option_value.dart';
import '../../data/option_repository.dart';

/// Singleton repository backing the Status/Shot Size/Shot Type/Movement
/// master lists.
final optionRepositoryProvider = Provider<OptionRepository>((ref) {
  return OptionRepository(appDatabase: ref.watch(appDatabaseProvider));
});

typedef _ProjectField = ({String projectId, OptionField field});

/// Live values for a project's given dropdown field, in display order. This
/// is what every Status/Shot Size/Shot Type/Movement picker in the shot list
/// watches.
final optionValuesProvider =
    StreamProvider.family<List<OptionValue>, _ProjectField>((ref, key) {
  return ref.watch(optionRepositoryProvider).watchValues(key.projectId, key.field);
});

/// Convenience: the project's Status values.
final statusOptionsProvider = Provider.family<List<OptionValue>, String>((ref, projectId) {
  return ref
          .watch(optionValuesProvider((projectId: projectId, field: OptionField.status)))
          .valueOrNull ??
      const [];
});

/// Convenience: the project's Shot Size values.
final shotSizeOptionsProvider = Provider.family<List<OptionValue>, String>((ref, projectId) {
  return ref
          .watch(optionValuesProvider((projectId: projectId, field: OptionField.shotSize)))
          .valueOrNull ??
      const [];
});

/// Convenience: the project's Shot Type (camera angle) values.
final shotTypeOptionsProvider = Provider.family<List<OptionValue>, String>((ref, projectId) {
  return ref
          .watch(optionValuesProvider((projectId: projectId, field: OptionField.shotType)))
          .valueOrNull ??
      const [];
});

/// Convenience: the project's Movement values.
final movementOptionsProvider = Provider.family<List<OptionValue>, String>((ref, projectId) {
  return ref
          .watch(optionValuesProvider((projectId: projectId, field: OptionField.movement)))
          .valueOrNull ??
      const [];
});
