import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../data/models/call_sheet.dart';
import '../../services/call_sheet_pdf_exporter.dart';
import '../providers/call_sheet_provider.dart';
import '../widgets/call_sheet_cast_editor_sheet.dart';
import '../widgets/call_sheet_crew_editor_sheet.dart';
import '../widgets/call_sheet_editor_sheet.dart';
import '../widgets/call_sheet_scene_editor_sheet.dart';
import '../widgets/call_sheet_table_section.dart';

/// Full-page editable view of a single day's call sheet, laid out to
/// mirror a standard printed call sheet: production/meal/weather info,
/// the day's scene schedule, cast call times, notes, and crew contacts.
class CallSheetDetailScreen extends ConsumerWidget {
  final String projectId;
  final String callSheetId;

  const CallSheetDetailScreen({
    Key? key,
    required this.projectId,
    required this.callSheetId,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sheets = ref.watch(callSheetsProvider(projectId)).valueOrNull ?? [];
    CallSheet? found;
    for (final s in sheets) {
      if (s.id == callSheetId) {
        found = s;
        break;
      }
    }

    if (found == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final sheet = found;

    final scenes = ref.watch(callSheetSceneRowsProvider((projectId, callSheetId)));
    final cast = ref.watch(callSheetCastRowsProvider((projectId, callSheetId)));
    final crew = ref.watch(callSheetCrewRowsProvider((projectId, callSheetId)));

    return Scaffold(
      appBar: AppBar(
        title: Text('Day ${sheet.dayNumber} Call Sheet'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit Info',
            onPressed: () =>
                showCallSheetEditorSheet(context, projectId: projectId, sheet: sheet),
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Share PDF',
            onPressed: () => _exportPdf(context, ref, sheet),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInfoHeader(context, sheet),
            const SizedBox(height: 24),
            CallSheetTableSection(
              title: 'Scenes',
              columnLabels: const [
                'Scene',
                'Set and Description',
                'Character #',
                'D/N',
                'Pages',
                'Location/Notes'
              ],
              columnFlex: const [1, 3, 2, 1, 1, 2],
              rowCount: scenes.length,
              cellsForRow: (i) => [
                scenes[i].sceneNumber,
                scenes[i].setDescription,
                scenes[i].characters,
                scenes[i].dayNight,
                scenes[i].pages,
                scenes[i].locationNotes,
              ],
              onEditRow: (i) => showCallSheetSceneEditorSheet(
                context,
                projectId: projectId,
                callSheetId: callSheetId,
                scene: scenes[i],
              ),
              onDeleteRow: (i) => ref
                  .read(callSheetRepositoryProvider)
                  .deleteScene(projectId, scenes[i].id),
              onAddRow: () => showCallSheetSceneEditorSheet(
                context,
                projectId: projectId,
                callSheetId: callSheetId,
              ),
              addLabel: 'Add Scene',
            ),
            const SizedBox(height: 24),
            CallSheetTableSection(
              title: 'Cast',
              columnLabels: const ['Cast', 'Character', 'Call Time', 'Special Instructions'],
              columnFlex: const [2, 2, 1, 3],
              rowCount: cast.length,
              cellsForRow: (i) => [
                cast[i].castName,
                cast[i].character,
                cast[i].callTime,
                cast[i].specialInstructions,
              ],
              onEditRow: (i) => showCallSheetCastEditorSheet(
                context,
                projectId: projectId,
                callSheetId: callSheetId,
                member: cast[i],
              ),
              onDeleteRow: (i) => ref
                  .read(callSheetRepositoryProvider)
                  .deleteCastMember(projectId, cast[i].id),
              onAddRow: () => showCallSheetCastEditorSheet(
                context,
                projectId: projectId,
                callSheetId: callSheetId,
              ),
              addLabel: 'Add Cast',
            ),
            const SizedBox(height: 24),
            _buildNotesCard(context, sheet),
            const SizedBox(height: 24),
            CallSheetTableSection(
              title: 'Crew',
              columnLabels: const ['Position', 'Name', 'Phone', 'Email', 'Call Time'],
              columnFlex: const [2, 2, 2, 3, 1],
              rowCount: crew.length,
              cellsForRow: (i) => [
                crew[i].position,
                crew[i].name,
                crew[i].phone,
                crew[i].email,
                crew[i].callTime,
              ],
              onEditRow: (i) => showCallSheetCrewEditorSheet(
                context,
                projectId: projectId,
                callSheetId: callSheetId,
                member: crew[i],
              ),
              onDeleteRow: (i) => ref
                  .read(callSheetRepositoryProvider)
                  .deleteCrewMember(projectId, crew[i].id),
              onAddRow: () => showCallSheetCrewEditorSheet(
                context,
                projectId: projectId,
                callSheetId: callSheetId,
              ),
              addLabel: 'Add Crew',
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoHeader(BuildContext context, CallSheet sheet) {
    final dateLabel =
        sheet.date != null ? DateFormat.yMMMd().format(sheet.date!) : 'No date set';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: _InfoCard(
            title: 'Location',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(dateLabel),
                const SizedBox(height: 4),
                Text(sheet.location.isEmpty ? 'No location set' : sheet.location),
                if (sheet.locationNotes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(sheet.locationNotes,
                      style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: _InfoCard(
            title: 'Meals & Weather',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _infoRow('Breakfast', sheet.breakfast),
                _infoRow('Lunch', sheet.lunch),
                _infoRow('Sunrise', sheet.sunrise),
                _infoRow('Sunset', sheet.sunset),
                _infoRow('Weather', sheet.weather),
                if (sheet.nearestHospital.isNotEmpty)
                  _infoRow('Hospital', sheet.nearestHospital),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black87, width: 2),
                ),
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('CALL',
                        style: TextStyle(fontWeight: FontWeight.normal, fontSize: 12)),
                    Text(
                      sheet.generalCallTime?.isNotEmpty == true
                          ? sheet.generalCallTime!
                          : '--:--',
                      style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text('$label: $value', style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _buildNotesCard(BuildContext context, CallSheet sheet) {
    return _InfoCard(
      title: 'Production Notes',
      child: Text(
        sheet.notes.isEmpty ? 'No notes' : sheet.notes,
        style: TextStyle(color: sheet.notes.isEmpty ? Theme.of(context).hintColor : null),
      ),
    );
  }

  Future<void> _exportPdf(BuildContext context, WidgetRef ref, CallSheet sheet) async {
    final scenes = ref.read(callSheetSceneRowsProvider((projectId, callSheetId)));
    final cast = ref.read(callSheetCastRowsProvider((projectId, callSheetId)));
    final crew = ref.read(callSheetCrewRowsProvider((projectId, callSheetId)));
    final project = ref.read(projectProvider(projectId));
    final projectName = project?.name ?? 'Project';

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Call Sheet PDF',
          filename: PdfExportService.safeFilename(
              projectName, 'call-sheet-day-${sheet.dayNumber}'),
          buildPdf: (format) => CallSheetPdfExporter.build(
            projectName: projectName,
            sheet: sheet,
            scenes: scenes,
            cast: cast,
            crew: crew,
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _InfoCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12)),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
