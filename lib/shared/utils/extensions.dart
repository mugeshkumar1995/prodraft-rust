/// Utility functions for formatting and parsing durations
extension DurationFormatting on int {
  /// Converts seconds to MM:SS format
  /// Example: 125 -> "02:05"
  String toMinutesSeconds() {
    final int minutes = this ~/ 60;
    final int seconds = this % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// Converts seconds to HH:MM:SS format
  /// Example: 3665 -> "01:01:05"
  String toHoursMinutesSeconds() {
    final int hours = this ~/ 3600;
    final int minutes = (this % 3600) ~/ 60;
    final int seconds = this % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}

/// String utility functions
extension StringExtensions on String {
  /// Capitalizes first letter
  String get capitalized {
    if (isEmpty) return this;
    return '${this[0].toUpperCase()}${substring(1).toLowerCase()}';
  }

  /// Removes extra whitespace
  String get trimmed => trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// List utility functions
extension ListExtensions<T> on List<T> {
  /// Safely gets element at index or returns null
  T? getOrNull(int index) {
    if (index >= 0 && index < length) {
      return this[index];
    }
    return null;
  }
}
