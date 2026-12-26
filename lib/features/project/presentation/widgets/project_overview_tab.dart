import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/backup/project_archive_providers.dart';
import '../../../../core/native/engine.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../shared/utils/export_filename.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../alerts/presentation/widgets/alerts_card.dart';
import '../../../budget/presentation/providers/budget_provider.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../../shot_list/data/models/option_value.dart';
import '../../../shot_list/data/models/shot.dart';
import '../../../shot_list/presentation/providers.dart';
import '../../../storyboard/presentation/providers/storyboard_provider.dart';
import '../../services/project_pdf_exporter.dart';
import '../providers/project_provider.dart';
import '../workspace_destinations.dart';

/// Overview tab of the project workspace: project details and
/// production summary statistics.
class ProjectOverviewTab extends ConsumerWidget {
  final String projectId;

  /// Switches the shell to another workspace destination (Script/Shots/
  /// Storyboard/Schedule/Lists), same as picking it from the sidebar --
  /// lets Overview act as a jumping-off point instead of a dead end.
  final void Function(int index) onNavigateToDestination;

  const ProjectOverviewTab({
    Key? key,
    required this.projectId,
    required this.onNavigateToDestination,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider(projectId));

    if (project == null) {
      return const Center(child: Text('Project not found.'));
    }

    final notion = context.notion;
    final shotsAsync = ref.watch(shotListProvider(projectId));
    final totalDuration = ref.watch(totalProjectDurationProvider(projectId));
    final locations = ref.watch(uniqueLocationsProvider(projectId));
    final days = ref.watch(uniqueDaysProvider(projectId));
    final statusCounts = ref.watch(shotCountByStatusProvider(projectId));
    final totalBudgeted = ref.watch(totalBudgetedProvider(projectId));
    final totalActual = ref.watch(totalActualProvider(projectId));
    final currency = NumberFormat.currency(symbol: '\$');

    final durationMin = (totalDuration / 60).toStringAsFixed(1);
    final formattedDate = DateFormat.yMMMd().format(project.createdAt);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      // Keeps the 900px content column centred in the pane instead of
      // hugging the left edge on wide desktop windows.
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: notion.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.movie_creation_outlined,
                        color: Theme.of(context).colorScheme.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      project.name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.normal,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.archive_outlined),
                    tooltip: 'Export Backup (.prodraft)',
                    onPressed: () => _exportArchive(context, ref),
                  ),
                  IconButton(
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    tooltip: 'Share Project PDF',
                    onPressed: () => _exportProjectPdf(context, ref),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                    onPressed: () => _refresh(context, ref),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Properties
              _propertyRow(context, notion, Icons.calendar_today_outlined,
                  'Created', formattedDate),
              _propertyRow(context, notion, Icons.tag, 'Project ID', project.id,
                  monospace: true),
              const SizedBox(height: 20),

              // Description callout
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: notion.chip,
                  border: Border.all(color: notion.border),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.description_outlined, size: 12, color: notion.faint),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        project.description.isNotEmpty
                            ? project.description
                            : 'No description provided yet. Add a logline, tone '
                                'references, and key production notes here.',
                        style: TextStyle(color: notion.muted, fontSize: 12, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),

              AlertsCard(projectId: projectId),
              const SizedBox(height: 30),

              const Text(
                'Jump To',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, constraints) {
                // Every destination other than Overview itself (index 0) --
                // Script, Shots, Storyboard, Schedule, Lists -- as one-tap
                // shortcuts so Overview doubles as a launch pad.
                final destinations = kWorkspaceDestinations
                    .asMap()
                    .entries
                    .where((entry) => entry.key != 0)
                    .toList();
                final columns = constraints.maxWidth > 700
                    ? 5
                    : constraints.maxWidth > 420
                        ? 3
                        : 2;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final entry in destinations)
                      SizedBox(
                        width: (constraints.maxWidth - (columns - 1) * 12) /
                            columns,
                        child: _QuickLinkCard(
                          label: entry.value.label,
                          icon: entry.value.icon,
                          onTap: () => onNavigateToDestination(entry.key),
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(height: 30),

              const Text(
                'Production Summary',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 12),

              shotsAsync.when(
                data: (shots) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LayoutBuilder(builder: (context, constraints) {
                        final wide = constraints.maxWidth > 560;
                        final cards = [
                          _StatCard(
                            title: 'Total Shots',
                            value: '${shots.length}',
                            icon: Icons.movie_outlined,
                            tint: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0x2E4A9EEA)
                                : const Color(0x1F2383E2),
                            color: const Color(0xFF2F8FE6),
                            onTap: () => onNavigateToDestination(kShotsTabIndex),
                          ),
                          _StatCard(
                            title: 'Est. Duration',
                            value: '$durationMin min',
                            icon: Icons.timer_outlined,
                            tint: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0x2EE9A856)
                                : const Color(0x1FC77D1E),
                            color: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFFE0A45A)
                                : const Color(0xFFC77D1E),
                          ),
                          _StatCard(
                            title: 'Locations',
                            value: '${locations.length}',
                            icon: Icons.pin_drop_outlined,
                            tint: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0x2E34B58F)
                                : const Color(0x1F1D8A69),
                            color: const Color(0xFF1D9D76),
                          ),
                          _StatCard(
                            title: 'Shoot Days',
                            value: '${days.length}',
                            icon: Icons.calendar_month_outlined,
                            tint: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0x2E9E78E8)
                                : const Color(0x1F7856C7),
                            color: const Color(0xFF8A63D6),
                          ),
                          _StatCard(
                            title: 'Total Budget',
                            value: currency.format(totalBudgeted),
                            icon: Icons.savings_outlined,
                            tint: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0x2E4A9EEA)
                                : const Color(0x1F2383E2),
                            color: const Color(0xFF2F8FE6),
                            onTap: () => onNavigateToDestination(kBudgetTabIndex),
                          ),
                          _StatCard(
                            title: 'Spent',
                            value: currency.format(totalActual),
                            icon: Icons.receipt_long_outlined,
                            tint: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0x2EE9A856)
                                : const Color(0x1FC77D1E),
                            color: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFFE0A45A)
                                : const Color(0xFFC77D1E),
                            onTap: () => onNavigateToDestination(kBudgetTabIndex),
                          ),
                        ];
                        if (wide) {
                          return Row(
                            children: [
                              for (final card in cards) ...[
                                Expanded(child: card),
                                if (card != cards.last) const SizedBox(width: 12),
                              ],
                            ],
                          );
                        }
                        return Column(
                          children: [
                            for (var i = 0; i < cards.length; i += 2)
                              Padding(
                                padding: EdgeInsets.only(bottom: i + 2 < cards.length ? 12 : 0),
                                child: Row(
                                  children: [
                                    Expanded(child: cards[i]),
                                    const SizedBox(width: 12),
                                    if (i + 1 < cards.length) Expanded(child: cards[i + 1]),
                                  ],
                                ),
                              ),
                          ],
                        );
                      }),
                      const SizedBox(height: 30),
                      const Text(
                        'Workflow Status',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.normal,
                          letterSpacing: -0.1,
                        ),
                      ),
                      const SizedBox(height: 12),

                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: notion.border),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Column(
                          children: [
                            _workflowRow(
                              context,
                              notion,
                              label: 'Planned',
                              count: statusCounts['Planned'] ?? 0,
                              total: shots.length,
                              color: notion.faint,
                              showDivider: true,
                            ),
                            _workflowRow(
                              context,
                              notion,
                              label: 'In Progress',
                              count: statusCounts['In Progress'] ?? 0,
                              total: shots.length,
                              color: const Color(0xFF2F8FE6),
                              showDivider: true,
                            ),
                            _workflowRow(
                              context,
                              notion,
                              label: 'Completed',
                              count: statusCounts['Completed'] ?? 0,
                              total: shots.length,
                              color: const Color(0xFF3AA876),
                              showDivider: false,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Text('Error loading stats: $err'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(shotListRepositoryProvider);
    await Future.wait([
      repository.refreshShots(projectId),
      repository.refreshProjects(),
    ]);
    if (context.mounted) {
      showInfoSnackBar(context, 'Overview refreshed');
    }
  }

  /// Bundles the whole project -- every table row plus reference images,
  /// storyboard/paint output, the image library, and the script PDF -- into
  /// a single `.prodraft` file the user can keep as a backup or restore on
  /// another machine via the project list's Import button.
  Future<void> _exportArchive(BuildContext context, WidgetRef ref) async {
    final project = ref.read(projectProvider(projectId));
    if (project == null) return;

    try {
      final exporter = ref.read(projectArchiveExporterProvider);
      final streamToDisk = await nativeReady;
      final bytes = streamToDisk ? null : await exporter.build(projectId);
      if (!context.mounted) return;

      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Save project backup',
        fileName: exportFilename(project.name, 'backup', 'prodraft'),
        type: FileType.custom,
        allowedExtensions: const ['prodraft'],
        bytes: bytes,
      );
      if (savedPath == null) {
        return;
      }
      if (streamToDisk) {
        await exporter.saveTo(projectId, savedPath);
      }
      if (!context.mounted) {
        return;
      }
      showInfoSnackBar(context, 'Backup saved to $savedPath');
    } catch (error) {
      if (context.mounted) {
        showErrorSnackBar(context, 'Backup failed: $error');
      }
    }
  }

  /// Builds a combined PDF for the whole project -- production summary,
  /// Shot List, Storyboard, and Schedule -- and opens it in the standard
  /// PDF preview screen (print/share/save), same as every other export
  /// action in the app.
  Future<void> _exportProjectPdf(BuildContext context, WidgetRef ref) async {
    final project = ref.read(projectProvider(projectId));
    if (project == null) return;

    final shots = ref.read(shotListProvider(projectId)).valueOrNull ?? [];
    final shotsByScene = <String, List<Shot>>{};
    for (final shot in shots) {
      shotsByScene.putIfAbsent(shot.sceneNumber, () => []).add(shot);
    }
    final sortedKeys = shotsByScene.keys.toList()..sort();
    final sortedShotsByScene = {
      for (final key in sortedKeys) key: shotsByScene[key]!,
    };

    final shotOptions = ShotOptionLookups(
      shotSize: ref.read(shotSizeOptionsProvider(projectId)),
      shotType: ref.read(shotTypeOptionsProvider(projectId)),
      movement: ref.read(movementOptionsProvider(projectId)),
      status: ref.read(statusOptionsProvider(projectId)),
    );

    final panelsByScene = ref.read(panelsBySceneProvider(projectId));
    final panelsByShotId = ref.read(panelsByShotIdProvider(projectId));

    final scheduleDays =
        ref.read(scheduleDaysProvider(projectId)).valueOrNull ?? [];
    final scheduleStrips =
        ref.read(scheduleStripsProvider(projectId)).valueOrNull ?? [];
    final durationsByStripId = <String, int>{
      for (final strip in scheduleStrips)
        strip.id: ref.read(stripDurationProvider((projectId, strip))),
    };

    final totalDuration = ref.read(totalProjectDurationProvider(projectId));
    final locations = ref.read(uniqueLocationsProvider(projectId));
    final days = ref.read(uniqueDaysProvider(projectId));
    final statusCounts = ref.read(shotCountByStatusProvider(projectId));

    final budgetCategories =
        ref.read(budgetCategoriesProvider(projectId)).valueOrNull ?? [];
    final budgetLineItems =
        ref.read(budgetLineItemsProvider(projectId)).valueOrNull ?? [];

    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Project PDF',
          filename: PdfExportService.safeFilename(project.name, 'project'),
          buildPdf: (format) => ProjectPdfExporter.build(
            project: project,
            shotsByScene: sortedShotsByScene,
            shotOptions: shotOptions,
            totalDurationSeconds: totalDuration,
            locations: locations,
            shootDays: days,
            statusCounts: statusCounts,
            panelsByScene: panelsByScene,
            scheduleDays: scheduleDays,
            scheduleStrips: scheduleStrips,
            durationsByStripId: durationsByStripId,
            budgetCategories: budgetCategories,
            budgetLineItems: budgetLineItems,
            linkedImagePathFor: (shot) {
              final panels = panelsByShotId[shot.id];
              return (panels == null || panels.isEmpty)
                  ? null
                  : panels.first.imagePath;
            },
          ),
        ),
      ),
    );
  }

  Widget _propertyRow(BuildContext context, NotionColors notion, IconData icon,
      String label, String value,
      {bool monospace = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 150,
            child: Row(
              children: [
                Icon(icon, size: 12, color: notion.muted),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 12, color: notion.muted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: monospace ? 12.5 : 13.5,
                fontFamily: monospace ? 'monospace' : null,
                color: monospace ? notion.faint : null,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _workflowRow(
    BuildContext context,
    NotionColors notion, {
    required String label,
    required int count,
    required int total,
    required Color color,
    required bool showDivider,
  }) {
    final pct = total == 0 ? 0.0 : count / total;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        border: showDivider
            ? Border(bottom: BorderSide(color: notion.border))
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 110,
            child: Text(label,
                style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 6,
                backgroundColor: notion.chip,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 24,
            child: Text(
              '$count',
              textAlign: TextAlign.right,
              style: TextStyle(
                  fontWeight: FontWeight.normal, fontSize: 12, color: notion.muted),
            ),
          ),
        ],
      ),
    );
  }
}

/// One-tap shortcut to another workspace destination shown in the
/// Overview tab's "Jump To" row.
class _QuickLinkCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _QuickLinkCard({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            border: Border.all(color: notion.border),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Icon(icon, size: 12, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.chevron_right, size: 12, color: notion.faint),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color tint;
  final Color color;
  final VoidCallback? onTap;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.tint,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final notion = context.notion;
    final card = Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        border: Border.all(color: notion.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 12, color: color),
          ),
          const SizedBox(height: 12),
          Text(title, style: TextStyle(fontSize: 12, color: notion.muted)),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.normal, letterSpacing: -0.2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: card,
      ),
    );
  }
}
