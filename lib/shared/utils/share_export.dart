import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/share/share_menu.dart';

/// Writes [bytes] to a temp file and opens the share menu for it -- shared by
/// every non-PDF exporter (Excel/CSV/JSON/PPTX/HTML) so they get the same
/// "WhatsApp / save to disk / system sheet" UX as the PDF preview screen's share
/// action, without needing a dedicated preview screen per format.
Future<void> shareExportBytes(
  BuildContext context, {
  required Uint8List bytes,
  required String filename,
  String? subject,
  Future<void> Function()? onPreviewAndPrint,
}) async {
  final tempDir = await getTemporaryDirectory();
  // p.join, not string interpolation: on Windows a '/' spliced onto a '\' path
  // yields mixed separators that `explorer.exe /select,` silently refuses to
  // parse, so "Show in folder" would open the default folder instead.
  final file = File(p.join(tempDir.path, filename));
  await file.writeAsBytes(bytes, flush: true);

  if (!context.mounted) return;
  await showExportShareMenu(
    context,
    file: file,
    filename: filename,
    subject: subject,
    onPreviewAndPrint: onPreviewAndPrint,
  );
}
