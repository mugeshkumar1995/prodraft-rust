import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/story/data/repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// AppDatabase that opens an in-memory database (skips path_provider).
class _InMemoryAppDatabase extends AppDatabase {
  Database? _db;

  @override
  Future<Database> get database async {
    _db ??= await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.databaseVersion,
        onCreate: AppDatabase.onCreateDb,
        onUpgrade: AppDatabase.onUpgradeDb,
      ),
    );
    return _db!;
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late _InMemoryAppDatabase appDatabase;
  late StoryRepository repository;

  setUp(() {
    appDatabase = _InMemoryAppDatabase();
    repository = StoryRepository(appDatabase: appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('a project with no story page reads back empty and unsaved', () async {
    final document = await repository.fetchDocument('p1');

    expect(document.body, '');
    expect(document.isUnsaved, isTrue);
  });

  test('saveBody writes the page and marks it saved', () async {
    await repository.saveBody('p1', 'She leaves first. He pays for both.');

    final document = await repository.fetchDocument('p1');
    expect(document.body, 'She leaves first. He pays for both.');
    expect(document.isUnsaved, isFalse);
  });

  test('saving repeatedly replaces the page instead of accumulating rows',
      () async {
    await repository.saveBody('p1', 'first pass');
    await repository.saveBody('p1', 'second pass');
    await repository.saveBody('p1', 'third pass');

    final document = await repository.fetchDocument('p1');
    expect(document.body, 'third pass');

    final db = await appDatabase.database;
    final rows = await db.query(AppDatabase.storyDocumentsTable);
    expect(rows, hasLength(1));
  });

  test('pages are scoped per project', () async {
    await repository.saveBody('p1', 'project one story');
    await repository.saveBody('p2', 'project two story');

    expect((await repository.fetchDocument('p1')).body, 'project one story');
    expect((await repository.fetchDocument('p2')).body, 'project two story');
  });

  test('clearing the text is a real save, not a reset to unsaved', () async {
    await repository.saveBody('p1', 'something');
    await repository.saveBody('p1', '');

    final document = await repository.fetchDocument('p1');
    expect(document.body, '');
    expect(document.isUnsaved, isFalse);
  });

  test('watchDocument emits the stored page, then each save', () async {
    await repository.saveBody('p1', 'opening line');

    final seen = <String>[];
    final subscription =
        repository.watchDocument('p1').listen((doc) => seen.add(doc.body));

    await Future<void>.delayed(const Duration(milliseconds: 50));
    await repository.saveBody('p1', 'revised line');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    await subscription.cancel();
    expect(seen, ['opening line', 'revised line']);
  });
}
