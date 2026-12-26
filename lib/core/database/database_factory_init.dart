/// Selects the sqflite database factory for the current platform at
/// compile time so web builds never touch dart:ffi and IO builds never
/// touch the web worker implementation.
export 'database_factory_init_io.dart'
    if (dart.library.js_interop) 'database_factory_init_web.dart';
