import 'schedule_enums.dart';

/// A single scene strip on the stripboard. [dayId] is null while the
/// strip sits in the unscheduled "boneyard".
class ScheduleStrip {
  final String id;
  final String projectId;
  final String? dayId;
  final String sceneNumber;
  final IntExt intExt;
  final DayNight dayNight;
  final String description;

  /// Manual duration override in minutes; 0 means "derive from the shot
  /// list's estimated durations for this scene".
  final int estimatedMinutes;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ScheduleStrip({
    required this.id,
    required this.projectId,
    this.dayId,
    required this.sceneNumber,
    required this.intExt,
    required this.dayNight,
    this.description = '',
    this.estimatedMinutes = 0,
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  ScheduleStrip copyWith({
    String? id,
    String? dayId,
    bool clearDayId = false,
    String? sceneNumber,
    IntExt? intExt,
    DayNight? dayNight,
    String? description,
    int? estimatedMinutes,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return ScheduleStrip(
      id: id ?? this.id,
      projectId: projectId,
      dayId: clearDayId ? null : (dayId ?? this.dayId),
      sceneNumber: sceneNumber ?? this.sceneNumber,
      intExt: intExt ?? this.intExt,
      dayNight: dayNight ?? this.dayNight,
      description: description ?? this.description,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
