@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prodraft/features/shot_list/data/models/option_value.dart';
import 'package:prodraft/features/shot_list/data/models/shot.dart';
import 'package:prodraft/features/shot_list/services/shot_export_runner.dart';
import 'package:prodraft/features/shot_list/services/shot_list_data_exporter.dart';
import 'package:prodraft/features/shot_list/services/shot_list_pdf_exporter.dart';

import '../screenplay/screenplay_300_page_stress_test.dart'
    show generateScreenplay;
import 'shot_list_300_page_stress_test.dart'
    show generateShots, groupByScene, parseScenes;

/// Exercises the background export path end to end.
///
/// The thing most likely to break here isn't the output, it's the isolate
/// boundary: a request carrying a closure or an unsendable object throws
/// only at send time, which no amount of analysis catches.
void main() {
  const projectId = 'export-runner-project';

  late Map<String, List<Shot>> shotsByScene;
  late ShotOptionLookups options;

  int countPdfPages(Uint8List bytes) {
    final text = String.fromCharCodes(bytes);
    return RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(text).length;
  }

  setUpAll(() {
    // Smaller than the seeded project -- enough scenes to span many pages
    // without making every case in this file a multi-second build.
    final scenes = parseScenes(generateScreenplay(
      sceneCount: 60,
      documentId: 'doc',
      projectId: projectId,
    ));
    shotsByScene =
        groupByScene(generateShots(scenes: scenes, projectId: projectId));

    OptionValue option(OptionField field, String key, String label) =>
        OptionValue(
          id: '$field-$key',
          field: field,
          projectId: projectId,
          key: key,
          label: label,
          isBuiltIn: true,
          orderIndex: 0,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );

    options = ShotOptionLookups(
      shotSize: [option(OptionField.shotSize, 'wideShot', 'Wide Shot')],
      shotType: [option(OptionField.shotType, 'eyeLevel', 'Eye Level')],
      movement: [option(OptionField.movement, 'static', 'Static')],
      status: [option(OptionField.status, 'planned', 'Planned')],
    );
  });

  ShotExportRequest requestFor(ShotExportFormat format) =>
      ShotExportRequest.prepare(
        format: format,
        projectName: 'Stress Test 300pp',
        shotsByScene: shotsByScene,
        options: options,
        columns: format == ShotExportFormat.tablePdf
            ? kDefaultShotPdfColumns
            : ShotExportColumn.values,
        includeImage: false,
        // A closure, exactly like the screen passes -- prepare() has to
        // flatten it away before the request can cross to a worker.
        linkedImagePathFor: (shot) =>
            shot.shotNumber == 1 ? r'C:\nowhere\panel.png' : null,
      );

  for (final format in ShotExportFormat.values) {
    test('$format builds on a background isolate', () async {
      final request = requestFor(format);

      // The assertion that matters: this send either works or throws
      // ArgumentError("Illegal argument in isolate message").
      final bytes = await buildShotExport(request);

      expect(bytes, isNotEmpty);

      // And the worker produced the same artifact the UI isolate would have.
      final inline = await buildShotExportHere(request);
      switch (format) {
        case ShotExportFormat.tablePdf:
        case ShotExportFormat.galleryPdf:
          // PDF bytes embed a build timestamp, so compare structure.
          expect(countPdfPages(bytes), greaterThan(1));
          expect(countPdfPages(bytes), countPdfPages(inline));
        case ShotExportFormat.csv:
          expect(bytes, equals(inline));
        case ShotExportFormat.json:
          // Carries its own `exportedAt` stamp, so compare the payload.
          Map<String, dynamic> payload(Uint8List raw) =>
              (jsonDecode(utf8.decode(raw)) as Map<String, dynamic>)
                ..remove('exportedAt');
          expect(payload(bytes), equals(payload(inline)));
        case ShotExportFormat.excel:
          // Zip container, timestamped per write -- size is the stable part.
          expect(bytes.lengthInBytes,
              closeTo(inline.lengthInBytes, inline.lengthInBytes * 0.05));
      }
    });
  }

  test('prepare() flattens the linked-image closure into plain data', () {
    final request = requestFor(ShotExportFormat.tablePdf);
    final firstShots =
        shotsByScene.values.expand((shots) => shots).where((s) => s.shotNumber == 1);

    expect(request.linkedImageByShotId, isNotEmpty);
    for (final shot in firstShots) {
      expect(request.linkedImageByShotId[shot.id], r'C:\nowhere\panel.png');
    }
    expect(request.shotCount,
        shotsByScene.values.fold<int>(0, (sum, s) => sum + s.length));
  });

  test('the UI isolate keeps running while an export builds', () async {
    final request = requestFor(ShotExportFormat.tablePdf);

    // A timer that should keep firing on this isolate throughout the build.
    // Before this change the build ran here and starved it.
    var ticks = 0;
    final ticker = Stream.periodic(const Duration(milliseconds: 10))
        .listen((_) => ticks++);

    final sw = Stopwatch()..start();
    await buildShotExport(request);
    sw.stop();
    await ticker.cancel();

    // ignore: avoid_print
    print('\nbackground build: ${sw.elapsedMilliseconds} ms, '
        'UI isolate ticked $ticks times during it\n');

    expect(ticks, greaterThan(1),
        reason: 'the calling isolate was blocked for the whole build -- '
            'the export is not actually running in the background');
  });
}
