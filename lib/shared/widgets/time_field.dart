import 'package:flutter/material.dart';

/// Text field for clock-time values (call times, sunrise/sunset, ...) with
/// a clock button that opens the platform time picker. The underlying data
/// stays a plain "HH:mm" string (matching the existing schema), so typing a
/// value directly still works -- the picker is a shortcut, not a
/// replacement for manual entry.
class TimeField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hintText;
  final ValueChanged<String>? onChanged;

  const TimeField({
    Key? key,
    required this.controller,
    required this.label,
    this.hintText = '07:00',
    this.onChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        suffixIcon: IconButton(
          icon: const Icon(Icons.access_time, size: 12),
          tooltip: 'Pick time',
          visualDensity: VisualDensity.compact,
          onPressed: () => _pickTime(context),
        ),
      ),
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parse(controller.text) ?? TimeOfDay.now(),
      // The picker's own 12h/24h display is independent of the "HH:mm" we
      // store, but forcing 24h here keeps the dial's labels consistent
      // with the hint text and the value that lands in the field.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    final formatted = _format(picked);
    controller.text = formatted;
    onChanged?.call(formatted);
  }

  static TimeOfDay? _parse(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      return null;
    }
    return TimeOfDay(hour: hour, minute: minute);
  }

  static String _format(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
