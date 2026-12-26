import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_io.dart'
    show ExternalLibrary;
import 'package:prodraft/features/screenplay/services/packed_dictionary.dart';
import 'package:prodraft/src/rust/api.dart';
import 'package:prodraft/src/rust/frb_generated.dart';

/// Compile with dart compile exe before timing. Include the bridge in the
/// measurement, but exclude one-time indexing and dictionary loading.
Future<void> main(List<String> args) async {
  if (args.length != 1) {
    throw ArgumentError('Provide the absolute path of the release library');
  }
  await RustLib.init(externalLibrary: ExternalLibrary.open(args.single));
  final words = await File('assets/dictionaries/en_words.txt').readAsString();
  final common = await File('assets/dictionaries/en_common.txt').readAsString();
  final dart = PackedDictionary.fromSources(words, common);
  final rust = await SuggestionIndex.build(words: words, common: common);
  try {
    final inputs = [
      'definately',
      'recieve',
      'teh',
      'scne',
      'kitchn',
      'fone',
      'dont',
      'lightnig',
      'prodctoin',
      'thier',
      'liek',
      'accomodate',
      for (var i = 10; i < dart.wordCount; i += 2003)
        '${dart.wordAt(i).substring(1)}x',
    ];
    final samples = [<int>[], <int>[]];
    // Alternate order. Discard the first round and verify every result.
    for (var round = 0; round < 8; round++) {
      for (final word in inputs) {
        final results = <String>[];
        for (final engine in [round % 2, 1 - round % 2]) {
          final clock = Stopwatch()..start();
          final suggestions = engine == 0
              ? dart.suggest(word)
              : rust.suggest(word: word, limit: 5);
          clock.stop();
          results.add(suggestions.join(','));
          if (round > 0) {
            samples[engine].add(clock.elapsedMicroseconds);
          }
        }
        if (results.first != results.last) {
          throw StateError('Ranking differed for $word: $results');
        }
      }
    }
    for (final (i, times) in samples.indexed) {
      times.sort();
      final n = times.length;
      final median = (times[(n - 1) ~/ 2] + times[n ~/ 2]) / 2;
      stdout.writeln(
        '${i == 0 ? "Dart" : "Rust"} ($n queries) '
        'median ${median / 1000} ms, p95 ${times[(n * .95).floor()] / 1000} ms',
      );
    }
  } finally {
    rust.dispose();
    RustLib.dispose();
  }
}
