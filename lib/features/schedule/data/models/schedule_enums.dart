import 'package:flutter/material.dart';

/// Interior/Exterior designation for a scene strip.
enum IntExt { interior, exterior, interiorExterior }

extension IntExtExtension on IntExt {
  String get label {
    switch (this) {
      case IntExt.interior:
        return 'INT';
      case IntExt.exterior:
        return 'EXT';
      case IntExt.interiorExterior:
        return 'INT/EXT';
    }
  }
}

/// Time-of-day designation for a scene strip.
enum DayNight { day, night, dawn, dusk }

extension DayNightExtension on DayNight {
  String get label {
    switch (this) {
      case DayNight.day:
        return 'DAY';
      case DayNight.night:
        return 'NIGHT';
      case DayNight.dawn:
        return 'DAWN';
      case DayNight.dusk:
        return 'DUSK';
    }
  }
}

/// Industry-standard stripboard color coding: white for INT/DAY, yellow
/// for EXT/DAY, blue for INT/NIGHT, green for EXT/NIGHT. Dawn/dusk and
/// INT/EXT scenes fall back to the closest convention.
Color stripColorFor(IntExt intExt, DayNight dayNight) {
  final isNight = dayNight == DayNight.night || dayNight == DayNight.dusk;
  final isExterior = intExt == IntExt.exterior;

  if (isExterior && isNight) return const Color(0xFFA5D6A7); // green
  if (isExterior && !isNight) return const Color(0xFFFFF59D); // yellow
  if (!isExterior && isNight) return const Color(0xFF90CAF9); // blue
  return const Color(0xFFFFFFFF); // white (INT/DAY)
}
