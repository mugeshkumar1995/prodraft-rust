/// A user-created reminder for the project (return rented gear, confirm a
/// permit, chase a signed release, ...). Due or overdue reminders surface
/// in the Overview tab's alerts panel.
class Reminder {
  final String id;
  final String projectId;
  final String title;
  final DateTime? dueDate;
  final String notes;
  final bool done;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Reminder({
    required this.id,
    required this.projectId,
    required this.title,
    this.dueDate,
    this.notes = '',
    this.done = false,
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  Reminder copyWith({
    String? id,
    String? title,
    DateTime? dueDate,
    bool clearDueDate = false,
    String? notes,
    bool? done,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return Reminder(
      id: id ?? this.id,
      projectId: projectId,
      title: title ?? this.title,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      notes: notes ?? this.notes,
      done: done ?? this.done,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
