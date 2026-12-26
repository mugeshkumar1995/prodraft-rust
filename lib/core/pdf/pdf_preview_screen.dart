import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../share/share_menu.dart';

/// Full-screen PDF preview with print/share/save actions.
///
/// Every "Export PDF" action in the app pushes this screen with the
/// feature exporter's byte builder. The printing package provides
/// platform-appropriate print UX; the share button opens [showExportShareMenu],
/// which offers WhatsApp and the disk/clipboard destinations alongside the real
/// OS share sheet -- rather than just opening the default PDF viewer the way
/// printing's own share button does.
class PdfPreviewScreen extends StatelessWidget {
  final String title;
  final String filename;
  final Future<Uint8List> Function(PdfPageFormat format) buildPdf;

  const PdfPreviewScreen({
    Key? key,
    required this.title,
    required this.filename,
    required this.buildPdf,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          // The Builder gives the button its own context so the share menu can
          // anchor itself under the icon rather than the whole app bar.
          Builder(
            builder: (buttonContext) => IconButton(
              icon: const Icon(Icons.share),
              tooltip: 'Share',
              onPressed: () => _share(buttonContext),
            ),
          ),
        ],
      ),
      body: PdfPreview(
        build: buildPdf,
        pdfFileName: filename,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
      ),
    );
  }

  Future<void> _share(BuildContext context) async {
    final bytes = await buildPdf(PdfPageFormat.a4);
    final tempDir = await getTemporaryDirectory();
    // p.join keeps separators native -- see the note in shareExportBytes.
    final file = File(p.join(tempDir.path, filename));
    await file.writeAsBytes(bytes, flush: true);

    if (!context.mounted) return;
    await showExportShareMenu(
      context,
      file: file,
      filename: filename,
      subject: title,
    );
  }
}
