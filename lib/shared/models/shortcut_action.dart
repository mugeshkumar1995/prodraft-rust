import 'package:flutter/services.dart';

/// Which screen a [ShortcutAction] belongs to — used to group the remapping
/// UI and to scope conflict checks (the same key combo can be reused across
/// groups, since only one of those screens is ever focused at a time).
enum ShortcutGroup { paintEditor, shotList, story }

/// Every user-remappable keyboard shortcut in the app. Add new bindable
/// actions here, give them a default in [kDefaultShortcutBindings], and
/// consult [ShortcutBinding.matches] wherever the action fires.
enum ShortcutAction {
  paintUndo,
  paintRedo,
  paintSave,
  paintPasteImage,
  paintToolBrush,
  paintToolEraser,
  paintToolLine,
  paintToolArrow,
  paintToolRectangle,
  paintToolEllipse,
  paintToolSticker,
  paintToolTable,
  paintToolText,
  paintToolImage,
  paintToolCrop,
  paintToolPan,
  shotListSave,
  shotListDownload,
  storySave,
}

extension ShortcutActionInfo on ShortcutAction {
  ShortcutGroup get group {
    switch (this) {
      case ShortcutAction.shotListSave:
      case ShortcutAction.shotListDownload:
        return ShortcutGroup.shotList;
      case ShortcutAction.storySave:
        return ShortcutGroup.story;
      default:
        return ShortcutGroup.paintEditor;
    }
  }

  String get label {
    switch (this) {
      case ShortcutAction.paintUndo:
        return 'Undo';
      case ShortcutAction.paintRedo:
        return 'Redo';
      case ShortcutAction.paintSave:
        return 'Save';
      case ShortcutAction.paintPasteImage:
        return 'Paste image';
      case ShortcutAction.paintToolBrush:
        return 'Brush tool';
      case ShortcutAction.paintToolEraser:
        return 'Eraser tool';
      case ShortcutAction.paintToolLine:
        return 'Line tool';
      case ShortcutAction.paintToolArrow:
        return 'Arrow tool';
      case ShortcutAction.paintToolRectangle:
        return 'Rectangle tool';
      case ShortcutAction.paintToolEllipse:
        return 'Ellipse tool';
      case ShortcutAction.paintToolSticker:
        return 'Sticker tool';
      case ShortcutAction.paintToolTable:
        return 'Table tool';
      case ShortcutAction.paintToolText:
        return 'Text tool';
      case ShortcutAction.paintToolImage:
        return 'Image tool';
      case ShortcutAction.paintToolCrop:
        return 'Crop tool';
      case ShortcutAction.paintToolPan:
        return 'Pan tool';
      case ShortcutAction.shotListSave:
        return 'Save open row';
      case ShortcutAction.shotListDownload:
        return 'Download shot list';
      case ShortcutAction.storySave:
        return 'Save story page';
    }
  }
}

/// A single key combo (currently: an optional Ctrl modifier plus one logical
/// key), the unit stored per [ShortcutAction].
class ShortcutBinding {
  final LogicalKeyboardKey key;
  final bool ctrl;

  const ShortcutBinding(this.key, {this.ctrl = false});

  bool matches(KeyEvent event, {required bool ctrlPressed}) {
    return ctrlPressed == ctrl && event.logicalKey == key;
  }

  String get displayLabel {
    final keyLabel = key.keyLabel.isNotEmpty ? key.keyLabel : key.debugName;
    return ctrl ? 'Ctrl+$keyLabel' : keyLabel ?? '?';
  }

  Map<String, Object> toJson() => {'keyId': key.keyId, 'ctrl': ctrl};

  static ShortcutBinding? fromJson(Object? json) {
    if (json is! Map) return null;
    final keyId = json['keyId'];
    if (keyId is! int) return null;
    return ShortcutBinding(
      LogicalKeyboardKey(keyId),
      ctrl: json['ctrl'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ShortcutBinding && other.key == key && other.ctrl == ctrl;

  @override
  int get hashCode => Object.hash(key, ctrl);
}

/// Defaults matching the app's original hardcoded shortcuts.
final Map<ShortcutAction, ShortcutBinding> kDefaultShortcutBindings = {
  ShortcutAction.paintUndo:
      const ShortcutBinding(LogicalKeyboardKey.keyZ, ctrl: true),
  ShortcutAction.paintRedo:
      const ShortcutBinding(LogicalKeyboardKey.keyY, ctrl: true),
  ShortcutAction.paintSave:
      const ShortcutBinding(LogicalKeyboardKey.keyS, ctrl: true),
  ShortcutAction.paintPasteImage:
      const ShortcutBinding(LogicalKeyboardKey.keyV, ctrl: true),
  ShortcutAction.paintToolBrush:
      const ShortcutBinding(LogicalKeyboardKey.keyB),
  ShortcutAction.paintToolEraser:
      const ShortcutBinding(LogicalKeyboardKey.keyE),
  ShortcutAction.paintToolLine: const ShortcutBinding(LogicalKeyboardKey.keyL),
  ShortcutAction.paintToolArrow:
      const ShortcutBinding(LogicalKeyboardKey.keyA),
  ShortcutAction.paintToolRectangle:
      const ShortcutBinding(LogicalKeyboardKey.keyR),
  ShortcutAction.paintToolEllipse:
      const ShortcutBinding(LogicalKeyboardKey.keyO),
  ShortcutAction.paintToolSticker:
      const ShortcutBinding(LogicalKeyboardKey.keyS),
  ShortcutAction.paintToolTable:
      const ShortcutBinding(LogicalKeyboardKey.keyG),
  ShortcutAction.paintToolText: const ShortcutBinding(LogicalKeyboardKey.keyT),
  ShortcutAction.paintToolImage:
      const ShortcutBinding(LogicalKeyboardKey.keyI),
  ShortcutAction.paintToolCrop: const ShortcutBinding(LogicalKeyboardKey.keyC),
  ShortcutAction.paintToolPan: const ShortcutBinding(LogicalKeyboardKey.keyP),
  ShortcutAction.shotListSave:
      const ShortcutBinding(LogicalKeyboardKey.keyS, ctrl: true),
  ShortcutAction.shotListDownload:
      const ShortcutBinding(LogicalKeyboardKey.keyP, ctrl: true),
  ShortcutAction.storySave:
      const ShortcutBinding(LogicalKeyboardKey.keyS, ctrl: true),
};
