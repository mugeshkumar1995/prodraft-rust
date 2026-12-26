/// A single shooting day on the schedule.
class ScheduleDay {
  final String id;
  final String projectId;
  final int dayNumber;
  final DateTime? date;
  final String? callTime;
  final String location;
  final String notes;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ScheduleDay({
    required this.id,
    required this.projectId,
    required this.dayNumber,
    this.date,
    this.callTime,
    this.location = '',
    this.notes = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  ScheduleDay copyWith({
    String? id,
    int? dayNumber,
    DateTime? date,
    bool clearDate = false,
    String? callTime,
    bool clearCallTime = false,
    String? location,
    String? notes,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return ScheduleDay(
      id: id ?? this.id,
      projectId: projectId,
      dayNumber: dayNumber ?? this.dayNumber,
      date: clearDate ? null : (date ?? this.date),
      callTime: clearCallTime ? null : (callTime ?? this.callTime),
      location: location ?? this.location,
      notes: notes ?? this.notes,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
