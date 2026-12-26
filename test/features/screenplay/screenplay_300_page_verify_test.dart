@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Reads back the PDF produced by screenplay_300_page_stress_test.dart and
/// checks the exported document is actually a well-formed 300-page
/// screenplay -- right page count, right numbering, nothing dropped.
/// Syncfusion's extractor emits one token per line, so collapse all
/// whitespace before matching phrases.
String flat(String raw) => raw.replaceAll(RegExp(r'\s+'), ' ').trim();

void main() {
  test('exported 300-page PDF is well-formed', () async {
    final path = r'C:\Users\mugeshkumar\Documents\ProDraft\exports'
        r'\stress-300-page-screenplay.pdf';
    final file = File(path);
    expect(await file.exists(), isTrue, reason: 'run the stress test first');

    final bytes = await file.readAsBytes();
    final doc = PdfDocument(inputBytes: bytes);
    addTearDown(doc.dispose);

    // ignore: avoid_print
    print('\n=== PDF VERIFICATION ===');
    // ignore: avoid_print
    print('pages reported by parser: ${doc.pages.count}');
    expect(doc.pages.count, 300);

    final extractor = PdfTextExtractor(doc);
    final titlePage =
        flat(extractor.extractText(startPageIndex: 0, endPageIndex: 0));
    // ignore: avoid_print
    print('title page text: $titlePage');
    expect(titlePage, contains('THE THREE HUNDRED'));
    expect(titlePage, contains('Written by'));
    expect(titlePage, contains('Mugesh Kumar'));
    expect(titlePage, contains('Copyright (c) 2026'));

    // Body page numbering: document page 2 is script page "1.".
    final firstBody =
        flat(extractor.extractText(startPageIndex: 1, endPageIndex: 1));
    expect(firstBody, startsWith('1.'));

    final lastBody =
        flat(extractor.extractText(startPageIndex: 299, endPageIndex: 299));
    expect(lastBody, startsWith('299.'),
        reason: 'last page header should read 299.');

    // Scene numbers must run 1..462 with no gaps or resets across pages.
    final all = flat(extractor.extractText());
    final sceneNumbers = RegExp(r'(\d+)\. (INT|EXT)')
        .allMatches(all)
        .map((m) => int.parse(m.group(1)!))
        .toList();
    // ignore: avoid_print
    print('scene headings found: ${sceneNumbers.length}');
    // ignore: avoid_print
    print('first scene: ${sceneNumbers.first}   '
        'last scene: ${sceneNumbers.last}');
    expect(sceneNumbers.length, 462);
    for (var i = 0; i < sceneNumbers.length; i++) {
      expect(sceneNumbers[i], i + 1, reason: 'scene numbering broke at index $i');
    }

    // Spot-check that dialogue survived the layout pass.
    expect(all, contains('It is not about the money'));
    // ignore: avoid_print
    print('extracted characters: ${all.length}');
    // ignore: avoid_print
    print('========================\n');
  });
}
