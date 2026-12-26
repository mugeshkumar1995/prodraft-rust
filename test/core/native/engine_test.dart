import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prodraft/core/backup/project_archive_exporter.dart';
import 'package:prodraft/core/backup/project_archive_importer.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/core/native/engine.dart';
import 'package:prodraft/core/native/engine_images.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/screenplay/services/screenplay_spell_checker.dart';
import 'package:prodraft/features/tags/services/screenplay_parser.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryDatabase extends AppDatabase {
  _MemoryDatabase(this.db);

  final Database db;

  @override
  Future<Database> get database async => db;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const native = String.fromEnvironment('PRODRAFT_ENGINE') != '';

  setUpAll(() async {
    expect(await nativeReady, native);
  });

  test('suggestions match the shipped dictionary and ranking', () async {
    final dart = ScreenplayDictionary.fromSources(
      await File(ScreenplayDictionary.wordsAsset).readAsString(),
      await File(ScreenplayDictionary.commonAsset).readAsString(),
    );
    final actual = await ScreenplayDictionary.load();
    final words = [
      'definately',
      'recieve',
      'teh',
      'scne',
      'kitchn',
      'fone',
      'dont',
      'lightnig',
      'prodctoin',
      'thier',
      'liek',
      'accomodate',
      'xx',
      'o',
      for (var i = 10; i < dart.wordCount; i += 2003)
        '${dart.wordAt(i).substring(1)}x',
    ];
    for (final word in words) {
      expect(actual.suggest(word), dart.suggest(word), reason: word);
    }
  });

  test(
    'screenplay extraction preserves Dart order, duplicates and exclusions',
    () async {
      const text =
          "INT. JOE'S HOUSE - DAY\r\nEXT. Woods – sunset\n"
          'SAM (V.O.)\nHe grabs a RED KEY, not his TV.\n'
          'She runs to her BLUE CAR.\nSAM\nCUT TO\nFAY\n'
          "INT. JOE'S HOUSE - DAY\nThe RED KEY is missing.\n"
          'Ava picks up a WALKIE-TALKIE.\nFADE OUT\n1234';
      final expected = ScreenplayParser.parseText(text);
      final actual = await ScreenplayParser.breakdown(text);
      expect(actual.locations, expected.locations);
      expect(actual.characters, expected.characters);
      expect(actual.props, expected.props);
      final now = DateTime.now();
      ScreenplayElement block(ScreenplayElementType type, String content) =>
          ScreenplayElement(
            id: 'id',
            documentId: 'doc',
            projectId: 'p',
            type: type,
            content: content,
            orderIndex: 0,
            createdAt: now,
            updatedAt: now,
          );
      final parsed = await ScreenplayParser.breakdownElements([
        block(ScreenplayElementType.sceneHeading, 'INT. ship - DAY'),
        block(ScreenplayElementType.character, "Zoë (V.O.) (CONT'D)"),
        block(ScreenplayElementType.action, 'She finds the RED KEY.'),
        block(ScreenplayElementType.dialogue, 'The RED CAR?'),
      ]);
      expect(parsed.locations, ['SHIP']);
      expect(parsed.characters, ['ZOË']);
      expect(parsed.props, ['RED KEY']);
    },
  );

  test('paint PNG and PDF preview work across the export isolate', () async {
    final root = await Directory.systemTemp.createTemp('prodraft_png_');
    addTearDown(() => root.delete(recursive: true));
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0x80ff0000), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(32, 16);
    addTearDown(image.dispose);
    addTearDown(picture.dispose);
    final bytes = (await encodePaintImage(image))!;
    final path = p.join(root.path, 'panel.png');
    await File(path).writeAsBytes(bytes);
    final preview = await _thumbnail(path);
    final codec = await ui.instantiateImageCodec(preview);
    addTearDown(codec.dispose);
    final frame = (await codec.getNextFrame()).image;
    addTearDown(frame.dispose);
    expect(frame.width, native ? 12 : 32);
    expect(frame.height, native ? 6 : 16);
    final data = await frame.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    expect(data!.getUint8(0), 255);
    expect(data.getUint8(3), 128);
    expect(await File(path).readAsBytes(), bytes);
  });

  test('desktop backups restore with the existing importer', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    await AppDatabase.onCreateDb(db, AppDatabase.databaseVersion);
    final database = _MemoryDatabase(db);
    await db.insert('projects', {
      'id': 'p',
      'name': 'Rain',
      'description': 'Test',
      'createdAt': 1,
      'updatedAt': 2,
      'scriptPdfPath': 'scripts/p/script.pdf',
    });
    final root = await Directory.systemTemp.createTemp('prodraft_backup_');
    addTearDown(() => root.delete(recursive: true));
    final files = ['scripts/p/script.pdf', 'images/p/frames/café.png'];
    for (final relative in files) {
      final file = File(p.join(root.path, relative));
      await file.create(recursive: true);
      await file.writeAsString('contents of $relative');
    }
    final exporter = ProjectArchiveExporter(database, rootOverride: root);
    final importer = ProjectArchiveImporter(database, rootOverride: root);
    final Uint8List bytes;
    if (native) {
      final output = File(p.join(root.path, 'rain.prodraft'));
      await output.writeAsString('old backup');
      await exporter.saveTo('p', output.path);
      bytes = await output.readAsBytes();
    } else {
      bytes = await exporter.build('p');
    }
    final restored = await importer.import(bytes);
    expect(restored.projectId, isNot('p'));
    for (final relative in files) {
      final path = relative.replaceFirst('/p/', '/${restored.projectId}/');
      expect(
        await File(p.join(root.path, path)).readAsString(),
        'contents of $relative',
      );
    }
  });
}

// Keep the closure free of ui.Image and test framework objects.
Future<Uint8List> _thumbnail(String path) =>
    Isolate.run(() => pdfImageBytes(path, maxEdge: 12));
