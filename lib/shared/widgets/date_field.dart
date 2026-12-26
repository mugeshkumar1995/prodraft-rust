import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Date field for shoot day / call sheet dates: shows the picked date (or a
/// placeholder) with a calendar button that opens the platform date
/// picker, plus a clear button once a date is set (both are optional
/// fields in the schema).
class DateField extends StatelessWidget {
  final DateTime? value;
  final String label;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;

  const DateField({
    Key? key,
    required this.value,
    required this.label,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _pickDate(context),
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.calendar_today_outlined, size: 12),
          suffixIcon: value == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear, size: 12),
                  tooltip: 'Clear date',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onChanged(null),
                ),
        ),
        child: Text(
          value == null ? 'No date set' : DateFormat.yMMMd().format(value!),
        ),
      ),
    );
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: firstDate ?? now.subtract(const Duration(days: 365)),
      lastDate: lastDate ?? now.add(const Duration(days: 730)),
    );
    if (picked != null) {
      onChanged(picked);
    }
  }
}
