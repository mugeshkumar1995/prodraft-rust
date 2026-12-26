import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../schedule/data/models/schedule_day.dart';
import '../../../schedule/data/models/schedule_strip.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../../shot_list/data/models/shot.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../../storyboard/data/models/storyboard_panel.dart';
import '../../../storyboard/presentation/providers/storyboard_provider.dart';

/// Opens a dialog that searches and replaces text across every shot,
/// storyboard panel, and schedule day/strip in [projectId] -- the
/// project-wide counterpart to the per-field find & replace toolbar
/// ([FindReplaceTextField]) used inside individual editors.
Future<void> showProjectFindReplaceDialog(
  BuildContext context, {
  required String projectId,
}) {
  return showDialog(
    context: context,
    builder: (context) => ProjectFindReplaceDialog(projectId: projectId),
  );
}

enum _FieldKind {
  shotDescription,
  shotNotes,
  panelDescription,
  dayLocation,
  dayNotes,
  stripDescription,
}

class _Hit {
  final _FieldKind kind;
  final String recordLabel;
  final String fieldLabel;
  final String value;

  const _Hit({
    required this.kind,
    required this.recordLabel,
    required this.fieldLabel,
    required this.value,
  });
}

class ProjectFindReplaceDialog extends ConsumerStatefulWidget {
  final String projectId;

  const ProjectFindReplaceDialog({Key? key, required this.projectId})
      : super(key: key);

  @override
  ConsumerState<ProjectFindReplaceDialog> createState() =>
      _ProjectFindReplaceDialogState();
}

class _ProjectFindReplaceDialogState
    extends ConsumerState<ProjectFindReplaceDialog> {
  final _findController = TextEditingController();
  final _replaceController = TextEditingController();
  bool _matchCase = false;
  bool _busy = false;
  List<_Hit>? _hits;
  String? _error;

  List<Shot> _shots = const [];
  List<StoryboardPanel> _panels = const [];
  List<ScheduleDay> _days = const [];
  List<ScheduleStrip> _strips = const [];

  @override
  void dispose() {
    _findController.dispose();
    _replaceController.dispose();
    super.dispose();
  }

  bool _contains(String text, String query) => _matchCase
      ? text.contains(query)
      : text.toLowerCase().contains(query.toLowerCase());

  Future<void> _search() async {
    final query = _findController.text;
    if (query.isEmpty) {
      setState(() => _hits = null);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final shots =
          await ref.read(shotListRepositoryProvider).fetchShotsByProject(
                widget.projectId,
              );
      final panels = await ref
          .read(storyboardRepositoryProvider)
          .fetchPanels(widget.projectId);
      final days =
          await ref.read(scheduleRepositoryProvider).fetchDays(
                widget.projectId,
              );
      final strips =
          await ref.read(scheduleRepositoryProvider).fetchStrips(
                widget.projectId,
              );

      final hits = <_Hit>[];
      for (final shot in shots) {
        if (_contains(shot.description, query)) {
          hits.add(_Hit(
            kind: _FieldKind.shotDescription,
            recordLabel: shot.displayName,
            fieldLabel: 'Description',
            value: shot.description,
          ));
        }
        final notes = shot.notes;
        if (notes != null && _contains(notes, query)) {
          hits.add(_Hit(
            kind: _FieldKind.shotNotes,
            recordLabel: shot.displayName,
            fieldLabel: 'Notes',
            value: notes,
          ));
        }
      }
      for (final panel in panels) {
        if (_contains(panel.description, query)) {
          hits.add(_Hit(
            kind: _FieldKind.panelDescription,
            recordLabel: 'Storyboard — Scene ${panel.sceneNumber}',
            fieldLabel: 'Description',
            value: panel.description,
          ));
        }
      }
      for (final day in days) {
        if (_contains(day.location, query)) {
          hits.add(_Hit(
            kind: _FieldKind.dayLocation,
            recordLabel: 'Shoot Day ${day.dayNumber}',
            fieldLabel: 'Location',
            value: day.location,
          ));
        }
        if (_contains(day.notes, query)) {
          hits.add(_Hit(
            kind: _FieldKind.dayNotes,
            recordLabel: 'Shoot Day ${day.dayNumber}',
            fieldLabel: 'Notes',
            value: day.notes,
          ));
        }
      }
      for (final strip in strips) {
        if (_contains(strip.description, query)) {
          hits.add(_Hit(
            kind: _FieldKind.stripDescription,
            recordLabel: 'Strip — Scene ${strip.sceneNumber}',
            fieldLabel: 'Description',
            value: strip.description,
          ));
        }
      }

      if (mounted) {
        setState(() {
          _shots = shots;
          _panels = panels;
          _days = days;
          _strips = strips;
          _hits = hits;
          _busy = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Search failed: $error';
          _busy = false;
        });
      }
    }
  }

  String _replaceIn(String text, String query, String replacement) {
    if (_matchCase) {
      return text.replaceAll(query, replacement);
    }
    return text.replaceAll(
      RegExp(RegExp.escape(query), caseSensitive: false),
      replacement,
    );
  }

  Future<void> _replaceAll() async {
    final hits = _hits;
    final query = _findController.text;
    if (hits == null || hits.isEmpty || query.isEmpty) return;

    final replacement = _replaceController.text;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace all?'),
        content: Text(
          'Replace "$query" with "$replacement" in ${hits.length} '
          'field${hits.length == 1 ? '' : 's'} across this project? '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace all'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);

    final shotRepo = ref.read(shotListRepositoryProvider);
    final storyboardRepo = ref.read(storyboardRepositoryProvider);
    final scheduleRepo = ref.read(scheduleRepositoryProvider);

    try {
      for (final shot in _shots) {
        final notes = shot.notes;
        final newDescription = _contains(shot.description, query)
            ? _replaceIn(shot.description, query, replacement)
            : shot.description;
        final newNotes = (notes != null && _contains(notes, query))
            ? _replaceIn(notes, query, replacement)
            : notes;
        if (newDescription != shot.description || newNotes != notes) {
          await shotRepo.updateShot(
            shot.copyWith(description: newDescription, notes: newNotes),
          );
        }
      }

      for (final panel in _panels) {
        if (_contains(panel.description, query)) {
          await storyboardRepo.updatePanel(
            panel.copyWith(
              description: _replaceIn(panel.description, query, replacement),
            ),
          );
        }
      }

      for (final day in _days) {
        final newLocation = _contains(day.location, query)
            ? _replaceIn(day.location, query, replacement)
            : day.location;
        final newNotes = _contains(day.notes, query)
            ? _replaceIn(day.notes, query, replacement)
            : day.notes;
        if (newLocation != day.location || newNotes != day.notes) {
          await scheduleRepo.updateDay(
            day.copyWith(location: newLocation, notes: newNotes),
          );
        }
      }

      for (final strip in _strips) {
        if (_contains(strip.description, query)) {
          await scheduleRepo.updateStrip(
            strip.copyWith(
              description: _replaceIn(strip.description, query, replacement),
            ),
          );
        }
      }

      if (mounted) {
        setState(() {
          _busy = false;
          _hits = null;
        });
        _findController.clear();
        _replaceController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Replacements applied')),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Replace failed: $error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hits = _hits;
    return AlertDialog(
      title: const Text('Find & Replace'),
      content: SizedBox(
        width: 480,
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Searches shot descriptions/notes, storyboard panel '
              'descriptions, and schedule day/strip fields in this project.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _findController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Find',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _search(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _replaceController,
              decoration: const InputDecoration(
                labelText: 'Replace with',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _search(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Checkbox(
                  value: _matchCase,
                  onChanged: (value) =>
                      setState(() => _matchCase = value ?? false),
                ),
                const Text('Match case'),
                const Spacer(),
                OutlinedButton(
                  onPressed: _busy ? null : _search,
                  child: const Text('Search'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            if (_busy) const LinearProgressIndicator(),
            Expanded(
              child: hits == null
                  ? const Center(
                      child: Text(
                        'Enter a search term and press Search.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : hits.isEmpty
                      ? const Center(
                          child: Text(
                            'No matches found.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          itemCount: hits.length,
                          itemBuilder: (context, index) {
                            final hit = hits[index];
                            return ListTile(
                              dense: true,
                              title: Text('${hit.recordLabel} · ${hit.fieldLabel}'),
                              subtitle: Text(
                                hit.value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: (hits != null && hits.isNotEmpty && !_busy)
              ? _replaceAll
              : null,
          child: const Text('Replace all'),
        ),
      ],
    );
  }
}
