import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database_provider.dart';
import 'project_archive_exporter.dart';
import 'project_archive_importer.dart';

/// Builds `.prodraft` backup archives for a project.
final projectArchiveExporterProvider = Provider<ProjectArchiveExporter>((ref) {
  return ProjectArchiveExporter(ref.watch(appDatabaseProvider));
});

/// Restores `.prodraft` backup archives as new projects.
final projectArchiveImporterProvider = Provider<ProjectArchiveImporter>((ref) {
  return ProjectArchiveImporter(ref.watch(appDatabaseProvider));
});
