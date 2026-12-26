import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/screenplay/data/repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryDatabase extends AppDatabase {
  _MemoryDatabase(this.db);

  final Database db;

  @override
  Future<Database> get database async => db;
}

void main() {
  test(
    'autosave only writes changed rows and preserves document order',
    () async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      addTearDown(db.close);
      await AppDatabase.onCreateDb(db, AppDatabase.databaseVersion);
      final repository = ScreenplayRepository(appDatabase: _MemoryDatabase(db));
      final doc = await repository.getOrCreateDocument(
        'p',
        defaultTitle: 'Rain',
      );
      final time = DateTime.now();
      final elements = List.generate(
        5000,
        (i) => ScreenplayElement(
          id: 'block-$i',
          documentId: doc.id,
          projectId: doc.projectId,
          type: ScreenplayElementType.action,
          content: 'Action $i',
          orderIndex: i,
          createdAt: time,
          updatedAt: time,
        ),
      );
      Future<void> save() =>
          repository.saveElements(document: doc, elements: elements);
      Future<int> writes() async =>
          (await db.rawQuery('SELECT total_changes() AS n')).single['n']!
              as int;

      await save();
      final before = await writes();
      elements[273] = elements[273].copyWith(content: 'One line changed');
      await save();
      // One changed element and the parent document timestamp.
      expect(await writes() - before, 2);
      final loaded = await repository.fetchElements(doc.id);
      expect(loaded[273].content, 'One line changed');

      await db.update(
        'screenplay_elements',
        {'content': 'other writer'},
        where: 'id = ?',
        whereArgs: ['block-0'],
      );
      await save();
      expect(
        (await repository.fetchElements(doc.id)).first.content,
        'Action 0',
      );

      elements
        ..removeRange(3, elements.length)
        ..insert(0, elements.removeLast())
        ..insert(1, elements.first.copyWith(id: 'split'));
      await save();
      final moved = await repository.fetchElements(doc.id);
      expect(moved.map((e) => e.orderIndex), [0, 1, 2, 3]);
      expect(moved.map((e) => e.id), elements.map((e) => e.id));

      elements.add(elements.first);
      await expectLater(save(), throwsArgumentError);
      expect((await repository.fetchElements(doc.id)).length, 4);

      elements.clear();
      await save();
      expect(await repository.fetchElements(doc.id), isEmpty);
    },
  );
}
