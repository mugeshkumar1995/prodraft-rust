import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pdf_storage_service.dart';

/// Provider for the singleton [PdfStorageService].
///
/// The service is initialized in main() before runApp, so consumers can
/// safely call [PdfStorageService.resolve] synchronously.
final pdfStorageProvider = Provider<PdfStorageService>((ref) {
  return PdfStorageService.instance;
});
