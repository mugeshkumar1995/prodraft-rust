/// Enumerations for Shot model fields
/// Each enum includes human-readable labels for UI display

/// Types of shots (framing)
enum ShotType {
  wideShot,
  mediumShot,
  closeUp,
  extremeCloseUp,
  twoShot,
  overTheShoulder,
  pov,
  establishing,
  insert,
  other,
}

extension ShotTypeExtension on ShotType {
  String get label {
    switch (this) {
      case ShotType.wideShot:
        return 'Wide Shot';
      case ShotType.mediumShot:
        return 'Medium Shot';
      case ShotType.closeUp:
        return 'Close-Up';
      case ShotType.extremeCloseUp:
        return 'Extreme Close-Up';
      case ShotType.twoShot:
        return 'Two Shot';
      case ShotType.overTheShoulder:
        return 'Over-the-Shoulder';
      case ShotType.pov:
        return 'POV';
      case ShotType.establishing:
        return 'Establishing';
      case ShotType.insert:
        return 'Insert';
      case ShotType.other:
        return 'Other';
    }
  }

  /// Get color for this shot type from AppColors
  /// Used for displaying shot type badges
  int get colorValue {
    // Import AppColors color values as hex int
    switch (this) {
      case ShotType.wideShot:
        return 0xFF2196F3; // Blue
      case ShotType.mediumShot:
        return 0xFF9C27B0; // Purple
      case ShotType.closeUp:
        return 0xFFE91E63; // Pink
      case ShotType.extremeCloseUp:
        return 0xFFC2185B; // Dark Pink
      case ShotType.twoShot:
        return 0xFF00BCD4; // Cyan
      case ShotType.overTheShoulder:
        return 0xFF4CAF50; // Green
      case ShotType.pov:
        return 0xFFFFC107; // Amber
      case ShotType.establishing:
        return 0xFF8BC34A; // Light Green
      case ShotType.insert:
        return 0xFFFF5722; // Deep Orange
      case ShotType.other:
        return 0xFF9E9E9E; // Grey
    }
  }
}

/// Camera angles/perspectives
enum CameraAngle {
  eyeLevel,
  highAngle,
  lowAngle,
  birdsEye,
  dutchAngle,
  other,
}

extension CameraAngleExtension on CameraAngle {
  String get label {
    switch (this) {
      case CameraAngle.eyeLevel:
        return 'Eye Level';
      case CameraAngle.highAngle:
        return 'High Angle';
      case CameraAngle.lowAngle:
        return 'Low Angle';
      case CameraAngle.birdsEye:
        return "Bird's Eye";
      case CameraAngle.dutchAngle:
        return 'Dutch Angle';
      case CameraAngle.other:
        return 'Other';
    }
  }
}

/// Camera movements
enum CameraMovement {
  static,
  pan,
  tilt,
  dolly,
  tracking,
  handheld,
  crane,
  drone,
  zoom,
  other,
}

extension CameraMovementExtension on CameraMovement {
  String get label {
    switch (this) {
      case CameraMovement.static:
        return 'Static';
      case CameraMovement.pan:
        return 'Pan';
      case CameraMovement.tilt:
        return 'Tilt';
      case CameraMovement.dolly:
        return 'Dolly';
      case CameraMovement.tracking:
        return 'Tracking';
      case CameraMovement.handheld:
        return 'Handheld';
      case CameraMovement.crane:
        return 'Crane';
      case CameraMovement.drone:
        return 'Drone';
      case CameraMovement.zoom:
        return 'Zoom';
      case CameraMovement.other:
        return 'Other';
    }
  }
}

/// Shot status in production workflow
enum ShotStatus {
  planned,
  scheduled,
  shot,
  needsReshoot,
  editApproved,
}

extension ShotStatusExtension on ShotStatus {
  String get label {
    switch (this) {
      case ShotStatus.planned:
        return 'Planned';
      case ShotStatus.scheduled:
        return 'Scheduled';
      case ShotStatus.shot:
        return 'Shot';
      case ShotStatus.needsReshoot:
        return 'Needs Reshoot';
      case ShotStatus.editApproved:
        return 'Edit Approved';
    }
  }

  /// Get color for this status
  int get colorValue {
    switch (this) {
      case ShotStatus.planned:
        return 0xFF9E9E9E; // Grey
      case ShotStatus.scheduled:
        return 0xFFFF9800; // Orange
      case ShotStatus.shot:
        return 0xFF4CAF50; // Green
      case ShotStatus.needsReshoot:
        return 0xFFF44336; // Red
      case ShotStatus.editApproved:
        return 0xFF009688; // Teal
    }
  }
}
