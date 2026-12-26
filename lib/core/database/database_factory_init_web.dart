import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Points sqflite at the IndexedDB/WASM implementation on the web.
/// Requires `web/sqlite3.wasm` and `web/sqflite_sw.js` (generated with
/// `dart run sqflite_common_ffi_web:setup`).
void initDatabaseFactory() {
  databaseFactory = databaseFactoryFfiWeb;
}
