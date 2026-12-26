/// The header info for a single shoot day's call sheet: production notes,
/// meal/weather/hospital info, location, and the general crew call time.
class CallSheet {
  final String id;
  final String projectId;
  final int dayNumber;
  final DateTime? date;
  final String? generalCallTime;
  final String location;
  final String locationNotes;
  final String breakfast;
  final String lunch;
  final String sunrise;
  final String sunset;
  final String weather;
  final String nearestHospital;
  final String notes;
  final int orderIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CallSheet({
    required this.id,
    required this.projectId,
    required this.dayNumber,
    this.date,
    this.generalCallTime,
    this.location = '',
    this.locationNotes = '',
    this.breakfast = '',
    this.lunch = '',
    this.sunrise = '',
    this.sunset = '',
    this.weather = '',
    this.nearestHospital = '',
    this.notes = '',
    required this.orderIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  CallSheet copyWith({
    String? id,
    int? dayNumber,
    DateTime? date,
    bool clearDate = false,
    String? generalCallTime,
    bool clearGeneralCallTime = false,
    String? location,
    String? locationNotes,
    String? breakfast,
    String? lunch,
    String? sunrise,
    String? sunset,
    String? weather,
    String? nearestHospital,
    String? notes,
    int? orderIndex,
    DateTime? updatedAt,
  }) {
    return CallSheet(
      id: id ?? this.id,
      projectId: projectId,
      dayNumber: dayNumber ?? this.dayNumber,
      date: clearDate ? null : (date ?? this.date),
      generalCallTime: clearGeneralCallTime
          ? null
          : (generalCallTime ?? this.generalCallTime),
      location: location ?? this.location,
      locationNotes: locationNotes ?? this.locationNotes,
      breakfast: breakfast ?? this.breakfast,
      lunch: lunch ?? this.lunch,
      sunrise: sunrise ?? this.sunrise,
      sunset: sunset ?? this.sunset,
      weather: weather ?? this.weather,
      nearestHospital: nearestHospital ?? this.nearestHospital,
      notes: notes ?? this.notes,
      orderIndex: orderIndex ?? this.orderIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
