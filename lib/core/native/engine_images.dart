import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';

import '../../src/rust/api.dart' as rust;
import 'engine.dart';

/// The largest storyboard cell is about 240 PDF points wide. At 300 DPI
/// that's 1000 pixels. Preserve the original for unsupported image types.
Future<Uint8List> pdfImageBytes(String path, {required int maxEdge}) async {
  if (await nativeReady) {
    try {
      final preview = await rust.pdfThumbnail(path: path, maxEdge: maxEdge);
      if (preview != null) {
        return preview;
      }
    } on AnyhowException {
      // The Dart PDF package also reads formats outside our native codecs.
    }
  }
  return File(path).readAsBytes();
}

/// PNG files store straight alpha. The default Flutter raw format is
/// premultiplied and would leave dark fringes around painted edges.
Future<Uint8List?> encodePaintImage(ui.Image image) async {
  if (await nativeReady) {
    final pixels = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (pixels != null) {
      return rust.paintPng(
        rgba: Uint8List.sublistView(pixels),
        width: image.width,
        height: image.height,
      );
    }
  }
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes == null ? null : Uint8List.sublistView(bytes);
}
