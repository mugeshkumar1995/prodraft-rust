import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/services/pdf_storage_provider.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../tags/data/models/tag_category.dart';
import '../../../tags/presentation/providers/tag_providers.dart';
import '../../../tags/presentation/screens/tag_category_list_screen.dart';
import '../../../tags/presentation/screens/tag_value_list_screen.dart';
import '../../../tags/presentation/widgets/breakdown_review_dialog.dart';
import '../../../tags/services/screenplay_parser.dart';
import '../../data/models/option_value.dart';
import 'option_value_list_screen.dart';
import 'shot_columns_tab.dart';

/// Combined "Lists" tab: table column customization plus the Cast,
/// Location, and Custom Categories master-list management screens.
///
/// Grouped under one tab (with an internal TabBar) rather than four
/// separate destinations on the project's navigation rail, to keep that
/// rail from growing past a comfortable size.
class ShotListsTab extends ConsumerStatefulWidget {
  final String projectId;

  const ShotListsTab({Key? key, required this.projectId}) : super(key: key);

  @override
  ConsumerState<ShotListsTab> createState() => _ShotListsTabState();
}

class _ShotListsTabState extends ConsumerState<ShotListsTab> {
  bool _autofilling = false;

  Future<void> _autofillFromScreenplay() async {
    final projectId = widget.projectId;
    final project = ref.read(projectProvider(projectId));
    final scriptPath = project?.scriptPdfPath;
    if (scriptPath == null) {
      showErrorSnackBar(context, 'Import a screenplay in the Script tab first.');
      return;
    }

    setState(() => _autofilling = true);
    try {
      final absolutePath = ref.read(pdfStorageProvider).resolve(scriptPath);
      final result = await ScreenplayParser.parseFile(absolutePath);
      if (!mounted) return;

      final tagRepository = ref.read(tagRepositoryProvider);
      final castCategory = ref.read(castCategoryProvider(projectId));
      final locationCategory = ref.read(locationCategoryProvider(projectId));
      if (castCategory == null || locationCategory == null) {
        showErrorSnackBar(context, 'Cast/Location lists are not ready yet.');
        return;
      }

      final existingCast = ref
          .read(castTagValuesProvider(projectId))
          .map((v) => v.name.toLowerCase())
          .toSet();
      final existingLocations = ref
          .read(locationTagValuesProvider(projectId))
          .map((v) => v.name.toLowerCase())
          .toSet();

      // Props have no dedicated built-in category like Cast/Location -- an
      // existing "Props" custom category (if any) supplies the dedupe set;
      // the category itself is only created after the user confirms.
      final categories =
          ref.read(tagCategoriesProvider(projectId)).valueOrNull ?? const [];
      TagCategory? propsCategory;
      for (final category in categories) {
        if (category.kind == TagCategoryKind.custom &&
            category.name.toLowerCase() == 'props') {
          propsCategory = category;
          break;
        }
      }
      final existingProps = propsCategory == null
          ? <String>{}
          : (await tagRepository.fetchValues(propsCategory.id))
              .map((v) => v.name.toLowerCase())
              .toSet();

      final newCharacters = result.characters
          .where((name) => !existingCast.contains(name.toLowerCase()))
          .toList();
      final newLocations = result.locations
          .where((name) => !existingLocations.contains(name.toLowerCase()))
          .toList();
      final newProps = result.props
          .where((name) => !existingProps.contains(name.toLowerCase()))
          .toList();

      if (!mounted) return;
      if (newCharacters.isEmpty && newLocations.isEmpty && newProps.isEmpty) {
        showInfoSnackBar(
            context, 'No new cast, locations, or props found in the screenplay.');
        return;
      }

      final selection = await showBreakdownReviewDialog(
        context,
        characters: newCharacters,
        locations: newLocations,
        props: newProps,
      );
      if (selection == null || !mounted) return;

      for (final name in selection.characters) {
        await tagRepository.createValue(castCategory.id, projectId, name);
      }
      for (final name in selection.locations) {
        await tagRepository.createValue(locationCategory.id, projectId, name);
      }
      if (selection.props.isNotEmpty) {
        propsCategory ??=
            await tagRepository.createCustomCategory(projectId, 'Props');
        for (final name in selection.props) {
          await tagRepository.createValue(propsCategory.id, projectId, name);
        }
      }

      if (!mounted) return;
      showInfoSnackBar(
        context,
        'Added ${selection.characters.length} cast, '
        '${selection.locations.length} locations, '
        '${selection.props.length} suggested props from screenplay.',
      );
    } catch (_) {
      if (!mounted) return;
      showErrorSnackBar(context, "Couldn't read screenplay PDF.");
    } finally {
      if (mounted) setState(() => _autofilling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectId = widget.projectId;
    final castCategory = ref.watch(castCategoryProvider(projectId));
    final locationCategory = ref.watch(locationCategoryProvider(projectId));
    final notion = context.notion;
    final accent = Theme.of(context).colorScheme.primary;

    return DefaultTabController(
      length: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Lists & Settings',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                    letterSpacing: -0.4,
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _autofilling ? null : _autofillFromScreenplay,
                  icon: _autofilling
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome, size: 12),
                  label: const Text('Autofill from Screenplay'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: notion.border)),
              ),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: accent,
                unselectedLabelColor: notion.muted,
                labelStyle:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                unselectedLabelStyle:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                indicatorColor: accent,
                indicatorSize: TabBarIndicatorSize.label,
                dividerColor: Colors.transparent,
                tabs: const [
                  Tab(text: 'Columns'),
                  Tab(text: 'Cast'),
                  Tab(text: 'Location'),
                  Tab(text: 'Custom Categories'),
                  Tab(text: 'Status'),
                  Tab(text: 'Shot Size'),
                  Tab(text: 'Shot Type'),
                  Tab(text: 'Movement'),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: TabBarView(
                children: [
                  ShotColumnsTab(projectId: projectId),
                  castCategory == null
                      ? const Center(child: CircularProgressIndicator())
                      : TagValueListScreen(category: castCategory),
                  locationCategory == null
                      ? const Center(child: CircularProgressIndicator())
                      : TagValueListScreen(category: locationCategory),
                  TagCategoryListScreen(projectId: projectId),
                  OptionValueListScreen(
                    projectId: projectId,
                    field: OptionField.status,
                    description: 'The stages a shot moves through in your '
                        'production workflow. Built-in defaults can be '
                        'renamed and reordered but not removed.',
                  ),
                  OptionValueListScreen(
                    projectId: projectId,
                    field: OptionField.shotSize,
                    description: 'Framing sizes for the Shot Size column '
                        '(Wide, Medium, Close-Up, etc).',
                  ),
                  OptionValueListScreen(
                    projectId: projectId,
                    field: OptionField.shotType,
                    description: 'Camera angles for the Shot Type column '
                        '(Eye Level, High Angle, etc).',
                  ),
                  OptionValueListScreen(
                    projectId: projectId,
                    field: OptionField.movement,
                    description: 'Camera movements for the Movement column '
                        '(Static, Pan, Dolly, etc).',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
