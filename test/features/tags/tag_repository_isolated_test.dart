import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/tags/data/models/tag_category.dart';
import 'package:prodraft/features/tags/data/repository.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tag_repo_test');
  });

  tearDown(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('watchCategories seeds Cast/Location for a fresh project quickly',
      () async {
    final appDatabase = AppDatabase();
    // Force a specific path via reflection-free trick: just open directly.
    final dbPath = p.join(tempDir.path, 'prodraft.db');
    // AppDatabase always uses its own platform path resolution, so instead
    // drive the repository against a manually-opened Database of the same
    // schema to keep this test hermetic and fast.
    final db = await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: AppDatabase.databaseVersion,
        onCreate: AppDatabase.onCreateDb,
        onUpgrade: AppDatabase.onUpgradeDb,
      ),
    );
    await db.close();
    addTearDown(appDatabase.close);

    final repo = TagRepository(appDatabase: _FixedPathAppDatabase(dbPath));

    final categories = await repo
        .watchCategories('p1')
        .firstWhere((list) => list.isNotEmpty)
        .timeout(const Duration(seconds: 10));

    expect(categories.map((c) => c.kind), containsAll(<TagCategoryKind>[
      TagCategoryKind.cast,
      TagCategoryKind.location,
    ]));
  });
}

class _FixedPathAppDatabase extends AppDatabase {
  final String path;
  _FixedPathAppDatabase(this.path);

  @override
  Future<Database> get database => databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppDatabase.databaseVersion,
          onCreate: AppDatabase.onCreateDb,
          onUpgrade: AppDatabase.onUpgradeDb,
        ),
      );
}
