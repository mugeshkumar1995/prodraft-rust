@Timeout(Duration(minutes: 20))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/screenplay/data/repository.dart';
import 'package:prodraft/features/screenplay/services/screenplay_pdf_exporter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'screenplay_300_page_stress_test.dart'
    show countPdfPages, generateScreenplay;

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

/// Resident set size of this process, in MB.
double get _rssMb => ProcessInfo.currentRss / 1024 / 1024;

/// High-water mark of RSS since process start, in MB.
double get _maxRssMb => ProcessInfo.maxRss / 1024 / 1024;

String _f(double mb) => mb.toStringAsFixed(1).padLeft(7);

/// One measured phase of the pipeline.
class _Phase {
  _Phase(this.label, this.rssMb, this.deltaMb, this.millis);

  final String label;
  final double rssMb;
  final double deltaMb;
  final int millis;
}

/// Result of profiling one document size.
class _Profile {
  _Profile(this.scenes, this.pages, this.elements, this.characters,
      this.baselineMb, this.phases);

  final int scenes;
  final int pages;
  final int elements;
  final int characters;
  final double baselineMb;
  final List<_Phase> phases;

  double get peakMb => phases
      .map((p) => p.rssMb)
      .fold<double>(baselineMb, (a, b) => a > b ? a : b);
  double get costMb => peakMb - baselineMb;
}

void main() {
  late Directory tempDir;
  late AppDatabase appDatabase;
  late ScreenplayRepository repository;

  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('prodraft_mem');
    PathProviderPlatform.instance = _TempPathProvider(tempDir.path);
    appDatabase = AppDatabase();
    repository = ScreenplayRepository(appDatabase: appDatabase);
  });

  test('memory profile: 100 / 300 / 600 page screenplays', () async {
    final db = await appDatabase.database;

    // Scene counts calibrated against the 300-page stress test, which
    // converged on 462 scenes == 299 body pages (~1.54 scenes per page).
    const sizes = <int, int>{100: 154, 300: 462, 600: 924};

    // Warm the engine, sqlite, and the bundled Courier Prime fonts so their
    // one-time cost is not billed to the first document size.
    const warmProject = 'warm-project';
    await db.insert(AppDatabase.projectsTable, {
      'id': warmProject,
      'name': 'Warmup',
      'description': 'warmup',
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
    final warmDoc =
        await repository.getOrCreateDocument(warmProject, defaultTitle: 'Warm');
    final warmElements = generateScreenplay(
      sceneCount: 5,
      documentId: warmDoc.id,
      projectId: warmProject,
      idPrefix: 'warm-',
    );
    await repository.saveElements(document: warmDoc, elements: warmElements);
    await repository.fetchElements(warmDoc.id);
    await ScreenplayPdfExporter.build(
      title: warmDoc.title,
      elements: warmElements,
      author: 'Mugesh Kumar',
      copyrightYear: 2026,
    );

    final profiles = <_Profile>[];

    for (final entry in sizes.entries) {
      final targetPages = entry.key;
      final sceneCount = entry.value;
      final projectId = 'mem-project-$targetPages';

      await db.insert(AppDatabase.projectsTable, {
        'id': projectId,
        'name': 'Memory $targetPages',
        'description': 'memory profile',
        'createdAt': DateTime.now().millisecondsSinceEpoch,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });
      final document = await repository.getOrCreateDocument(
        projectId,
        defaultTitle: 'Memory $targetPages',
      );

      final baseline = _rssMb;
      final phases = <_Phase>[];
      var previous = baseline;

      Future<T> measure<T>(String label, Future<T> Function() body) async {
        final sw = Stopwatch()..start();
        final result = await body();
        sw.stop();
        final rss = _rssMb;
        phases.add(_Phase(label, rss, rss - previous, sw.elapsedMilliseconds));
        previous = rss;
        return result;
      }

      // 1. The in-memory document -- what the editor holds while you type.
      final elements = await measure(
        'build elements in memory',
        () async => generateScreenplay(
          sceneCount: sceneCount,
          documentId: document.id,
          projectId: projectId,
          idPrefix: 'mem$targetPages-',
        ),
      );

      // 2. Autosave.
      await measure('saveElements (autosave)', () async {
        await repository.saveElements(document: document, elements: elements);
      });

      // 3. Open -- a second full copy of the document lands in memory here.
      final loaded = await measure(
        'fetchElements (open)',
        () async => repository.fetchElements(document.id),
      );

      // 4. PDF export -- the heaviest single operation.
      final pdf = await measure(
        'PDF export',
        () async => ScreenplayPdfExporter.build(
          title: document.title,
          elements: loaded,
          author: 'Mugesh Kumar',
          copyrightYear: 2026,
        ),
      );

      final pages = countPdfPages(pdf) - 1;
      final characters =
          elements.fold<int>(0, (sum, e) => sum + e.content.length);

      profiles.add(_Profile(
        sceneCount,
        pages,
        elements.length,
        characters,
        baseline,
        phases,
      ));

      expect(loaded.length, elements.length);
      expect(pdf.lengthInBytes, greaterThan(0));
    }

    // --- report ------------------------------------------------------------

    final out = StringBuffer()
      ..writeln('\n=== SCREENPLAY MEMORY PROFILE ===')
      ..writeln('process: flutter_tester (Dart VM, JIT)   '
          'platform: ${Platform.operatingSystemVersion}');

    for (final profile in profiles) {
      out
        ..writeln('')
        ..writeln('--- ${profile.pages} pages / ${profile.scenes} scenes / '
            '${profile.elements} elements / ${profile.characters} chars ---')
        ..writeln('  phase                          RSS MB    delta      time')
        ..writeln('  baseline                      ${_f(profile.baselineMb)}'
            '        -         -');
      for (final phase in profile.phases) {
        final delta = phase.deltaMb >= 0
            ? '+${phase.deltaMb.toStringAsFixed(1)}'
            : phase.deltaMb.toStringAsFixed(1);
        out.writeln('  ${phase.label.padRight(28)}  ${_f(phase.rssMb)}'
            '  ${delta.padLeft(7)}  ${'${phase.millis} ms'.padLeft(8)}');
      }
      out.writeln('  peak ${_f(profile.peakMb)} MB   '
          'workload cost ${profile.costMb.toStringAsFixed(1)} MB   '
          '(${(profile.costMb * 1024 / profile.pages).toStringAsFixed(0)} KB/page)');
    }

    out
      ..writeln('')
      ..writeln('process max RSS across all three runs: '
          '${_maxRssMb.toStringAsFixed(1)} MB')
      ..writeln('=================================\n');

    // ignore: avoid_print
    print(out.toString());
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Windows sometimes holds the sqlite handle briefly; harmless.
    }
  });
}
