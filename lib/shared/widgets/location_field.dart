import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'find_replace_text_field.dart';
import 'location_picker_dialog.dart';

/// Address/location text field with two map-assisted ways to fill it in,
/// alongside plain typing:
/// - a pin button that opens an in-app map picker ([LocationPickerDialog]):
///   search or tap a spot, and the resolved address is written straight
///   into this field;
/// - a "Find on Google Maps" button that opens Google Maps in the browser
///   for a manual look-up (nothing it shows writes back automatically).
/// The field is always a normal, freely editable text field underneath, so
/// manual entry/correction of the address remains fully supported.
class LocationField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hintText;
  final int? maxLines;
  final ValueChanged<String>? onChanged;

  /// Overrides what text is searched on the map when [controller] is
  /// empty (e.g. falling back to a location's Name field before an
  /// address has been typed in). Defaults to [controller]'s own text.
  final String Function()? queryBuilder;

  const LocationField({
    Key? key,
    required this.controller,
    required this.label,
    this.hintText,
    this.maxLines = 1,
    this.onChanged,
    this.queryBuilder,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return FindReplaceTextField(
      controller: controller,
      decoration: InputDecoration(labelText: label, hintText: hintText),
      maxLines: maxLines,
      onChanged: onChanged,
      leadingSuffixActions: [
        IconButton(
          icon: const Icon(Icons.add_location_alt_outlined, size: 12),
          tooltip: 'Pick on map',
          visualDensity: VisualDensity.compact,
          onPressed: () => _pickOnMap(context),
        ),
        IconButton(
          icon: const Icon(Icons.map_outlined, size: 12),
          tooltip: 'Find on Google Maps',
          visualDensity: VisualDensity.compact,
          onPressed: () => _openInMaps(context),
        ),
      ],
    );
  }

  String _currentQuery() {
    final ownText = controller.text.trim();
    return ownText.isNotEmpty ? ownText : (queryBuilder?.call().trim() ?? '');
  }

  Future<void> _pickOnMap(BuildContext context) async {
    final query = _currentQuery();
    final picked = await showLocationPickerDialog(
      context,
      initialQuery: query.isEmpty ? null : query,
    );
    if (picked == null) return;
    controller.text = picked.address;
    onChanged?.call(picked.address);
  }

  Future<void> _openInMaps(BuildContext context) async {
    final query = _currentQuery();
    final uri = query.isEmpty
        ? Uri.parse('https://www.google.com/maps')
        : Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': query,
          });
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps')),
      );
    }
  }
}
