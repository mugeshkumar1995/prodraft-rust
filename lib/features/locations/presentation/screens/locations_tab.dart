import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../config/app_theme.dart';
import '../../../../core/pdf/pdf_export_service.dart';
import '../../../../core/pdf/pdf_preview_screen.dart';
import '../../../../core/services/image_storage_service.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../shot_list/presentation/widgets/shot_reference_image.dart';
import '../../data/models/location.dart';
import '../../data/models/location_photo.dart';
import '../../services/location_pdf_exporter.dart';
import '../providers/location_provider.dart';
import '../widgets/location_editor_sheet.dart';

/// Locations tab: scouted filming locations with photos, addresses,
/// permit status, and notes.
class LocationsTab extends ConsumerWidget {
  final String projectId;

  const LocationsTab({Key? key, required this.projectId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notion = context.notion;
    final locationsAsync = ref.watch(scoutedLocationsProvider(projectId));
    final photosByLocation = ref.watch(photosByLocationProvider(projectId));

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                const Text(
                  'Locations',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => showLocationEditorSheet(
                    context,
                    projectId: projectId,
                  ),
                  icon: const Icon(Icons.add_location_alt_outlined, size: 12),
                  label: const Text('Add Location'),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh',
                  onPressed: () => _refresh(context, ref),
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf),
                  tooltip: 'Share PDF',
                  onPressed: (locationsAsync.valueOrNull ?? []).isEmpty
                      ? null
                      : () => _exportPdf(
                          context, ref, locationsAsync.valueOrNull ?? []),
                ),
              ],
            ),
          ),
          Expanded(
            child: locationsAsync.when(
              data: (locations) => locations.isEmpty
                  ? EmptyState(
                      icon: Icons.pin_drop_outlined,
                      title: 'No locations yet',
                      message:
                          'Add scouted locations with photos, addresses, '
                          'permit status, and notes. New locations also become '
                          'selectable on shots.',
                      actionLabel: 'Add Location',
                      onAction: () => showLocationEditorSheet(
                        context,
                        projectId: projectId,
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: locations.length,
                      itemBuilder: (context, index) {
                        final location = locations[index];
                        return _LocationCard(
                          projectId: projectId,
                          location: location,
                          photos: photosByLocation[location.id] ?? [],
                          notion: notion,
                        );
                      },
                    ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    await ref.read(locationRepositoryProvider).refresh(projectId);
    if (context.mounted) {
      showInfoSnackBar(context, 'Locations refreshed');
    }
  }

  Future<void> _exportPdf(
    BuildContext context,
    WidgetRef ref,
    List<Location> locations,
  ) async {
    final project = ref.read(projectProvider(projectId));
    if (project == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewScreen(
          title: 'Locations PDF',
          filename: PdfExportService.safeFilename(project.name, 'locations'),
          buildPdf: (format) => LocationPdfExporter.build(
            projectName: project.name,
            locations: locations,
          ),
        ),
      ),
    );
  }
}

class _LocationCard extends ConsumerWidget {
  final String projectId;
  final Location location;
  final List<LocationPhoto> photos;
  final NotionColors notion;

  const _LocationCard({
    required this.projectId,
    required this.location,
    required this.photos,
    required this.notion,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: notion.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  location.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.normal, fontSize: 12),
                ),
              ),
              _PermitChip(
                status: location.permitStatus,
                expiresAt: location.permitExpiresAt,
                notion: notion,
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 12),
                tooltip: 'Edit Location',
                onPressed: () => showLocationEditorSheet(
                  context,
                  projectId: projectId,
                  location: location,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 12),
                tooltip: 'Delete Location',
                onPressed: () => _confirmDelete(context, ref),
              ),
            ],
          ),
          if (location.address.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  Icon(Icons.place_outlined, size: 12, color: notion.faint),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      location.address,
                      style: TextStyle(fontSize: 12, color: notion.muted),
                    ),
                  ),
                ],
              ),
            ),
          if (location.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                location.notes,
                style: TextStyle(
                    fontSize: 12, color: notion.muted, height: 1.35),
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            height: 76,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final photo in photos)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Stack(
                      children: [
                        ShotReferenceImage(
                          storedPath: photo.imagePath,
                          width: 110,
                          height: 76,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: InkWell(
                            onTap: () => ref
                                .read(locationRepositoryProvider)
                                .deletePhoto(projectId, photo),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.close,
                                  size: 12, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                _AddPhotoButton(
                  notion: notion,
                  onTap: () => _addPhoto(context, ref),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addPhoto(BuildContext context, WidgetRef ref) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final relative =
        await ImageStorageService.instance.importPicked(picked, projectId);
    await ref.read(locationRepositoryProvider).addPhoto(
          projectId: projectId,
          locationId: location.id,
          imagePath: relative,
        );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete "${location.name}"?'),
        content: const Text('This also deletes its scouting photos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ref
                  .read(locationRepositoryProvider)
                  .deleteLocation(projectId, location.id);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _PermitChip extends StatelessWidget {
  final PermitStatus status;
  final DateTime? expiresAt;
  final NotionColors notion;

  const _PermitChip({
    required this.status,
    this.expiresAt,
    required this.notion,
  });

  @override
  Widget build(BuildContext context) {
    var (label, color) = switch (status) {
      PermitStatus.none => ('No permit', notion.faint),
      PermitStatus.pending => ('Permit pending', const Color(0xFFC77D1E)),
      PermitStatus.approved => ('Permit approved', const Color(0xFF1D9D76)),
    };
    final expiry = expiresAt;
    if (status != PermitStatus.none && expiry != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final expiryDay = DateTime(expiry.year, expiry.month, expiry.day);
      if (expiryDay.isBefore(today)) {
        label = 'Permit expired ${DateFormat.MMMd().format(expiry)}';
        color = const Color(0xFFE0524A);
      } else {
        label = '$label · exp ${DateFormat.MMMd().format(expiry)}';
      }
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: notion.chip,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 12, color: notion.muted)),
        ],
      ),
    );
  }
}

class _AddPhotoButton extends StatelessWidget {
  final NotionColors notion;
  final VoidCallback onTap;

  const _AddPhotoButton({required this.notion, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        width: 110,
        height: 76,
        decoration: BoxDecoration(
          border: Border.all(color: notion.border),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_outlined, size: 12, color: notion.muted),
            const SizedBox(height: 4),
            Text('Add Photo',
                style: TextStyle(fontSize: 12, color: notion.muted)),
          ],
        ),
      ),
    );
  }
}
