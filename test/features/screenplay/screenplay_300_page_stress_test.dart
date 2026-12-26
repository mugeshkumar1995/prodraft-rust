@Timeout(Duration(minutes: 20))
library;

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/screenplay/data/repository.dart';
import 'package:prodraft/features/screenplay/services/screenplay_pdf_exporter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Redirects `getApplicationDocumentsDirectory()` (used by AppDatabase on
/// Windows and by PdfExportService) at a throwaway directory so the real
/// production classes can run untouched under test.
class _TempPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TempPathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;

  @override
  Future<String?> getApplicationSupportPath() async => root;
}

// --- content generation ------------------------------------------------------

const _slugPrefixes = ['INT.', 'EXT.', 'INT./EXT.'];
const _locations = [
  'CAFE ARAKKONAM', 'ROOFTOP APARTMENT', 'MARINA BEACH', 'POLICE STATION',
  'RECORDING STUDIO', 'HOSPITAL CORRIDOR', 'RAILWAY PLATFORM', 'FILM SET',
  'ANJU\'S KITCHEN', 'DERELICT WAREHOUSE', 'COURTYARD', 'EDITING SUITE',
  'HIGHWAY DHABA', 'TEMPLE STEPS', 'SCHOOL CLASSROOM', 'BOAT JETTY',
];
const _times = ['DAY', 'NIGHT', 'CONTINUOUS', 'LATER', 'DAWN', 'DUSK'];
const _characters = [
  'ANJU', 'MUGESH', 'RAVI', 'PRIYA', 'THE DIRECTOR', 'KARTHIK',
  'MEERA', 'OLD MAN', 'ASSISTANT', 'DEVI',
];
const _transitions = ['CUT TO:', 'DISSOLVE TO:', 'SMASH CUT TO:', 'MATCH CUT TO:'];
const _parentheticals = [
  '(quietly)', '(without looking up)', '(beat)', '(laughing)',
  '(to himself)', '(overlapping)', '(in Tamil)',
];

const _actionSubjects = [
  'She', 'He', 'The camera', 'A stray dog', 'The rain', 'Someone offscreen',
  'The overhead fan', 'A cyclist', 'The crew', 'His reflection',
];
const _actionVerbs = [
  'drifts past', 'settles', 'hesitates', 'cuts across the frame',
  'refuses to move', 'answers', 'stalls', 'tips forward', 'holds still',
  'crosses the doorway',
];
const _actionTails = [
  'while the fluorescent tube stutters overhead',
  'and for a moment nothing in the room agrees on what happens next',
  'as the traffic outside swells and then gives up',
  'long enough that the silence starts to mean something',
  'before the door swings shut on its own weight',
  'until the sound of the generator swallows the rest of it',
  'and the tea goes cold on the counter between them',
];

const _dialogueLines = [
  'You said the same thing last monsoon and I believed you then too.',
  'It is not about the money. It was never about the money.',
  'Turn it off. Turn the whole thing off and let me think.',
  'Everyone on that set knew except me.',
  'I kept the tape. I kept every single one of them.',
  'Sit down. Please. Just for a minute, sit down.',
  'She is not coming back, and you keep laying out the second cup.',
  'If you walk out that door now, do not send anyone to explain it later.',
  'My father built this place with a loan he never finished paying.',
  'Tell me one true thing and I will stop asking.',
  'The light is going. We shoot now or we lose the day.',
  'I have read the script. That is not what happens in the script.',
];

/// Builds a screenplay of [sceneCount] scenes with realistic element mix and
/// varied line lengths (so the PDF layout engine does real work).
///
/// Element ids are `$idPrefix000000`, `$idPrefix000001`, ... Pass a distinct
/// [idPrefix] when seeding more than one document into the same database --
/// `screenplay_elements.id` is globally unique, not per-document.
List<ScreenplayElement> generateScreenplay({
  required int sceneCount,
  required String documentId,
  required String projectId,
  String idPrefix = 'el-',
}) {
  final rng = Random(20260731);
  final now = DateTime.now();
  final elements = <ScreenplayElement>[];
  var index = 0;

  void add(ScreenplayElementType type, String content) {
    elements.add(ScreenplayElement(
      id: '$idPrefix${index.toString().padLeft(6, '0')}',
      documentId: documentId,
      projectId: projectId,
      type: type,
      content: content,
      orderIndex: index,
      createdAt: now,
      updatedAt: now,
    ));
    index++;
  }

  String pick(List<String> from) => from[rng.nextInt(from.length)];

  String actionParagraph() {
    final sentences = 1 + rng.nextInt(3);
    final buffer = StringBuffer();
    for (var i = 0; i < sentences; i++) {
      if (i > 0) buffer.write(' ');
      buffer
        ..write(pick(_actionSubjects))
        ..write(' ')
        ..write(pick(_actionVerbs))
        ..write(' ')
        ..write(pick(_actionTails))
        ..write('.');
    }
    return buffer.toString();
  }

  String speech() {
    final lines = 1 + rng.nextInt(2);
    final buffer = StringBuffer();
    for (var i = 0; i < lines; i++) {
      if (i > 0) buffer.write(' ');
      buffer.write(pick(_dialogueLines));
    }
    return buffer.toString();
  }

  for (var scene = 0; scene < sceneCount; scene++) {
    add(ScreenplayElementType.sceneHeading,
        '${pick(_slugPrefixes)} ${pick(_locations)} - ${pick(_times)}');
    add(ScreenplayElementType.action, actionParagraph());

    final exchanges = 2 + rng.nextInt(4);
    for (var e = 0; e < exchanges; e++) {
      add(ScreenplayElementType.character, pick(_characters));
      if (rng.nextInt(4) == 0) {
        add(ScreenplayElementType.parenthetical, pick(_parentheticals));
      }
      add(ScreenplayElementType.dialogue, speech());
      if (rng.nextInt(3) == 0) {
        add(ScreenplayElementType.action, actionParagraph());
      }
    }

    if (rng.nextInt(3) == 0) {
      add(ScreenplayElementType.transition, pick(_transitions));
    }
  }

  return elements;
}

/// Counts page objects in the produced PDF.
int countPdfPages(Uint8List bytes) {
  final text = String.fromCharCodes(bytes);
  final matches = RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(text);
  return matches.length;
}

String _ms(int micros) => '${(micros / 1000).toStringAsFixed(0)} ms';

void main() {
  late Directory tempDir;
  late AppDatabase appDatabase;
  late ScreenplayRepository repository;

  // rootBundle (bundled Courier Prime fonts) needs the services binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('prodraft_stress');
    PathProviderPlatform.instance = _TempPathProvider(tempDir.path);
    appDatabase = AppDatabase();
    repository = ScreenplayRepository(appDatabase: appDatabase);
  });

  test('300-page screenplay: save, reload, and export', () async {
    const projectId = 'stress-project';
    final db = await appDatabase.database;
    await db.insert(AppDatabase.projectsTable, {
      'id': projectId,
      'name': 'Stress Test 300pp',
      'description': 'Generated 300-page screenplay',
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });

    final document = await repository.getOrCreateDocument(
      projectId,
      defaultTitle: 'The Three Hundred',
    );

    // Calibrate scene count against real exported page count.
    const targetPages = 300;
    var sceneCount = 240;
    List<ScreenplayElement> elements;
    Uint8List bytes;
    var pages = 0;

    for (var attempt = 1; attempt <= 4; attempt++) {
      elements = generateScreenplay(
        sceneCount: sceneCount,
        documentId: document.id,
        projectId: projectId,
      );
      bytes = await ScreenplayPdfExporter.build(
        title: document.title,
        elements: elements,
        author: 'Mugesh Kumar',
        copyrightYear: 2026,
      );
      pages = countPdfPages(bytes) - 1; // exclude the title page
      // ignore: avoid_print
      print('calibration $attempt: $sceneCount scenes -> $pages body pages');
      if ((pages - targetPages).abs() <= 2) break;
      sceneCount = (sceneCount * targetPages / pages).round();
    }

    expect(pages, closeTo(targetPages, 3),
        reason: 'calibration failed to converge on 300 pages');

    elements = generateScreenplay(
      sceneCount: sceneCount,
      documentId: document.id,
      projectId: projectId,
    );

    // ignore: avoid_print
    print('\n=== 300-PAGE SCREENPLAY STRESS TEST ===');
    // ignore: avoid_print
    print('scenes: $sceneCount   elements: ${elements.length}   '
        'characters: ${elements.fold<int>(0, (s, e) => s + e.content.length)}');

    // 1. Autosave path (full replace in one transaction).
    var sw = Stopwatch()..start();
    await repository.saveElements(document: document, elements: elements);
    sw.stop();
    // ignore: avoid_print
    print('saveElements (autosave):  ${_ms(sw.elapsedMicroseconds)}');

    // 2. Second save -- what every debounced keystroke pays once warm.
    sw = Stopwatch()..start();
    await repository.saveElements(document: document, elements: elements);
    sw.stop();
    // ignore: avoid_print
    print('saveElements (re-save):   ${_ms(sw.elapsedMicroseconds)}');

    // 3. Load path (what the editor pays on open).
    sw = Stopwatch()..start();
    final loaded = await repository.fetchElements(document.id);
    sw.stop();
    // ignore: avoid_print
    print('fetchElements (open):     ${_ms(sw.elapsedMicroseconds)}');
    expect(loaded.length, elements.length);
    expect(loaded.first.content, elements.first.content);
    expect(loaded.last.content, elements.last.content);
    for (var i = 0; i < loaded.length; i++) {
      if (loaded[i].orderIndex != i) {
        fail('order corrupted at $i');
      }
    }

    // 4. Export path, from the elements actually read back out of the DB.
    sw = Stopwatch()..start();
    final pdf = await ScreenplayPdfExporter.build(
      title: document.title,
      elements: loaded,
      author: 'Mugesh Kumar',
      copyrightYear: 2026,
    );
    sw.stop();
    final exportMicros = sw.elapsedMicroseconds;
    final pdfPages = countPdfPages(pdf);
    // ignore: avoid_print
    print('PDF build:                ${_ms(exportMicros)}');
    // ignore: avoid_print
    print('PDF pages:                $pdfPages (1 title + ${pdfPages - 1} body)');
    // ignore: avoid_print
    print('PDF size:                 '
        '${(pdf.lengthInBytes / 1024 / 1024).toStringAsFixed(2)} MB');

    // 5. Write it out where a human can open it.
    final outDir = Directory(p.join(
      Platform.environment['USERPROFILE'] ?? tempDir.path,
      'Documents',
      'ProDraft',
      'exports',
    ));
    await outDir.create(recursive: true);
    final outFile = File(p.join(outDir.path, 'stress-300-page-screenplay.pdf'));
    await outFile.writeAsBytes(pdf, flush: true);
    // ignore: avoid_print
    print('written to:               ${outFile.path}');
    // ignore: avoid_print
    print('=======================================\n');

    expect(pdfPages - 1, closeTo(300, 3));
    expect(await outFile.length(), pdf.lengthInBytes);
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Windows sometimes holds the sqlite handle briefly; harmless.
    }
  });
}
