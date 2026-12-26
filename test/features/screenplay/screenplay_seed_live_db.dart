@Timeout(Duration(minutes: 15))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/screenplay/data/repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import 'screenplay_300_page_stress_test.dart' show generateScreenplay;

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('seed live database with a 300-page screenplay', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    PathProviderPlatform.instance = _RealDocsPathProvider();

    final appDatabase = AppDatabase();
    final repository = ScreenplayRepository(appDatabase: appDatabase);
    final db = await appDatabase.database;

    const projectName = 'Stress Test 300pp';

    // Idempotent: clear any previous run of this seeder.
    final existing = await db.query(
      AppDatabase.projectsTable,
      where: 'name = ?',
      whereArgs: [projectName],
    );
    for (final row in existing) {
      final id = row['id']! as String;
      await repository.deleteDocument(id);
      await db.delete(AppDatabase.projectsTable,
          where: 'id = ?', whereArgs: [id]);
      // ignore: avoid_print
      print('removed previous seed project $id');
    }

    final projectId = const Uuid().v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert(AppDatabase.projectsTable, {
      'id': projectId,
      'name': projectName,
      'description': '300-page generated screenplay for performance testing',
      'createdAt': now,
      'updatedAt': now,
    });

    final document = await repository.getOrCreateDocument(
      projectId,
      defaultTitle: 'The Three Hundred',
    );
    await repository.updateTitlePage(document,
        author: 'Mugesh Kumar', copyrightYear: 2026);

    // 462 scenes == 300 exported pages (calibrated by the stress test).
    final elements = generateScreenplay(
      sceneCount: 462,
      documentId: document.id,
      projectId: projectId,
    );

    final sw = Stopwatch()..start();
    await repository.saveElements(document: document, elements: elements);
    sw.stop();

    final count = await db.rawQuery(
      'SELECT COUNT(*) c FROM ${AppDatabase.screenplayElementsTable} '
      'WHERE documentId = ?',
      [document.id],
    );

    // ignore: avoid_print
    print('\n=== LIVE DB SEEDED ===');
    // ignore: avoid_print
    print('project:   $projectName ($projectId)');
    // ignore: avoid_print
    print('document:  ${document.id}');
    // ignore: avoid_print
    print('elements:  ${count.first['c']}');
    // ignore: avoid_print
    print('save time: ${(sw.elapsedMicroseconds / 1000).toStringAsFixed(0)} ms');
    // ignore: avoid_print
    print('======================\n');

    expect(count.first['c'], elements.length);
    await db.close();
  });
}
