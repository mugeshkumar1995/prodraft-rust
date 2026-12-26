import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_io.dart'
    show ExternalLibrary;
import 'package:path/path.dart' as p;

import '../../src/rust/frb_generated.dart';

final Future<bool> nativeReady = _initialize();

Future<bool> _initialize() async {
  // Tests specify the release library explicitly. A packaged app only loads
  // from its own directory, never a project or the current working folder.
  const override = String.fromEnvironment('PRODRAFT_ENGINE');
  if (override.isEmpty && !Platform.isWindows) {
    return false;
  }
  final library = override.isNotEmpty
      ? override
      : p.join(p.dirname(Platform.resolvedExecutable), 'prodraft_engine.dll');
  try {
    await RustLib.init(externalLibrary: ExternalLibrary.open(library));
    return true;
  } catch (error) {
    if (override.isNotEmpty) {
      rethrow;
    }
    debugPrint('ProDraft native library unavailable. Using Dart. $error');
    return false;
  }
}
