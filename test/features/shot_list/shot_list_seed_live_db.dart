@Timeout(Duration(minutes: 20))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/shot_list/data/models/option_value.dart';
import 'package:prodraft/features/shot_list/data/option_repository.dart';
import 'package:prodraft/features/shot_list/data/repository.dart';
import 'package:prodraft/features/shot_list/services/shot_gallery_pdf_exporter.dart';
import 'package:prodraft/features/shot_list/services/shot_list_data_exporter.dart';
import 'package:prodraft/features/shot_list/services/shot_list_pdf_exporter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../screenplay/screenplay_300_page_stress_test.dart'
    show generateScreenplay;
import 'shot_list_300_page_stress_test.dart'
    show generateShots, groupByScene, parseScenes;

/// Points path_provider at the REAL user Documents folder so AppDatabase
/// opens the live prodraft.db. Only run with the app closed.
class _RealDocsPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  @override
  Future<String?> getApplicationDocumentsPath() async =>
      r'C:\Users\mugeshkumar\Documents';

  @override
  Future<String?> getTemporaryPath() async => Directory.systemTemp.path;

  @override
  Future<String?> getApplicationSupportPath() async =>
      r'C:\Users\mugeshkumar\Documents';
}

/// The project the screenplay seeder creates; the shots below hang off the
/// same one so the 300-page script and its shot list stay together.
const _projectName = 'Stress Test 300pp';

/// 462 scenes == the calibrated 300 exported pages.
const _sceneCount = 462;

String _ms(int micros) => '${(micros / 1000).toStringAsFixed(0)} ms';
String _kb(int bytes) => '${(bytes / 1024).toStringAsFixed(0)} KB';

int _countPdfPages(Uint8List bytes) {
  final text = String.fromCharCodes(bytes);
  return RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(text).length;
}

void main() {
  // rootBundle (bundled Courier Prime fonts) needs the services binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  test('seed the live database with a 2000-shot list and export every format',
      () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    PathProviderPlatform.instance = _RealDocsPathProvider();

    final appDatabase = AppDatabase();
    final repository = ShotListRepository(
      appDatabase: appDatabase,
      logger: Logger(level: Level.off),
    );
    final optionRepository = OptionRepository(
      appDatabase: appDatabase,
      logger: Logger(level: Level.off),
    );
    final db = await appDatabase.database;

    // Reuse the screenplay seeder's project if it's there, otherwise make one
    // so this seeder stands on its own.
    final existing = await db.query(
      AppDatabase.projectsTable,
      where: 'name = ?',
      whereArgs: [_projectName],
      orderBy: 'createdAt DESC',
      limit: 1,
    );

    final String projectId;
    if (existing.isEmpty) {
      projectId = const Uuid().v4();
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.insert(AppDatabase.projectsTable, {
        'id': projectId,
        'name': _projectName,
        'description': '300-page generated screenplay for performance testing',
        'createdAt': now,
        'updatedAt': now,
      });
      // ignore: avoid_print
      print('created project $projectId');
    } else {
      projectId = existing.first['id']! as String;
      // ignore: avoid_print
      print('reusing project $projectId');
    }

    // Idempotent: drop whatever a previous run of this seeder left behind.
    final removed = await db.delete(
      AppDatabase.shotsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
    if (removed > 0) {
      // ignore: avoid_print
      print('removed $removed shots from a previous seed');
    }

    // Same 300-page script the screenplay seeder writes, so the shots carry
    // its real scene numbers, locations, cast, and action lines.
    final scenes = parseScenes(generateScreenplay(
      sceneCount: _sceneCount,
      documentId: 'seed-doc',
      projectId: projectId,
    ));
    final shots = generateShots(scenes: scenes, projectId: projectId);

    // ignore: avoid_print
    print('\n=== SEEDING LIVE DB ===');
    // ignore: avoid_print
    print('project:  $_projectName ($projectId)');
    // ignore: avoid_print
    print('scenes:   ${scenes.length}   shots: ${shots.length}');

    // Batched import: one transaction, one stream emission.
    var sw = Stopwatch()..start();
    final created = await repository.createShots(shots);
    sw.stop();
    final batchMicros = sw.elapsedMicroseconds;
    // ignore: avoid_print
    print('createShots (batched):    ${_ms(batchMicros)} for '
        '${created.length} shots '
        '(${(batchMicros / created.length / 1000).toStringAsFixed(2)} ms/shot)');

    final count = await db.rawQuery(
      'SELECT COUNT(*) c FROM ${AppDatabase.shotsTable} WHERE projectId = ?',
      [projectId],
    );
    expect(count.first['c'], shots.length);

    // Read it back the way the shot list screen does.
    sw = Stopwatch()..start();
    final loaded = await repository.fetchShotsByProject(projectId);
    sw.stop();
    // ignore: avoid_print
    print('fetchShotsByProject:      ${_ms(sw.elapsedMicroseconds)}');
    expect(loaded.length, shots.length);

    Future<List<OptionValue>> seedOptions(OptionField field) =>
        optionRepository.watchValues(projectId, field).first;

    final options = ShotOptionLookups(
      shotSize: await seedOptions(OptionField.shotSize),
      shotType: await seedOptions(OptionField.shotType),
      movement: await seedOptions(OptionField.movement),
      status: await seedOptions(OptionField.status),
    );

    final grouped = groupByScene(loaded);
    expect(grouped.length, scenes.length);

    final outDir = Directory(p.join(
      r'C:\Users\mugeshkumar\Documents',
      'ProDraft',
      'exports',
    ));
    await outDir.create(recursive: true);

    Future<void> write(String filename, Uint8List bytes, int micros,
        [String extra = '']) async {
      final file = File(p.join(outDir.path, filename));
      await file.writeAsBytes(bytes, flush: true);
      expect(await file.length(), bytes.lengthInBytes);
      // ignore: avoid_print
      print('${filename.padRight(34)} ${_ms(micros).padLeft(8)}  '
          '${_kb(bytes.lengthInBytes).padLeft(9)}  $extra');
    }

    // ignore: avoid_print
    print('\n-- exports (every format the shot list offers) --');

    // CSV, every column.
    sw = Stopwatch()..start();
    final csvAll = ShotListDataExporter.buildCsv(
      shotsByScene: grouped,
      options: options,
    );
    sw.stop();
    await write('stress-300-shot-list-all-columns.csv', csvAll,
        sw.elapsedMicroseconds, '${ShotExportColumn.values.length} columns');

    // CSV, the narrower column subset the picker defaults to for PDFs --
    // proves the column-selection path too.
    sw = Stopwatch()..start();
    final csvSubset = ShotListDataExporter.buildCsv(
      shotsByScene: grouped,
      options: options,
      columns: kDefaultShotPdfColumns,
    );
    sw.stop();
    await write('stress-300-shot-list-subset.csv', csvSubset,
        sw.elapsedMicroseconds, '${kDefaultShotPdfColumns.length} columns');

    sw = Stopwatch()..start();
    final excel = ShotListDataExporter.buildExcel(
      shotsByScene: grouped,
      options: options,
    );
    sw.stop();
    await write('stress-300-shot-list.xlsx', excel, sw.elapsedMicroseconds);

    sw = Stopwatch()..start();
    final json = ShotListDataExporter.buildJson(
      projectName: _projectName,
      shotsByScene: grouped,
      options: options,
    );
    sw.stop();
    await write('stress-300-shot-list.json', json, sw.elapsedMicroseconds);

    // Table PDF, default columns, no image column.
    sw = Stopwatch()..start();
    final tablePdf = await ShotListPdfExporter.build(
      projectName: _projectName,
      shotsByScene: grouped,
      options: options,
      includeImage: false,
    );
    sw.stop();
    await write('stress-300-shot-list.pdf', tablePdf, sw.elapsedMicroseconds,
        '${_countPdfPages(tablePdf)} pages');

    // Table PDF with the image column on (no reference images on these
    // shots, so this measures the empty-thumbnail path).
    sw = Stopwatch()..start();
    final tablePdfImages = await ShotListPdfExporter.build(
      projectName: _projectName,
      shotsByScene: grouped,
      options: options,
    );
    sw.stop();
    await write('stress-300-shot-list-with-image-column.pdf', tablePdfImages,
        sw.elapsedMicroseconds, '${_countPdfPages(tablePdfImages)} pages');

    // Gallery PDF -- the card-grid layout the Gallery view exports.
    sw = Stopwatch()..start();
    final galleryPdf = await ShotGalleryPdfExporter.build(
      projectName: _projectName,
      shotsByScene: grouped,
      shotSizeOptions: options.shotSize,
    );
    sw.stop();
    await write('stress-300-shot-gallery.pdf', galleryPdf,
        sw.elapsedMicroseconds, '${_countPdfPages(galleryPdf)} pages');

    // ignore: avoid_print
    print('\nwritten to: ${outDir.path}');
    // ignore: avoid_print
    print('=======================\n');

    // Sanity: the seeded rows survive a round trip in scene/order.
    for (final entry in grouped.entries) {
      final indexes = entry.value.map((s) => s.orderIndex).toList();
      expect(indexes, List.generate(indexes.length, (i) => i),
          reason: 'order corrupted in scene ${entry.key}');
    }
    expect(_countPdfPages(tablePdf), greaterThan(0));
    expect(_countPdfPages(galleryPdf), greaterThan(0));

    await db.close();
  });
}
