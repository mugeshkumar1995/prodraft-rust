/// Application-wide string constants for UI text
class AppStrings {
  // General
  static const String appName = 'preCine';
  static const String addShotButton = 'Add Shot';
  static const String saveShotButton = 'Save Shot';
  static const String cancelButton = 'Cancel';
  static const String deleteButton = 'Delete';
  static const String editButton = 'Edit';
  static const String duplicateButton = 'Duplicate';
  static const String exportButton = 'Export';
  static const String closeButton = 'Close';

  // Shot List Screen
  static const String shotListTitle = 'Shot List';
  static const String searchShotsHint = 'Search by description, location, or character';
  static const String filterShots = 'Filter';
  static const String sortBy = 'Sort by';
  static const String emptyStateTitle = 'No shots yet';
  static const String emptyStateDescription = 'Add your first shot to get started';
  static const String noSceneShots = 'No shots in this scene';

  // Shot Detail
  static const String shotDetail = 'Shot Details';
  static const String sceneNumber = 'Scene';
  static const String shotNumber = 'Shot #';
  static const String shotType = 'Shot Type';
  static const String cameraAngle = 'Camera Angle';
  static const String cameraMovement = 'Camera Movement';
  static const String description = 'Description';
  static const String location = 'Location';
  static const String characters = 'Characters';
  static const String equipment = 'Equipment';
  static const String estimatedDuration = 'Estimated Duration';
  static const String status = 'Status';
  static const String referenceImage = 'Reference Image';
  static const String notes = 'Notes';
  static const String dayNumber = 'Shoot Day';
  static const String changeStatus = 'Change Status';

  // Status values
  static const String statusPlanned = 'Planned';
  static const String statusScheduled = 'Scheduled';
  static const String statusShot = 'Shot';
  static const String statusNeedsReshoot = 'Needs Reshoot';
  static const String statusEditApproved = 'Edit Approved';

  // Shot Type values
  static const String shotTypeWide = 'Wide Shot';
  static const String shotTypeMedium = 'Medium Shot';
  static const String shotTypeCloseUp = 'Close-Up';
  static const String shotTypeExtremeCloseUp = 'Extreme Close-Up';
  static const String shotTypeTwoShot = 'Two Shot';
  static const String shotTypeOverTheShoulder = 'Over-the-Shoulder';
  static const String shotTypePOV = 'POV';
  static const String shotTypeEstablishing = 'Establishing';
  static const String shotTypeInsert = 'Insert';
  static const String shotTypeOther = 'Other';

  // Camera Angle values
  static const String angleEyeLevel = 'Eye Level';
  static const String angleHighAngle = 'High Angle';
  static const String angleLowAngle = 'Low Angle';
  static const String angleBirdsEye = "Bird's Eye";
  static const String angleDutchAngle = 'Dutch Angle';
  static const String angleOther = 'Other';

  // Camera Movement values
  static const String movementStatic = 'Static';
  static const String movementPan = 'Pan';
  static const String movementTilt = 'Tilt';
  static const String movementDolly = 'Dolly';
  static const String movementTracking = 'Tracking';
  static const String movementHandheld = 'Handheld';
  static const String movementCrane = 'Crane';
  static const String movementDrone = 'Drone';
  static const String movementZoom = 'Zoom';
  static const String movementOther = 'Other';

  // Shooting Day
  static const String shootingDay = 'Shooting Day';
  static const String totalDuration = 'Total Duration';
  static const String estimatedShootTime = 'Estimated Shoot Time';
  static const String onSetChecklist = 'On-Set Checklist';

  // Filters
  static const String filterByStatus = 'Filter by Status';
  static const String filterByDay = 'Filter by Day';
  static const String filterByLocation = 'Filter by Location';
  static const String filterByCharacters = 'Filter by Characters';
  static const String clearFilters = 'Clear All Filters';
  static const String applyFilters = 'Apply';

  // Validation
  static const String fieldRequired = 'This field is required';
  static const String sceneNumberRequired = 'Scene number is required';
  static const String shotNumberRequired = 'Shot number is required';
  static const String shotTypeRequired = 'Shot type is required';
  static const String descriptionRequired = 'Description is required';
  static const String invalidShotNumber = 'Shot number must be positive';
  static const String invalidDuration = 'Duration must be between 0 and 600 seconds';

  // Image handling
  static const String selectImage = 'Select Reference Image';
  static const String pickFromCamera = 'Take Photo';
  static const String pickFromGallery = 'Pick from Gallery';
  static const String noImageSelected = 'No image selected';
  static const String uploadingImage = 'Uploading image...';
  static const String imageUploadError = 'Failed to upload image';

  // Delete confirmation
  static const String deleteConfirmTitle = 'Delete Shot?';
  static const String deleteConfirmMessage = 'This action cannot be undone.';

  // Export
  static const String exportAs = 'Export as';
  static const String exportPDF = 'PDF';
  static const String exportCSV = 'CSV';
  static const String exportSuccess = 'Exported successfully';
  static const String exportError = 'Failed to export';

  // Errors
  static const String errorLoadingShots = 'Error loading shots';
  static const String errorSavingShot = 'Error saving shot';
  static const String errorDeletingShot = 'Error deleting shot';
  static const String errorLoadingImage = 'Error loading image';
  static const String firebaseError = 'Firebase error occurred';
  static const String networkError = 'Network error. Check your connection.';
  static const String offlineMode = 'Offline mode - changes will sync when online';

  // Sort options
  static const String sortByScene = 'By Scene';
  static const String sortByDay = 'By Day';
  static const String sortByStatus = 'By Status';
}

/// Duration formatting
class AppConstants {
  /// Maximum estimated duration in seconds (10 minutes)
  static const int maxEstimatedDuration = 600;

  /// Default estimated duration in seconds (30 seconds)
  static const int defaultEstimatedDuration = 30;

  /// Minimum shot number
  static const int minShotNumber = 1;

  /// Firestore write batch size for reorder operations
  static const int batchWriteSize = 500;
}
