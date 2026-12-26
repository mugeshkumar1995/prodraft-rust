import 'dart:ui' as ui;

/// Frame formats a blank storyboard panel can be drawn at.
///
/// A production shoots one aspect ratio, so drawing every panel on the same
/// hardcoded 16:9 canvas mis-frames anything shot anamorphic, Academy, or
/// vertical.
enum CanvasFormat {
  anamorphic,
  widescreen,
  hd,
  academy,
  square,
  vertical,
}

extension CanvasFormatExtension on CanvasFormat {
  String get label {
    switch (this) {
      case CanvasFormat.anamorphic:
        return '2.39:1';
      case CanvasFormat.widescreen:
        return '1.85:1';
      case CanvasFormat.hd:
        return '16:9';
      case CanvasFormat.academy:
        return '4:3';
      case CanvasFormat.square:
        return '1:1';
      case CanvasFormat.vertical:
        return '9:16';
    }
  }

  String get description {
    switch (this) {
      case CanvasFormat.anamorphic:
        return 'Anamorphic scope';
      case CanvasFormat.widescreen:
        return 'Theatrical widescreen';
      case CanvasFormat.hd:
        return 'HD / streaming';
      case CanvasFormat.academy:
        return 'Academy / classic TV';
      case CanvasFormat.square:
        return 'Square social';
      case CanvasFormat.vertical:
        return 'Vertical / mobile';
    }
  }

  ui.Size get size {
    switch (this) {
      case CanvasFormat.anamorphic:
        return const ui.Size(2151, 900);
      case CanvasFormat.widescreen:
        return const ui.Size(1665, 900);
      case CanvasFormat.hd:
        return const ui.Size(1600, 900);
      case CanvasFormat.academy:
        return const ui.Size(1200, 900);
      case CanvasFormat.square:
        return const ui.Size(1080, 1080);
      case CanvasFormat.vertical:
        return const ui.Size(1080, 1920);
    }
  }
}

/// Default used when a panel has no stored format.
const kDefaultCanvasFormat = CanvasFormat.hd;
