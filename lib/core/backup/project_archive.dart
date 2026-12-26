import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_database.dart';

/// The `.prodraft` project backup archive format, shared by
/// [ProjectArchiveExporter] and [ProjectArchiveImporter].
///
/// A `.prodraft` file is a ZIP containing:
/// - `manifest.json` -- format/schema versions plus project id and name.
/// - `data.json` -- every database row belonging to the project, keyed by
///   table name, exactly as read from SQLite.
/// - `files/<relative path>` -- the project's managed files (reference
///   images, storyboard/paint output, the image library, and the imported
///   script PDF), stored under the same ProDraft-root-relative paths the
///   database rows point at.
const kProjectArchiveFormat = 'prodraft-project-archive';
const kProjectArchiveFormatVersion = 1;
const kProjectArchiveExtension = 'prodraft';

const kManifestEntryName = 'manifest.json';
const kDataEntryName = 'data.json';
const kFilesEntryPrefix = 'files/';

/// One table included in a project archive: which columns reference other
/// exported rows' ids (so import can remap them) and which columns hold
/// managed-file paths (so import can point them at the copied files).
///
/// Every table also has an `id` column, and every table except `projects`
/// has a `projectId` column; those are remapped implicitly.
class ProjectArchiveTable {
  final String table;
  final List<String> refColumns;
  final List<String> pathColumns;

  const ProjectArchiveTable(
    this.table, {
    this.refColumns = const [],
    this.pathColumns = const [],
  });
}

const kProjectArchiveTables = [
  ProjectArchiveTable(AppDatabase.projectsTable,
      pathColumns: ['scriptPdfPath']),
  ProjectArchiveTable(AppDatabase.shotsTable,
      pathColumns: ['referenceImageUrl']),
  ProjectArchiveTable(AppDatabase.screenplayDocumentsTable),
  ProjectArchiveTable(AppDatabase.screenplayElementsTable,
      refColumns: ['documentId']),
  ProjectArchiveTable(AppDatabase.storyboardPanelsTable,
      refColumns: ['shotId'], pathColumns: ['imagePath']),
  ProjectArchiveTable(AppDatabase.scheduleDaysTable),
  ProjectArchiveTable(AppDatabase.scheduleStripsTable, refColumns: ['dayId']),
  ProjectArchiveTable(AppDatabase.tagCategoriesTable),
  ProjectArchiveTable(AppDatabase.tagValuesTable, refColumns: ['categoryId']),
  ProjectArchiveTable(AppDatabase.optionValuesTable),
  ProjectArchiveTable(AppDatabase.callSheetsTable),
  ProjectArchiveTable(AppDatabase.callSheetScenesTable,
      refColumns: ['callSheetId']),
  ProjectArchiveTable(AppDatabase.callSheetCastTable,
      refColumns: ['callSheetId']),
  ProjectArchiveTable(AppDatabase.callSheetCrewTable,
      refColumns: ['callSheetId']),
  ProjectArchiveTable(AppDatabase.budgetCategoriesTable),
  ProjectArchiveTable(AppDatabase.budgetLineItemsTable,
      refColumns: ['categoryId']),
  ProjectArchiveTable(AppDatabase.contactsTable),
  ProjectArchiveTable(AppDatabase.locationsTable),
  ProjectArchiveTable(AppDatabase.locationPhotosTable,
      refColumns: ['locationId'], pathColumns: ['imagePath']),
  ProjectArchiveTable(AppDatabase.equipmentItemsTable, refColumns: ['dayId']),
  ProjectArchiveTable(AppDatabase.continuityEntriesTable,
      pathColumns: ['imagePath']),
  ProjectArchiveTable(AppDatabase.remindersTable),
];

/// Resolves the ProDraft data root that holds `images/` and `scripts/`,
/// matching [ImageStorageService] and [PdfStorageService].
Future<Directory> prodraftRootDir() async {
  final docDir = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docDir.path, 'ProDraft'));
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// True for path values the storage services manage (relative paths under
/// the ProDraft root). HTTP URLs and legacy absolute paths are left alone
/// by both export and import, mirroring `ImageStorageService.delete`.
bool isManagedRelativePath(String storedPath) {
  return storedPath.isNotEmpty &&
      !storedPath.startsWith('http://') &&
      !storedPath.startsWith('https://') &&
      !p.isAbsolute(storedPath);
}
