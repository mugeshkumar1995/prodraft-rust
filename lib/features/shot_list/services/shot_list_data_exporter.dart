import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xls;

import '../../schedule/data/models/schedule_enums.dart';
import '../data/models/option_value.dart';
import '../data/models/shot.dart';

/// One selectable column of the CSV/Excel export: its header label and how
/// to read it off a [Shot]. Lets the export dialog offer a checkbox per
/// column without the CSV/Excel builders needing to know about the UI.
enum ShotExportColumn {
  scene('Scene'),
  shot('Shot'),
  status('Status'),
  description('Description'),
  shotType('Shot Type'),
  cameraAngle('Camera Angle'),
  movement('Movement'),
  location('Location'),
  intExt('Int/Ext'),
  dayNight('Day/Night'),
  soundRequired('Sound Required'),
  cast('Cast'),
  gear('Gear'),
  setupTime('Setup Time (min)'),
  shootTime('Shoot Time (min)'),
  totalTime('Total Time (min)'),
  duration('Duration (s)'),
  dayNumber('Day #'),
  notes('Notes');

  final String label;
  const ShotExportColumn(this.label);

  dynamic valueFor(Shot shot, ShotOptionLookups options) {
    switch (this) {
      case ShotExportColumn.scene:
        return shot.sceneNumber;
      case ShotExportColumn.shot:
        return shot.shotNumber;
      case ShotExportColumn.status:
        return options.status.labelFor(shot.status);
      case ShotExportColumn.description:
        return shot.description;
      case ShotExportColumn.shotType:
        return options.shotSize.labelFor(shot.shotType);
      case ShotExportColumn.cameraAngle:
        return options.shotType.labelFor(shot.cameraAngle);
      case ShotExportColumn.movement:
        return options.movement.labelFor(shot.cameraMovement);
      case ShotExportColumn.location:
        return shot.location;
      case ShotExportColumn.intExt:
        return shot.intExt.label;
      case ShotExportColumn.dayNight:
        return shot.dayNight.label;
      case ShotExportColumn.soundRequired:
        return shot.soundRequired;
      case ShotExportColumn.cast:
        return shot.castDisplay;
      case ShotExportColumn.gear:
        return shot.gearDisplay;
      case ShotExportColumn.setupTime:
        return shot.setupTimeMinutes;
      case ShotExportColumn.shootTime:
        return shot.shootTimeMinutes;
      case ShotExportColumn.totalTime:
        return shot.totalTimeMinutes;
      case ShotExportColumn.duration:
        return shot.estimatedDuration;
      case ShotExportColumn.dayNumber:
        return shot.dayNumber ?? '';
      case ShotExportColumn.notes:
        return shot.notes ?? '';
    }
  }
}

/// Exports the full shot list to CSV, Excel, or JSON -- alternatives to
/// [ShotListPdfExporter] for users who want the raw data in a spreadsheet
/// or for scripting/interop. CSV and Excel accept an optional subset of
/// [ShotExportColumn]s (e.g. from a column-picker dialog); they default to
/// every column.
class ShotListDataExporter {
  /// [shotsByScene] must already be grouped and ordered (use
  /// `shotsBySceneProvider`'s output), matching the PDF exporter's grouping.

  static Uint8List buildCsv({
    required Map<String, List<Shot>> shotsByScene,
    required ShotOptionLookups options,
    List<ShotExportColumn> columns = ShotExportColumn.values,
  }) {
    final rows = <List<dynamic>>[
      columns.map((c) => c.label).toList(),
      for (final shots in shotsByScene.values)
        for (final shot in shots)
          columns.map((c) => c.valueFor(shot, options)).toList(),
    ];
    final csv = const ListToCsvConverter().convert(rows);
    return Uint8List.fromList(utf8.encode(csv));
  }

  static Uint8List buildExcel({
    required Map<String, List<Shot>> shotsByScene,
    required ShotOptionLookups options,
    List<ShotExportColumn> columns = ShotExportColumn.values,
  }) {
    final workbook = xls.Excel.createExcel();
    final sheetName = workbook.getDefaultSheet() ?? 'Sheet1';
    final sheet = workbook[sheetName];
    sheet.appendRow(columns.map((c) => xls.TextCellValue(c.label)).toList());

    for (final shots in shotsByScene.values) {
      for (final shot in shots) {
        sheet.appendRow(columns
            .map((c) => _toCellValue(c.valueFor(shot, options)))
            .toList());
      }
    }

    final bytes = workbook.encode();
    return Uint8List.fromList(bytes ?? const []);
  }

  static xls.CellValue _toCellValue(dynamic value) {
    if (value is int) return xls.IntCellValue(value);
    if (value is bool) return xls.BoolCellValue(value);
    return xls.TextCellValue(value.toString());
  }

  static Uint8List buildJson({
    required String projectName,
    required Map<String, List<Shot>> shotsByScene,
    required ShotOptionLookups options,
  }) {
    final shots = <Map<String, dynamic>>[
      for (final entry in shotsByScene.entries)
        for (final shot in entry.value) _toJson(shot, options),
    ];
    final payload = {
      'project': projectName,
      'exportedAt': DateTime.now().toIso8601String(),
      'shotCount': shots.length,
      'shots': shots,
    };
    final json = const JsonEncoder.withIndent('  ').convert(payload);
    return Uint8List.fromList(utf8.encode(json));
  }

  static Map<String, dynamic> _toJson(Shot shot, ShotOptionLookups options) {
    return {
      'scene': shot.sceneNumber,
      'shot': shot.shotNumber,
      'status': options.status.labelFor(shot.status),
      'description': shot.description,
      'shotType': options.shotSize.labelFor(shot.shotType),
      'cameraAngle': options.shotType.labelFor(shot.cameraAngle),
      'movement': options.movement.labelFor(shot.cameraMovement),
      'location': shot.location,
      'intExt': shot.intExt.label,
      'dayNight': shot.dayNight.label,
      'soundRequired': shot.soundRequired,
      'cast': shot.characters,
      'gear': shot.equipment,
      'setupTimeMinutes': shot.setupTimeMinutes,
      'shootTimeMinutes': shot.shootTimeMinutes,
      'totalTimeMinutes': shot.totalTimeMinutes,
      'estimatedDurationSeconds': shot.estimatedDuration,
      'dayNumber': shot.dayNumber,
      'notes': shot.notes,
      'referenceImageUrl': shot.referenceImageUrl,
      'customTagValues': shot.customTagValues,
      'createdAt': shot.createdAt.toIso8601String(),
      'updatedAt': shot.updatedAt.toIso8601String(),
    };
  }
}
