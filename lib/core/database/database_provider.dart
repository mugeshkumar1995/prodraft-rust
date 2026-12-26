import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Provider for the shared application database.
///
/// All feature repositories obtain their database access through this
/// provider so the whole app shares one connection and one schema owner.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase();
});
