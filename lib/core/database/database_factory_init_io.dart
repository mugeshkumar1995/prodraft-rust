import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Points sqflite at the FFI implementation on desktop platforms.
/// Android/iOS keep the default method-channel implementation.
void initDatabaseFactory() {
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
}
