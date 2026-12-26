@Timeout(Duration(minutes: 20))
library;

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:prodraft/core/database/app_database.dart';
import 'package:prodraft/features/schedule/data/models/schedule_enums.dart';
import 'package:prodraft/features/screenplay/data/models/screenplay_element.dart';
import 'package:prodraft/features/shot_list/data/models/option_value.dart';
import 'package:prodraft/features/shot_list/data/models/shot.dart';
import 'package:prodraft/features/shot_list/data/option_repository.dart';
import 'package:prodraft/features/shot_list/data/repository.dart';
import 'package:prodraft/features/shot_list/services/shot_list_data_exporter.dart';
import 'package:prodraft/features/shot_list/services/shot_list_pdf_exporter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../screenplay/screenplay_300_page_stress_test.dart'
    show generateScreenplay;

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

// --- shot generation ---------------------------------------------------------

/// 462 scenes == the calibrated 300 exported pages of the screenplay stress
/// test, so both stress tests describe the same production.
const _sceneCount = 462;

const _shotSizes = [
  'wideShot', 'mediumShot', 'closeUp', 'extremeCloseUp', 'twoShot',
  'overTheShoulder', 'pov', 'establishing', 'insert',
];
const _cameraAngles = [
  'eyeLevel', 'highAngle', 'lowAngle', 'birdsEye', 'dutchAngle',
];
const _cameraMovements = [
  'static', 'pan', 'tilt', 'dolly', 'tracking', 'handheld', 'crane', 'drone',
  'zoom',
];
const _statuses = [
  'planned', 'scheduled', 'shot', 'needsReshoot', 'editApproved',
];
const _equipment = [
  'ARRI Alexa Mini', '35mm prime', '85mm prime', '24-70mm zoom', 'Ronin gimbal',
  'Dana dolly', 'C-stand kit', 'Aputure 600d', 'Bounce board', 'Slider',
  'Shotgun mic', 'Lav pack', 'Drone', 'Steadicam vest', 'Matte box',
];
const _shotNotes = [
  'Rehearse the cross before the first take, the doorway is tight.',
  'Golden hour only -- do not schedule this after 5pm.',
  'Practical lamp needs a dimmer, it clips on camera.',
  'Coverage for the argument; keep both eyelines available.',
  'Insert can be picked up on the second unit day if we run long.',
  'Watch the boom in the mirror on the left of frame.',
  null,
  null,
];

/// One scene lifted out of the generated 300-page screenplay: the slugline's
/// location and time, plus who speaks in it and what the action lines say.
class SceneSource {
  SceneSource(this.number, this.location, this.intExt, this.dayNight);

  final String number;
  final String location;
  final IntExt intExt;
  final DayNight dayNight;
  final List<String> characters = [];
  final List<String> actions = [];
}

/// Walks the generated screenplay and pulls out one [SceneSource] per scene
/// heading, so the shots below describe the same locations, cast, and action
/// as the 300-page script.
List<SceneSource> parseScenes(List<ScreenplayElement> elements) {
  final scenes = <SceneSource>[];

  for (final element in elements) {
    switch (element.type) {
      case ScreenplayElementType.sceneHeading:
        final slug = element.content;
        final intExt = slug.startsWith('INT./EXT.')
            ? IntExt.interiorExterior
            : slug.startsWith('EXT.')
                ? IntExt.exterior
                : IntExt.interior;
        final body = slug.replaceFirst(RegExp(r'^(INT\./EXT\.|INT\.|EXT\.)\s*'), '');
        final dashIndex = body.lastIndexOf(' - ');
        final location = dashIndex == -1 ? body : body.substring(0, dashIndex);
        final time = dashIndex == -1 ? 'DAY' : body.substring(dashIndex + 3);
        final dayNight = switch (time) {
          'NIGHT' => DayNight.night,
          'DAWN' => DayNight.dawn,
          'DUSK' => DayNight.dusk,
          _ => DayNight.day,
        };
        scenes.add(SceneSource(
          '${scenes.length + 1}',
          location.trim(),
          intExt,
          dayNight,
        ));
      case ScreenplayElementType.character:
        if (scenes.isNotEmpty &&
            !scenes.last.characters.contains(element.content)) {
          scenes.last.characters.add(element.content);
        }
      case ScreenplayElementType.action:
        if (scenes.isNotEmpty) {
          scenes.last.actions.add(element.content);
        }
      default:
        break;
    }
  }

  return scenes;
}

/// Builds a full shot list for [scenes]: 3-6 shots per scene, each carrying
/// the scene's real location/cast plus a realistic spread of sizes, angles,
/// movements, gear, and timings.
///
/// Ids are left empty -- [ShotListRepository.createShot] assigns a UUID, which
/// is exactly the path the "Add Shot" button takes.
List<Shot> generateShots({
  required List<SceneSource> scenes,
  required String projectId,
}) {
  final rng = Random(20260803);
  final now = DateTime.now();
  final shots = <Shot>[];

  String pick(List<String> from) => from[rng.nextInt(from.length)];

  for (final scene in scenes) {
    final count = 3 + rng.nextInt(4);
    for (var i = 0; i < count; i++) {
      final action = scene.actions.isEmpty
          ? 'Coverage of the scene.'
          : scene.actions[rng.nextInt(scene.actions.length)];
      final cast = <String>[];
      if (scene.characters.isNotEmpty) {
        final castSize = 1 + rng.nextInt(min(3, scene.characters.length));
        for (var c = 0; c < castSize; c++) {
          final name = scene.characters[rng.nextInt(scene.characters.length)];
          if (!cast.contains(name)) {
            cast.add(name);
          }
        }
      }
      final gear = <String>[];
      final gearCount = 1 + rng.nextInt(3);
      for (var g = 0; g < gearCount; g++) {
        final item = pick(_equipment);
        if (!gear.contains(item)) {
          gear.add(item);
        }
      }

      shots.add(Shot(
        id: '',
        projectId: projectId,
        sceneNumber: scene.number,
        shotNumber: i + 1,
        shotType: pick(_shotSizes),
        cameraAngle: pick(_cameraAngles),
        cameraMovement: pick(_cameraMovements),
        description: action,
        location: scene.location,
        characters: cast,
        equipment: gear,
        estimatedDuration: 3 + rng.nextInt(120),
        status: pick(_statuses),
        notes: _shotNotes[rng.nextInt(_shotNotes.length)],
        dayNumber: 1 + (shots.length ~/ 40),
        intExt: scene.intExt,
        dayNight: scene.dayNight,
        soundRequired: rng.nextInt(5) != 0,
        setupTimeMinutes: 5 + rng.nextInt(40),
        setupTimeExtraSeconds: rng.nextInt(60),
        shootTimeMinutes: 5 + rng.nextInt(50),
        shootTimeExtraSeconds: rng.nextInt(60),
        orderIndex: i,
        priority: rng.nextInt(3) == 0 ? 1 + rng.nextInt(3) : null,
        createdAt: now,
        updatedAt: now,
      ));
    }
  }

  return shots;
}

/// Same grouping `shotsBySceneProvider` performs before every export.
Map<String, List<Shot>> groupByScene(List<Shot> shots) {
  final grouped = <String, List<Shot>>{};
  for (final shot in shots) {
    grouped.putIfAbsent(shot.sceneNumber, () => []).add(shot);
  }
  return grouped;
}

int _countPdfPages(Uint8List bytes) {
  final text = String.fromCharCodes(bytes);
  return RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(text).length;
}

String _ms(int micros) => '${(micros / 1000).toStringAsFixed(0)} ms';

void main() {
  late Directory tempDir;
  late AppDatabase appDatabase;
  late ShotListRepository repository;
  late OptionRepository optionRepository;

  // rootBundle (bundled Courier Prime fonts) needs the services binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('prodraft_shot_stress');
    PathProviderPlatform.instance = _TempPathProvider(tempDir.path);
    appDatabase = AppDatabase();
    // Silent logger: the repository logs one boxed, stack-traced line per
    // write, which would bury the report under 2000 log frames. Its cost is
    // measured separately below instead of polluting every timing.
    repository = ShotListRepository(
      appDatabase: appDatabase,
      logger: Logger(level: Level.off),
    );
    optionRepository = OptionRepository(
      appDatabase: appDatabase,
      logger: Logger(level: Level.off),
    );
  });

  test('shot list at 300-page scale: add, load, edit, reorder, export',
      () async {
    const projectId = 'shot-stress-project';
    final db = await appDatabase.database;
    await db.insert(AppDatabase.projectsTable, {
      'id': projectId,
      'name': 'Stress Test 300pp',
      'description': 'Shot list for the generated 300-page screenplay',
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });

    // Same script the screenplay stress test measures, so the shot list
    // covers the same 462 scenes / 300 pages.
    final elements = generateScreenplay(
      sceneCount: _sceneCount,
      documentId: 'shot-stress-doc',
      projectId: projectId,
    );
    final scenes = parseScenes(elements);
    expect(scenes.length, _sceneCount);

    final shots = generateShots(scenes: scenes, projectId: projectId);

    // ignore: avoid_print
    print('\n=== SHOT LIST STRESS TEST (300-page project) ===');
    // ignore: avoid_print
    print('scenes: ${scenes.length}   shots: ${shots.length}   '
        'avg ${(shots.length / scenes.length).toStringAsFixed(1)} shots/scene');

    // Seed the Status/Shot Size/Shot Type/Movement master lists the way the
    // UI does (first watch of a project seeds the built-in defaults).
    Future<List<OptionValue>> seed(OptionField field) =>
        optionRepository.watchValues(projectId, field).first;

    final options = ShotOptionLookups(
      shotSize: await seed(OptionField.shotSize),
      shotType: await seed(OptionField.shotType),
      movement: await seed(OptionField.movement),
      status: await seed(OptionField.status),
    );

    // A live subscriber, because that is what the shot list screen is: every
    // createShot re-queries the whole project and pushes it down this stream.
    var emissions = 0;
    final subscription =
        repository.watchShotsByProject(projectId).listen((_) => emissions++);

    // 1. Add Shot, one row at a time -- the button the user actually presses.
    final perShotMicros = <int>[];
    final addSw = Stopwatch()..start();
    for (final shot in shots) {
      final one = Stopwatch()..start();
      await repository.createShot(shot);
      perShotMicros.add(one.elapsedMicroseconds);
    }
    addSw.stop();

    double avgOf(Iterable<int> micros) =>
        micros.reduce((a, b) => a + b) / micros.length / 1000;

    final firstHundred = avgOf(perShotMicros.take(100));
    final lastHundred = avgOf(perShotMicros.skip(perShotMicros.length - 100));
    final slowest = perShotMicros.reduce(max);

    // ignore: avoid_print
    print('\n-- add shot (createShot, one per press) --');
    // ignore: avoid_print
    print('total for ${shots.length} shots: ${_ms(addSw.elapsedMicroseconds)}');
    // ignore: avoid_print
    print('avg first 100 adds:       ${firstHundred.toStringAsFixed(1)} ms');
    // ignore: avoid_print
    print('avg last 100 adds:        ${lastHundred.toStringAsFixed(1)} ms');
    // ignore: avoid_print
    print('slowest single add:       ${_ms(slowest)}');
    // ignore: avoid_print
    print('stream emissions:         $emissions');

    // 1b. How much of that per-add cost is the repository's own logging
    // (one boxed line with a captured stack trace per write)? Same 25 shots,
    // once through the default Logger and once silenced, at full scale.
    final loud = ShotListRepository(appDatabase: appDatabase);
    final probe =
        generateShots(scenes: scenes.take(20).toList(), projectId: projectId);
    expect(probe.length, greaterThanOrEqualTo(50),
        reason: 'probe needs 25 logged + 25 silent adds');
    final probeIds = <String>[];

    var loudMicros = 0;
    for (final shot in probe.sublist(0, 25)) {
      final one = Stopwatch()..start();
      probeIds.add((await loud.createShot(shot)).id);
      loudMicros += one.elapsedMicroseconds;
    }
    var quietMicros = 0;
    for (final shot in probe.sublist(25, 50)) {
      final one = Stopwatch()..start();
      probeIds.add((await repository.createShot(shot)).id);
      quietMicros += one.elapsedMicroseconds;
    }
    for (final id in probeIds) {
      await repository.deleteShot(projectId, id);
    }
    // ignore: avoid_print
    print('avg add w/ logging:       '
        '${(loudMicros / 25 / 1000).toStringAsFixed(1)} ms');
    // ignore: avoid_print
    print('avg add w/o logging:      '
        '${(quietMicros / 25 / 1000).toStringAsFixed(1)} ms');

    // 2. Opening the shot list at full scale.
    var sw = Stopwatch()..start();
    final loaded = await repository.fetchShotsByProject(projectId);
    sw.stop();
    // ignore: avoid_print
    print('\n-- read paths --');
    // ignore: avoid_print
    print('fetchShotsByProject:      ${_ms(sw.elapsedMicroseconds)}');
    expect(loaded.length, shots.length);

    sw = Stopwatch()..start();
    final byStatus = await repository.fetchShotsByStatus(projectId, 'planned');
    sw.stop();
    // ignore: avoid_print
    print('fetchShotsByStatus:       ${_ms(sw.elapsedMicroseconds)} '
        '(${byStatus.length} rows)');

    sw = Stopwatch()..start();
    final byDay = await repository.fetchShotsByDay(projectId, 7);
    sw.stop();
    // ignore: avoid_print
    print('fetchShotsByDay:          ${_ms(sw.elapsedMicroseconds)} '
        '(${byDay.length} rows)');

    // 3. Editing a single shot at full scale (inline editor save).
    sw = Stopwatch()..start();
    await repository.updateShot(
      loaded[loaded.length ~/ 2].copyWith(description: 'Edited under load.'),
    );
    sw.stop();
    // ignore: avoid_print
    print('\n-- write paths at full scale --');
    // ignore: avoid_print
    print('updateShot (1 row):       ${_ms(sw.elapsedMicroseconds)}');

    sw = Stopwatch()..start();
    final duplicate = await repository.duplicateShot(loaded.last);
    sw.stop();
    // ignore: avoid_print
    print('duplicateShot:            ${_ms(sw.elapsedMicroseconds)}');

    sw = Stopwatch()..start();
    await repository.deleteShot(projectId, duplicate.id);
    sw.stop();
    // ignore: avoid_print
    print('deleteShot:               ${_ms(sw.elapsedMicroseconds)}');

    // 4. Drag-to-reorder, worst case: every shot's index rewritten.
    final reorder = {
      for (var i = 0; i < loaded.length; i++)
        loaded[i].id: loaded.length - 1 - i,
    };
    sw = Stopwatch()..start();
    await repository.reorderShots(projectId, reorder);
    sw.stop();
    // ignore: avoid_print
    print('reorderShots (${reorder.length} rows): '
        '${_ms(sw.elapsedMicroseconds)}');

    // Restore the natural order so the exports below read sensibly.
    await repository.reorderShots(
      projectId,
      {for (final shot in loaded) shot.id: shot.orderIndex},
    );

    final current = await repository.fetchShotsByProject(projectId);

    // 5. Grouping -- recomputed by shotsBySceneProvider on every rebuild.
    sw = Stopwatch()..start();
    final grouped = groupByScene(current);
    sw.stop();
    // ignore: avoid_print
    print('\n-- derived data --');
    // ignore: avoid_print
    print('groupByScene:             ${_ms(sw.elapsedMicroseconds)} '
        '(${grouped.length} scenes)');
    expect(grouped.length, scenes.length);

    sw = Stopwatch()..start();
    final totalDuration = ShotListRepository.calculateTotalDuration(current);
    final locations = ShotListRepository.getUniqueLocations(current);
    final characters = ShotListRepository.getUniqueCharacters(current);
    sw.stop();
    // ignore: avoid_print
    print('summary aggregates:       ${_ms(sw.elapsedMicroseconds)} '
        '(${(totalDuration / 3600).toStringAsFixed(1)} h screen time, '
        '${locations.length} locations, ${characters.length} cast)');

    // 6. Exports.
    // ignore: avoid_print
    print('\n-- exports --');
    sw = Stopwatch()..start();
    final csv = ShotListDataExporter.buildCsv(
      shotsByScene: grouped,
      options: options,
    );
    sw.stop();
    // ignore: avoid_print
    print('CSV:                      ${_ms(sw.elapsedMicroseconds)} '
        '(${(csv.lengthInBytes / 1024).toStringAsFixed(0)} KB)');

    sw = Stopwatch()..start();
    final excel = ShotListDataExporter.buildExcel(
      shotsByScene: grouped,
      options: options,
    );
    sw.stop();
    // ignore: avoid_print
    print('Excel:                    ${_ms(sw.elapsedMicroseconds)} '
        '(${(excel.lengthInBytes / 1024).toStringAsFixed(0)} KB)');

    sw = Stopwatch()..start();
    final json = ShotListDataExporter.buildJson(
      projectName: 'Stress Test 300pp',
      shotsByScene: grouped,
      options: options,
    );
    sw.stop();
    // ignore: avoid_print
    print('JSON:                     ${_ms(sw.elapsedMicroseconds)} '
        '(${(json.lengthInBytes / 1024).toStringAsFixed(0)} KB)');

    sw = Stopwatch()..start();
    final pdf = await ShotListPdfExporter.build(
      projectName: 'Stress Test 300pp',
      shotsByScene: grouped,
      options: options,
      includeImage: false,
    );
    sw.stop();
    final pdfPages = _countPdfPages(pdf);
    // ignore: avoid_print
    print('PDF:                      ${_ms(sw.elapsedMicroseconds)} '
        '($pdfPages pages, '
        '${(pdf.lengthInBytes / 1024 / 1024).toStringAsFixed(2)} MB)');

    // 7. Write the PDF out where a human can open it.
    final outDir = Directory(p.join(
      Platform.environment['USERPROFILE'] ?? tempDir.path,
      'Documents',
      'ProDraft',
      'exports',
    ));
    await outDir.create(recursive: true);
    final outFile = File(p.join(outDir.path, 'stress-300-page-shot-list.pdf'));
    await outFile.writeAsBytes(pdf, flush: true);
    // ignore: avoid_print
    print('written to:               ${outFile.path}');
    // ignore: avoid_print
    print('===============================================\n');

    await subscription.cancel();

    // Integrity, not just speed: every shot survived the round trip in order.
    expect(current.length, shots.length);
    expect(current.first.sceneNumber, '1');
    for (final entry in grouped.entries) {
      final indexes = entry.value.map((s) => s.orderIndex).toList();
      expect(indexes, List.generate(indexes.length, (i) => i),
          reason: 'order corrupted in scene ${entry.key}');
    }
    expect(csv.lengthInBytes, greaterThan(0));
    expect(excel.lengthInBytes, greaterThan(0));
    expect(json.lengthInBytes, greaterThan(0));
    expect(pdfPages, greaterThan(0));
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
