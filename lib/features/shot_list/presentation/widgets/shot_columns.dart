import 'package:flutter/material.dart';

/// The toggleable columns of the desktop shot table.
///
/// Shared by the table header, the read-only rows, and the in-grid editor so
/// they all stay aligned when a column is hidden or reordered. The trailing
/// actions cell is not part of this enum — it is always present. Sectioning
/// (scene, location, cast, etc.) is a separate on-screen grouping choice
/// (see `GroupBy`) and no longer implies a fixed column set.
enum ShotColumn {
  serial,
  priority,
  status,
  image,
  scene,
  shot,
  description,
  camera,
  shotSize,
  shotType,
  movement,
  sceneSetting,
  sound,
  cast,
  gear,
  setupTime,
  shootTime,
  totalTime,
}

extension ShotColumnMeta on ShotColumn {
  /// Header label / friendly name shown in the column picker.
  String get label {
    switch (this) {
      case ShotColumn.serial:
        return 'S.NO';
      case ShotColumn.priority:
        return 'PRIORITY';
      case ShotColumn.status:
        return 'STATUS';
      case ShotColumn.image:
        return 'IMAGE';
      case ShotColumn.scene:
        return 'SCENE';
      case ShotColumn.shot:
        return 'SHOT';
      case ShotColumn.description:
        return 'DESCRIPTION';
      case ShotColumn.camera:
        return 'CAMERA';
      case ShotColumn.shotSize:
        return 'SHOT SIZE';
      case ShotColumn.shotType:
        return 'SHOT TYPE';
      case ShotColumn.movement:
        return 'MOVEMENT';
      case ShotColumn.sceneSetting:
        return 'INT/EXT';
      case ShotColumn.sound:
        return 'SOUND';
      case ShotColumn.cast:
        return 'CAST';
      case ShotColumn.gear:
        return 'GEAR';
      case ShotColumn.setupTime:
        return 'SETUP TIME';
      case ShotColumn.shootTime:
        return 'SHOOT TIME';
      case ShotColumn.totalTime:
        return 'TOTAL TIME';
    }
  }

  /// Fixed width in px, or null when the column flexes to fill space.
  double? get fixedWidth {
    switch (this) {
      case ShotColumn.serial:
        return 40;
      case ShotColumn.priority:
        return 76;
      case ShotColumn.status:
        return 72;
      case ShotColumn.image:
        return 110;
      case ShotColumn.scene:
        return 56;
      case ShotColumn.shot:
        return 48;
      case ShotColumn.sound:
        return 56;
      case ShotColumn.setupTime:
      case ShotColumn.shootTime:
        // Wide enough for the mm/ss editor (two small fields).
        return 108;
      case ShotColumn.totalTime:
        return 84;
      default:
        return null;
    }
  }

  /// Flex weight for the flexible columns (ignored when [fixedWidth] is set).
  int get flex {
    switch (this) {
      case ShotColumn.description:
        return 3;
      case ShotColumn.shotType:
      case ShotColumn.movement:
      case ShotColumn.cast:
      case ShotColumn.gear:
        return 2;
      default:
        return 1;
    }
  }

  /// Width to use for this column once the table has switched to fixed,
  /// horizontally-scrollable columns (see [shotColumnCell]) -- a reasonable
  /// minimum for flexible columns, since they no longer stretch to fill
  /// leftover space.
  double get minWidth {
    if (fixedWidth != null) return fixedWidth!;
    switch (flex) {
      case 3:
        return 240;
      case 2:
        return 160;
      default:
        return 120;
    }
  }

  /// Description is the core column and can't be hidden (a row with nothing
  /// but dropdowns would be meaningless).
  bool get canHide => this != ShotColumn.description;

  /// Total Time is derived from Setup + Shoot time, and the serial number is
  /// computed from list position — neither is itself editable.
  bool get isEditable => this != ShotColumn.totalTime && this != ShotColumn.serial;

  /// Columns shown out of the box. The production-scheduling columns
  /// (INT/EXT, Sound, Cast, Gear, Setup/Shoot/Total time) start hidden so the
  /// table stays compact; users opt into them from the Customize Columns tab.
  static Set<ShotColumn> get defaults => {
        ShotColumn.serial,
        ShotColumn.priority,
        ShotColumn.status,
        ShotColumn.image,
        ShotColumn.scene,
        ShotColumn.shot,
        ShotColumn.description,
        ShotColumn.camera,
        ShotColumn.shotSize,
        ShotColumn.shotType,
        ShotColumn.movement,
      };

  /// Canonical column order, used as the starting order before any
  /// user reordering.
  static List<ShotColumn> get defaultOrder => List.unmodifiable(ShotColumn.values);
}

/// Lays a [child] into its column slot so header, rows, and editor line up
/// identically.
///
/// [width] is the user's dragged-to width for this column (see
/// `ShotColumnSettings.widthOf`), if any -- when given, it wins over
/// everything else so a resized column stays put regardless of layout mode.
/// Otherwise, by default flexible columns (no [ShotColumn.fixedWidth])
/// stretch to fill leftover row space. When [useFixedWidths] is true (the
/// table has more columns than fit on screen and switched to horizontal
/// scrolling) they instead get a fixed [ShotColumn.minWidth] so the row has a
/// definite total width to scroll within.
Widget shotColumnCell(ShotColumn column, Widget child,
    {bool useFixedWidths = false, double? width}) {
  final explicitWidth = width ?? column.fixedWidth;
  if (explicitWidth != null) {
    return SizedBox(width: explicitWidth, child: child);
  }
  if (useFixedWidths) {
    return SizedBox(width: column.minWidth, child: child);
  }
  return Expanded(flex: column.flex, child: child);
}

/// Formats a duration in seconds (as stored for Setup/Shoot/Total Time) as
/// "00m:00s".
String formatShotSeconds(int totalSeconds) {
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '${minutes.toString().padLeft(2, '0')}m:${seconds.toString().padLeft(2, '0')}s';
}

/// Width given to a custom (user-defined) category column once the table has
/// switched to fixed, horizontally-scrollable columns.
const double kCustomColumnWidth = 160;

/// Lays a custom category cell into its slot, mirroring [shotColumnCell]'s
/// flexible/fixed behavior.
Widget shotCustomColumnCell(Widget child, {bool useFixedWidths = false}) {
  if (useFixedWidths) {
    return SizedBox(width: kCustomColumnWidth, child: child);
  }
  return Expanded(flex: 2, child: child);
}
