import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfx/pdfx.dart';

import '../../../../core/services/pdf_storage_provider.dart';
import '../../../../shared/utils/snackbar.dart';
import '../../../project/presentation/providers/project_provider.dart';
import '../../../screenplay/presentation/providers/screenplay_provider.dart';
import '../../../screenplay/presentation/screens/screenplay_editor.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';

/// Which face of the Script tab is showing when a project has both a
/// written screenplay and an imported PDF.
enum _ScriptView { editor, pdf }

/// Script tab: write the screenplay in the built-in editor, import a PDF
/// (e.g. the shooting script) to view it in-app, or both — with a toggle
/// between the two when both exist.
class ScriptViewerTab extends ConsumerStatefulWidget {
  final String projectId;

  const ScriptViewerTab({Key? key, required this.projectId}) : super(key: key);

  @override
  ConsumerState<ScriptViewerTab> createState() => _ScriptViewerTabState();
}

class _ScriptViewerTabState extends ConsumerState<ScriptViewerTab> {
  PdfController? _controller;
  String? _loadedPath;
  bool _importing = false;

  /// The user's last explicit editor/PDF choice; only consulted when both
  /// a screenplay and an imported PDF exist.
  _ScriptView? _preferredView;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _ensureControllerFor(String absolutePath) {
    if (_loadedPath == absolutePath) {
      return;
    }
    _controller?.dispose();
    _controller = PdfController(document: PdfDocument.openFile(absolutePath));
    _loadedPath = absolutePath;
  }

  Future<void> _importPdf() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    final pickedPath = result?.files.single.path;
    if (pickedPath == null) {
      return;
    }

    setState(() => _importing = true);
    try {
      final project = ref.read(projectProvider(widget.projectId));
      if (project == null) {
        return;
      }
      final storage = ref.read(pdfStorageProvider);

      // Replace any previously imported script for this project.
      if (project.scriptPdfPath != null) {
        await storage.delete(project.scriptPdfPath!);
      }
      final relativePath =
          await storage.importFile(pickedPath, widget.projectId);

      await ref
          .read(shotListRepositoryProvider)
          .updateProject(project.copyWith(scriptPdfPath: relativePath));

      if (mounted) {
        setState(() => _preferredView = _ScriptView.pdf);
        showInfoSnackBar(context, 'Script imported');
      }
    } catch (error) {
      if (mounted) {
        showErrorSnackBar(context, 'Failed to import PDF: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _importing = false);
      }
    }
  }

  Future<void> _removePdf() async {
    final project = ref.read(projectProvider(widget.projectId));
    final scriptPath = project?.scriptPdfPath;
    if (project == null || scriptPath == null) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove Script?'),
        content: const Text(
            'This removes the imported PDF from this project. It cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    await ref.read(pdfStorageProvider).delete(scriptPath);
    await ref
        .read(shotListRepositoryProvider)
        .updateProject(project.copyWith(clearScriptPdfPath: true));

    _controller?.dispose();
    _controller = null;
    _loadedPath = null;

    if (mounted) {
      showInfoSnackBar(context, 'Script removed');
    }
  }

  /// Opens the screenplay editor, creating the project's (empty) screenplay
  /// document on first use.
  Future<void> _openEditor() async {
    final project = ref.read(projectProvider(widget.projectId));
    await ref.read(screenplayRepositoryProvider).getOrCreateDocument(
          widget.projectId,
          defaultTitle: project?.name ?? 'Untitled Screenplay',
        );
    if (mounted) {
      setState(() => _preferredView = _ScriptView.editor);
    }
  }

  @override
  Widget build(BuildContext context) {
    final project = ref.watch(projectProvider(widget.projectId));
    final documentAsync =
        ref.watch(screenplayDocumentProvider(widget.projectId));
    final scriptPath = project?.scriptPdfPath;
    final document = documentAsync.valueOrNull;
    final hasPdf = scriptPath != null;
    final hasDocument = document != null;

    if (!hasPdf && documentAsync.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!hasPdf && !hasDocument) {
      return Scaffold(body: _buildEmptyState(context));
    }

    final view = hasDocument && hasPdf
        ? (_preferredView ?? _ScriptView.editor)
        : (hasDocument ? _ScriptView.editor : _ScriptView.pdf);

    if (view == _ScriptView.editor) {
      return ScreenplayEditor(
        document: document!,
        onSwitchToPdf: hasPdf
            ? () => setState(() => _preferredView = _ScriptView.pdf)
            : null,
        onImportPdf: hasPdf || _importing ? null : _importPdf,
      );
    }

    return _buildPdfViewer(context, scriptPath!, hasDocument);
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.description_outlined,
              size: 64,
              color: theme.colorScheme.primary.withOpacity(0.4),
            ),
            const SizedBox(height: 16),
            const Text(
              'No script yet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.normal),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Write your screenplay in the built-in editor,\n'
              'or import an existing script as a PDF.',
              style: TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _openEditor,
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Write Screenplay'),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: _importing ? null : _importPdf,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(_importing ? 'Importing…' : 'Import PDF'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPdfViewer(
      BuildContext context, String scriptPath, bool hasDocument) {
    final absolutePath = ref.read(pdfStorageProvider).resolve(scriptPath);
    _ensureControllerFor(absolutePath);
    final controller = _controller!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Script'),
        elevation: 0,
        actions: [
          PdfPageNumber(
            controller: controller,
            builder: (_, loadingState, page, pagesCount) => Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('$page / ${pagesCount ?? '-'}'),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_note),
            tooltip:
                hasDocument ? 'Open screenplay editor' : 'Write screenplay',
            onPressed: _openEditor,
          ),
          IconButton(
            icon: const Icon(Icons.file_open_outlined),
            tooltip: 'Replace script',
            onPressed: _importing ? null : _importPdf,
          ),
          IconButton(
            icon: Icon(Icons.delete_outline,
                color: Theme.of(context).colorScheme.error),
            tooltip: 'Remove script',
            onPressed: _removePdf,
          ),
        ],
      ),
      body: PdfView(
        controller: controller,
        scrollDirection: Axis.vertical,
        builders: PdfViewBuilders<DefaultBuilderOptions>(
          options: const DefaultBuilderOptions(),
          documentLoaderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          pageLoaderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          errorBuilder: (_, error) => Center(child: Text('$error')),
        ),
      ),
    );
  }
}
