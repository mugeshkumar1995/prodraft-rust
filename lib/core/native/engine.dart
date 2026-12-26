// Web and mobile keep the Dart implementation. Each desktop isolate,
// including the shot export worker, initializes its own bridge once.
export 'engine_stub.dart' if (dart.library.io) 'engine_io.dart';
