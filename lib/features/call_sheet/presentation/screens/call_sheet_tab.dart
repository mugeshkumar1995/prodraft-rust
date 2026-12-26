import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../shared/widgets/empty_state.dart';
import '../../../alerts/presentation/widgets/conflict_banner.dart';
import '../../data/models/call_sheet.dart';
import '../providers/call_sheet_provider.dart';
import '../widgets/call_sheet_editor_sheet.dart';
import 'call_sheet_detail_screen.dart';

/// Call Sheet tab: a list of per-day call sheets for the project. Tapping
/// one opens the full editable sheet; the FAB creates a new one for the
/// next shoot day.
class CallSheetTab extends ConsumerWidget {
  final String projectId;

  const CallSheetTab({Key? key, required this.projectId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sheets = ref.watch(callSheetsProvider(projectId)).valueOrNull ?? [];

    return Scaffold(
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                Text(
                  'Call Sheets',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
              ],
            ),
          ),
          ConflictBanner(projectId: projectId),
          Expanded(
            child: sheets.isEmpty
                ? EmptyState(
                    icon: Icons.assignment_outlined,
                    title: 'No call sheets yet',
                    message:
                        'Create a call sheet for each shoot day with cast, crew, '
                        'and scene call times.',
                    actionLabel: 'Add Call Sheet',
                    onAction: () => _addCallSheet(context, ref, sheets),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: sheets.length,
                    itemBuilder: (context, index) {
                      final sheet = sheets[index];
                      return _CallSheetCard(
                        sheet: sheet,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => CallSheetDetailScreen(
                              projectId: projectId,
                              callSheetId: sheet.id,
                            ),
                          ),
                        ),
                        onDelete: () => _confirmDelete(context, ref, sheet),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addCallSheet(context, ref, sheets),
        tooltip: 'Add Call Sheet',
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _addCallSheet(
    BuildContext context,
    WidgetRef ref,
    List<CallSheet> sheets,
  ) async {
    final nextNumber = sheets.isEmpty
        ? 1
        : sheets.map((s) => s.dayNumber).reduce((a, b) => a > b ? a : b) + 1;
    await showCallSheetEditorSheet(
      context,
      projectId: projectId,
      nextDayNumber: nextNumber,
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, CallSheet sheet) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete Day ${sheet.dayNumber} Call Sheet?'),
        content: const Text('This will delete the call sheet and all its rows.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ref.read(callSheetRepositoryProvider).deleteCallSheet(projectId, sheet.id);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _CallSheetCard extends StatelessWidget {
  final CallSheet sheet;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _CallSheetCard({
    required this.sheet,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final dateLabel =
        sheet.date != null ? DateFormat.yMMMd().format(sheet.date!) : 'No date set';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(child: Text('${sheet.dayNumber}')),
        title: Text('Day ${sheet.dayNumber}${sheet.location.isNotEmpty ? ' — ${sheet.location}' : ''}'),
        subtitle: Text(
          '$dateLabel'
          '${sheet.generalCallTime?.isNotEmpty == true ? ' — Call ${sheet.generalCallTime}' : ''}',
        ),
        onTap: onTap,
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Delete',
          onPressed: onDelete,
        ),
      ),
    );
  }
}
