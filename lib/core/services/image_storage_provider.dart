import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'image_storage_service.dart';

/// Provider for the singleton [ImageStorageService].
///
/// The service is initialized in main() before runApp, so consumers can
/// safely call [ImageStorageService.resolve] synchronously.
final imageStorageProvider = Provider<ImageStorageService>((ref) {
  return ImageStorageService.instance;
});
