import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../shared/utils/extensions.dart';
import '../../../schedule/data/models/schedule_enums.dart';

part 'shot.freezed.dart';
part 'shot.g.dart';

/// Immutable Shot model using Freezed.
///
/// Shots are persisted locally in SQLite.
@freezed
abstract class Shot with _$Shot {
  const factory Shot({
    /// Local SQLite row ID stored as a string for app-level stability.
    required String id,

    /// Reference to parent project.
    required String projectId,

    /// Scene identifier (e.g., "12A").
    required String sceneNumber,

    /// Sequential shot number within the scene.
    required int shotNumber,

    /// Type of shot (wide, medium, close-up, etc.). Stores an [OptionValue]
    /// key -- either a built-in default's original enum name, or a
    /// user-added custom value's generated id.
    required String shotType,

    /// Camera angle/perspective. Stores an [OptionValue] key.
    required String cameraAngle,

    /// Camera movement during the shot. Stores an [OptionValue] key.
    required String cameraMovement,

    /// Detailed description of what happens in the shot.
    required String description,

    /// Filming location/set.
    required String location,

    /// Characters/actors present in the shot.
    required List<String> characters,

    /// Equipment needed (camera, lens, gimbal, etc.).
    required List<String> equipment,

    /// Estimated screen time in seconds (0-600 seconds = 0-10 minutes).
    required int estimatedDuration,

    /// Current status in production workflow. Stores an [OptionValue] key.
    required String status,

    /// Optional local file path or remote URL for a reference image/storyboard.
    String? referenceImageUrl,

    /// Additional production notes.
    String? notes,

    /// Which shoot day this is scheduled for (nullable).
    int? dayNumber,

    /// Interior/Exterior designation, matching the schedule stripboard.
    @Default(IntExt.interior) IntExt intExt,

    /// Time-of-day designation, matching the schedule stripboard.
    @Default(DayNight.day) DayNight dayNight,

    /// Whether production sound is being recorded for this shot.
    @Default(true) bool soundRequired,

    /// Estimated setup time on set, whole-minutes part.
    @Default(0) int setupTimeMinutes,

    /// Estimated setup time on set, seconds remainder (0-59).
    @Default(0) int setupTimeExtraSeconds,

    /// Estimated shoot time on set, whole-minutes part (distinct from
    /// [estimatedDuration], which is final screen time).
    @Default(0) int shootTimeMinutes,

    /// Estimated shoot time on set, seconds remainder (0-59).
    @Default(0) int shootTimeExtraSeconds,

    /// Order index for drag-to-reorder within scene.
    required int orderIndex,

    /// Priority ranking among shots (1 = highest). Nullable -- unset by
    /// default.
    int? priority,

    /// Selected values for user-defined custom categories (e.g. Props,
    /// Wardrobe), keyed by [TagCategory.id]. Cast and Location keep using
    /// the [characters]/[location] fields above; this map only exists for
    /// categories that aren't one of those two built-ins.
    @Default(<String, List<String>>{}) Map<String, List<String>> customTagValues,

    /// Timestamp when shot was created.
    required DateTime createdAt,

    /// Timestamp when shot was last updated.
    required DateTime updatedAt,
  }) = _Shot;

  factory Shot.fromJson(Map<String, dynamic> json) => _$ShotFromJson(json);
}

/// Extension methods for Shot model.
extension ShotExtensions on Shot {
  /// Human-readable shot identifier (Scene + Shot number).
  String get displayName => 'Scene $sceneNumber, Shot $shotNumber';

  /// Display duration as MM:SS.
  String get durationDisplay => estimatedDuration.toMinutesSeconds();

  /// Total duration in minutes (rounded up).
  int get durationMinutes => (estimatedDuration / 60).ceil();

  /// Setup time on set, in whole seconds.
  int get setupTimeTotalSeconds => setupTimeMinutes * 60 + setupTimeExtraSeconds;

  /// Shoot time on set, in whole seconds.
  int get shootTimeTotalSeconds => shootTimeMinutes * 60 + shootTimeExtraSeconds;

  /// Setup + shoot time on set, in whole seconds.
  int get totalTimeSeconds => setupTimeTotalSeconds + shootTimeTotalSeconds;

  /// Setup + shoot time on set, in minutes (seconds remainder dropped).
  int get totalTimeMinutes => totalTimeSeconds ~/ 60;

  /// Comma-joined cast list for compact table display.
  String get castDisplay => characters.join(', ');

  /// Comma-joined gear/equipment list for compact table display.
  String get gearDisplay => equipment.join(', ');

  /// Selected values for a given custom category, or an empty list if unset.
  List<String> customValuesFor(String categoryId) =>
      customTagValues[categoryId] ?? const [];

  /// Comma-joined selected values for a custom category, for table display.
  String customDisplayFor(String categoryId) =>
      customValuesFor(categoryId).join(', ');
}