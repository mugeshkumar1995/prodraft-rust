import 'package:flutter/material.dart';

/// The names the user kept after reviewing a screenplay breakdown.
class BreakdownSelection {
  final List<String> characters;
  final List<String> locations;
  final List<String> props;

  const BreakdownSelection({
    required this.characters,
    required this.locations,
    required this.props,
  });
}

/// Shows the extracted characters/locations/props as pre-checked
/// checkboxes so false positives can be deselected before they're added
/// to the master lists. Returns null when cancelled.
Future<BreakdownSelection?> showBreakdownReviewDialog(
  BuildContext context, {
  required List<String> characters,
  required List<String> locations,
  required List<String> props,
}) {
  return showDialog<BreakdownSelection>(
    context: context,
    builder: (context) => BreakdownReviewDialog(
      characters: characters,
      locations: locations,
      props: props,
    ),
  );
}

class BreakdownReviewDialog extends StatefulWidget {
  final List<String> characters;
  final List<String> locations;
  final List<String> props;

  const BreakdownReviewDialog({
    Key? key,
    required this.characters,
    required this.locations,
    required this.props,
  }) : super(key: key);

  @override
  State<BreakdownReviewDialog> createState() => _BreakdownReviewDialogState();
}

class _BreakdownReviewDialogState extends State<BreakdownReviewDialog> {
  late final Set<String> _selectedCharacters = {...widget.characters};
  late final Set<String> _selectedLocations = {...widget.locations};
  late final Set<String> _selectedProps = {...widget.props};

  int get _selectedCount =>
      _selectedCharacters.length +
      _selectedLocations.length +
      _selectedProps.length;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Review Screenplay Breakdown'),
      content: SizedBox(
        width: 440,
        height: 460,
        child: ListView(
          children: [
            Text(
              'Uncheck anything that was picked up by mistake, then add the '
              'rest to your lists.',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            _buildSection('Characters → Cast', widget.characters,
                _selectedCharacters),
            _buildSection(
                'Locations → Location', widget.locations, _selectedLocations),
            _buildSection(
                'Suggested Props → Props', widget.props, _selectedProps),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _selectedCount == 0
              ? null
              : () => Navigator.pop(
                    context,
                    BreakdownSelection(
                      characters: widget.characters
                          .where(_selectedCharacters.contains)
                          .toList(),
                      locations: widget.locations
                          .where(_selectedLocations.contains)
                          .toList(),
                      props:
                          widget.props.where(_selectedProps.contains).toList(),
                    ),
                  ),
          child: Text('Add $_selectedCount'),
        ),
      ],
    );
  }

  Widget _buildSection(String title, List<String> names, Set<String> selected) {
    if (names.isEmpty) {
      return const SizedBox.shrink();
    }
    final allSelected = selected.length == names.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$title (${selected.length}/${names.length})',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.normal),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  if (allSelected) {
                    selected.clear();
                  } else {
                    selected.addAll(names);
                  }
                }),
                child: Text(allSelected ? 'None' : 'All'),
              ),
            ],
          ),
        ),
        for (final name in names)
          SizedBox(
            height: 34,
            child: CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: selected.contains(name),
              onChanged: (checked) => setState(() {
                if (checked ?? false) {
                  selected.add(name);
                } else {
                  selected.remove(name);
                }
              }),
              title: Text(name, style: const TextStyle(fontSize: 12)),
            ),
          ),
      ],
    );
  }
}
