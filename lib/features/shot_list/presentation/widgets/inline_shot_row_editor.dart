import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/utils/snackbar.dart';
import '../../../schedule/data/models/schedule_enums.dart';
import '../../../tags/data/models/tag_category.dart';
import '../../../tags/presentation/providers/tag_providers.dart';
import '../../../tags/presentation/widgets/tag_multi_select_field.dart';
import '../../data/models/option_value.dart';
import '../../data/models/shot.dart';
import '../providers/option_providers.dart';
import '../providers/shot_column_settings_provider.dart';
import '../providers/shot_list_provider.dart';
import 'option_dropdown_helpers.dart';
import 'shot_columns.dart';
import 'shot_image_suggestion_picker.dart';
import 'shot_reference_image.dart';

/// Spreadsheet-style, in-grid editable row for a shot.
///
/// Renders editable cells laid out to the exact same column widths as the
/// read-only table row, so the rows above and below stay visible and aligned
/// while a single row is being edited (like editing one row of an Excel sheet).
///
/// Only columns present in [columns] are edited here. Fields that aren't
/// columns (scene, location, duration, shoot day, notes) are preserved from
/// the existing shot on edit, or defaulted on add.
class InlineShotRowEditor extends ConsumerStatefulWidget {
  final String projectId;

  /// Existing shot to edit. When null the row is a blank "add" row.
  final Shot? shot;

  /// Scene number the new shot belongs to (add mode only).
  final String initialScene;

  /// Shot number to pre-fill (add mode only).
  final int initialShotNumber;

  /// Global serial number to display in the S.NO column while this row is
  /// being edited (computed by the screen from the full sorted list). Null
  /// shows a blank cell.
  final int? serialNumber;

  /// Columns currently shown in the table, already filtered to visible ones
  /// and in the user's chosen order, so the editable row lines up exactly
  /// with the read rows.
  final List<ShotColumn> columns;

  /// User-dragged column widths (see `ShotColumnSettings.widths`) -- must
  /// match the read-only rows and header so this row lines up with them
  /// while it's being edited.
  final Map<ShotColumn, double> columnWidths;

  /// Whether the table has switched to fixed, horizontally-scrollable column
  /// widths (see [shotColumnCell]) -- must match the read-only rows and
  /// header so this row lines up with them while it's being edited.
  final bool useFixedWidths;

  final void Function(Shot saved)? onSaved;
  final VoidCallback onCancel;

  const InlineShotRowEditor({
    Key? key,
    required this.projectId,
    required this.onCancel,
    this.shot,
    this.initialScene = '1',
    this.initialShotNumber = 1,
    this.serialNumber,
    this.useFixedWidths = false,
    this.columnWidths = const {},
    this.columns = const [
      ShotColumn.status,
      ShotColumn.image,
      ShotColumn.shot,
      ShotColumn.description,
      ShotColumn.camera,
      ShotColumn.shotSize,
      ShotColumn.shotType,
      ShotColumn.movement,
    ],
    this.onSaved,
  }) : super(key: key);

  bool get isEditing => shot != null;

  @override
  ConsumerState<InlineShotRowEditor> createState() =>
      InlineShotRowEditorState();
}

class InlineShotRowEditorState extends ConsumerState<InlineShotRowEditor> {
  /// Commits the row, matching what the checkmark button does. Exposed so
  /// callers holding a `GlobalKey<InlineShotRowEditorState>` (e.g. a
  /// Ctrl+S handler) can trigger a save on the currently open row.
  Future<void> save() => _save();

  late final TextEditingController _sceneController;
  late final TextEditingController _shotNumberController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _cameraController;
  late final TextEditingController _gearController;
  late final TextEditingController _setupMinutesController;
  late final TextEditingController _setupSecondsController;
  late final TextEditingController _shootMinutesController;
  late final TextEditingController _shootSecondsController;

  late List<String> _selectedCast;
  late Map<String, List<String>> _selectedCustomTagValues;

  late String _shotType;
  late String _cameraAngle;
  late String _cameraMovement;
  late String _status;
  late IntExt _intExt;
  late DayNight _dayNight;
  late bool _soundRequired;
  int? _priority;
  String? _imagePath;
  bool _saving = false;

  bool get _gearColumnVisible => widget.columns.contains(ShotColumn.gear);

  @override
  void initState() {
    super.initState();
    final shot = widget.shot;
    _sceneController =
        TextEditingController(text: shot?.sceneNumber ?? widget.initialScene);
    _shotNumberController = TextEditingController(
        text: '${shot?.shotNumber ?? widget.initialShotNumber}');
    _descriptionController =
        TextEditingController(text: shot?.description ?? '');
    _cameraController = TextEditingController(text: _initialCamera(shot));
    _selectedCast = [...?shot?.characters];
    _selectedCustomTagValues = {
      for (final entry in (shot?.customTagValues ?? const {}).entries)
        entry.key: [...entry.value],
    };
    _gearController =
        TextEditingController(text: shot?.equipment.join(', ') ?? '');
    _setupMinutesController =
        TextEditingController(text: '${shot?.setupTimeMinutes ?? 0}');
    _setupSecondsController =
        TextEditingController(text: '${shot?.setupTimeExtraSeconds ?? 0}');
    _shootMinutesController =
        TextEditingController(text: '${shot?.shootTimeMinutes ?? 0}');
    _shootSecondsController =
        TextEditingController(text: '${shot?.shootTimeExtraSeconds ?? 0}');
    _shotType = shot?.shotType ?? 'wideShot';
    _cameraAngle = shot?.cameraAngle ?? 'eyeLevel';
    _cameraMovement = shot?.cameraMovement ?? 'static';
    _status = shot?.status ?? 'planned';
    _intExt = shot?.intExt ?? IntExt.interior;
    _dayNight = shot?.dayNight ?? DayNight.day;
    _soundRequired = shot?.soundRequired ?? true;
    _priority = shot?.priority;
    _imagePath = shot?.referenceImageUrl;
  }

  static String _initialCamera(Shot? shot) {
    if (shot == null) return '';
    for (final eq in shot.equipment) {
      if (eq.toUpperCase().contains('CAM')) return eq;
    }
    return '';
  }

  @override
  void dispose() {
    _sceneController.dispose();
    _shotNumberController.dispose();
    _descriptionController.dispose();
    _cameraController.dispose();
    _gearController.dispose();
    _setupMinutesController.dispose();
    _setupSecondsController.dispose();
    _shootMinutesController.dispose();
    _shootSecondsController.dispose();
    super.dispose();
  }

  /// Custom categories currently visible as table columns, in their own
  /// order -- must match the read-only row's and header's iteration so the
  /// in-grid editor lines up under the right column.
  List<TagCategory> _visibleCustomCategories() {
    final all = ref.watch(customTagCategoriesProvider(widget.projectId));
    final visibleIds =
        ref.watch(shotColumnSettingsProvider).visibleCustomCategoryIds;
    return all.where((category) => visibleIds.contains(category.id)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customCategories = _visibleCustomCategories();
    // Highlight the active row like a selected spreadsheet row.
    return Container(
      color: theme.colorScheme.primary.withOpacity(0.06),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (final column in widget.columns)
              shotColumnCell(column, _cellFor(column),
                  useFixedWidths: widget.useFixedWidths,
                  width: widget.columnWidths[column]),
            for (final category in customCategories)
              shotCustomColumnCell(
                TagMultiSelectField(
                  dense: true,
                  label: category.name,
                  options:
                      ref.watch(tagValuesProvider(category.id)).valueOrNull ??
                          const [],
                  selectedNames:
                      _selectedCustomTagValues[category.id] ?? const [],
                  onChanged: (values) => setState(
                      () => _selectedCustomTagValues[category.id] = values),
                ),
                useFixedWidths: widget.useFixedWidths,
              ),

            // ACTIONS: save / cancel
            SizedBox(
              width: 40,
              child: _saving
                  ? const Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 32, minHeight: 28),
                          tooltip: 'Save',
                          icon: Icon(Icons.check,
                              size: 12, color: Colors.green[700]),
                          onPressed: _save,
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 32, minHeight: 28),
                          tooltip: 'Cancel',
                          icon: const Icon(Icons.close,
                              size: 12, color: Colors.grey),
                          onPressed: _saving ? null : widget.onCancel,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Editable widget for a given column (matches the read-row layout).
  Widget _cellFor(ShotColumn column) {
    switch (column) {
      case ShotColumn.serial:
        return Center(
          child: Text(
            widget.serialNumber != null ? '${widget.serialNumber}' : '',
            style: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
          ),
        );
      case ShotColumn.priority:
        return _buildPriorityCell();
      case ShotColumn.status:
        return _buildStatusCell(Theme.of(context));
      case ShotColumn.image:
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: _buildImageCell(),
        );
      case ShotColumn.scene:
        return _cellField(controller: _sceneController, hint: 'Scene');
      case ShotColumn.shot:
        return _cellField(
          controller: _shotNumberController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textStyle: const TextStyle(fontWeight: FontWeight.normal, fontSize: 12),
          hint: '#',
        );
      case ShotColumn.description:
        return _cellField(
          controller: _descriptionController,
          hint: 'Description',
          autofocus: !widget.isEditing,
          maxLines: 2,
        );
      case ShotColumn.camera:
        return _cellField(controller: _cameraController, hint: 'CAM A');
      case ShotColumn.shotSize:
        final options = ref.watch(shotSizeOptionsProvider(widget.projectId));
        return _optionCell(
          field: OptionField.shotSize,
          value: _shotType,
          options: options,
          labelOf: (o) => _shotSizeAbbr(o),
          onChanged: (v) => setState(() => _shotType = v),
        );
      case ShotColumn.shotType:
        final options = ref.watch(shotTypeOptionsProvider(widget.projectId));
        return _optionCell(
          field: OptionField.shotType,
          value: _cameraAngle,
          options: options,
          onChanged: (v) => setState(() => _cameraAngle = v),
        );
      case ShotColumn.movement:
        final options = ref.watch(movementOptionsProvider(widget.projectId));
        return _optionCell(
          field: OptionField.movement,
          value: _cameraMovement,
          options: options,
          onChanged: (v) => setState(() => _cameraMovement = v),
        );
      case ShotColumn.sceneSetting:
        return _buildSceneSettingCell();
      case ShotColumn.sound:
        return _enumCell<bool>(
          value: _soundRequired,
          values: const [true, false],
          labelOf: (v) => v ? 'Yes' : 'No',
          onChanged: (v) => setState(() => _soundRequired = v),
        );
      case ShotColumn.cast:
        return TagMultiSelectField(
          dense: true,
          label: 'Cast',
          options: ref.watch(castTagValuesProvider(widget.projectId)),
          selectedNames: _selectedCast,
          onChanged: (values) => setState(() => _selectedCast = values),
        );
      case ShotColumn.gear:
        return _cellField(controller: _gearController, hint: 'Gear');
      case ShotColumn.setupTime:
        return _timeCell(
          minutesController: _setupMinutesController,
          secondsController: _setupSecondsController,
        );
      case ShotColumn.shootTime:
        return _timeCell(
          minutesController: _shootMinutesController,
          secondsController: _shootSecondsController,
        );
      case ShotColumn.totalTime:
        return _buildTotalTimeCell();
    }
  }

  /// SETUP TIME / SHOOT TIME cell: a small "mm : ss" timer-style pair of
  /// number boxes instead of one plain minutes field.
  Widget _timeCell({
    required TextEditingController minutesController,
    required TextEditingController secondsController,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Expanded(
          child: _cellField(
            controller: minutesController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            hint: '00',
            textAlign: TextAlign.center,
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Text('m', style: TextStyle(fontSize: 12)),
        ),
        Expanded(
          child: _cellField(
            controller: secondsController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              _SecondsInputFormatter(),
            ],
            hint: '00',
            textAlign: TextAlign.center,
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(left: 2),
          child: Text('s', style: TextStyle(fontSize: 12)),
        ),
      ],
    );
  }

  /// PRIORITY cell: a dropdown of serial numbers from 1 up to the current
  /// total shot count in the project, plus a blank/"None" entry.
  Widget _buildPriorityCell() {
    final totalShots =
        ref.watch(shotListProvider(widget.projectId)).valueOrNull?.length ?? 0;
    final maxPriority =
        _priority != null && _priority! > totalShots ? _priority! : totalShots;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: _priority,
          isDense: true,
          isExpanded: true,
          focusColor: Colors.transparent,
          style: const TextStyle(fontSize: 12),
          onChanged: (v) => setState(() => _priority = v),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('—')),
            for (var i = 1; i <= maxPriority; i++)
              DropdownMenuItem<int?>(value: i, child: Text('$i')),
          ],
        ),
      ),
    );
  }

  /// INT/EXT + Day/Night crammed into one cell as two compact dropdowns.
  Widget _buildSceneSettingCell() {
    return Row(
      children: [
        Expanded(
          child: _enumCell<IntExt>(
            value: _intExt,
            values: IntExt.values,
            labelOf: (v) => v.label,
            onChanged: (v) => setState(() => _intExt = v),
          ),
        ),
        Expanded(
          child: _enumCell<DayNight>(
            value: _dayNight,
            values: DayNight.values,
            labelOf: (v) => v.label,
            onChanged: (v) => setState(() => _dayNight = v),
          ),
        ),
      ],
    );
  }

  /// Read-only: Total Time is derived from Setup + Shoot time.
  Widget _buildTotalTimeCell() {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _setupMinutesController,
        _setupSecondsController,
        _shootMinutesController,
        _shootSecondsController,
      ]),
      builder: (context, _) {
        final setupSeconds = (int.tryParse(_setupMinutesController.text) ?? 0) *
                60 +
            (int.tryParse(_setupSecondsController.text) ?? 0);
        final shootSeconds = (int.tryParse(_shootMinutesController.text) ?? 0) *
                60 +
            (int.tryParse(_shootSecondsController.text) ?? 0);
        return Text(formatShotSeconds(setupSeconds + shootSeconds),
            style: const TextStyle(fontSize: 12));
      },
    );
  }

  /// STATUS cell: a compact dropdown that shows the status label (like
  /// the read row) and reveals the full status labels in its menu, plus an
  /// "Add new status…" entry for defining a custom one on the fly.
  Widget _buildStatusCell(ThemeData theme) {
    final options = ref.watch(statusOptionsProvider(widget.projectId));
    final matchesValue = options.any((o) => o.key == _status);
    return Center(
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _status,
          isDense: true,
          isExpanded: true,
          focusColor: Colors.transparent,
          onChanged: (v) => _handleOptionSelected(
              OptionField.status, v, (key) => setState(() => _status = key)),
          // Must have exactly one entry per item below (DropdownButton
          // asserts the lengths match), including one for the sentinel --
          // it's never actually the selected value, but the list has to
          // line up positionally regardless.
          selectedItemBuilder: (context) => [
            if (!matchesValue) _statusRing(_status, options.colorFor(_status)),
            for (final o in options)
              _statusRing(o.label, o.colorValue ?? 0xFF9E9E9E),
            const SizedBox.shrink(),
          ],
          items: [
            if (!matchesValue)
              DropdownMenuItem<String>(value: _status, child: Text(_status)),
            for (final o in options)
              DropdownMenuItem<String>(
                value: o.key,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _statusDot(o.colorValue ?? 0xFF9E9E9E),
                    const SizedBox(width: 8),
                    Text(o.label),
                  ],
                ),
              ),
            const DropdownMenuItem<String>(
              value: addOptionSentinel,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 12),
                  SizedBox(width: 4),
                  Text('Add status…'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusRing(String label, int colorValue) {
    final color = Color(colorValue);
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.normal,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _statusDot(int colorValue) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: Color(colorValue),
        shape: BoxShape.circle,
      ),
    );
  }

  /// Generic dropdown for an [OptionField]-backed cell (Shot Size, Shot
  /// Type, Movement): shows every current value plus an "Add new…" entry
  /// that prompts for a label and creates a custom [OptionValue].
  Widget _optionCell({
    required OptionField field,
    required String value,
    required List<OptionValue> options,
    String Function(OptionValue)? labelOf,
    required ValueChanged<String> onChanged,
  }) {
    final matchesValue = options.any((o) => o.key == value);
    final label = labelOf ?? (o) => o.label;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          isExpanded: true,
          focusColor: Colors.transparent,
          style: const TextStyle(fontSize: 12),
          onChanged: (v) => _handleOptionSelected(field, v, onChanged),
          // Must have exactly one entry per item below (DropdownButton
          // asserts the lengths match), including one for the sentinel.
          selectedItemBuilder: (context) => [
            if (!matchesValue)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(value, overflow: TextOverflow.ellipsis),
              ),
            for (final o in options)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(label(o), overflow: TextOverflow.ellipsis),
              ),
            const SizedBox.shrink(),
          ],
          items: [
            if (!matchesValue)
              DropdownMenuItem<String>(value: value, child: Text(value)),
            for (final o in options)
              DropdownMenuItem<String>(value: o.key, child: Text(o.label)),
            const DropdownMenuItem<String>(
              value: addOptionSentinel,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 12),
                  SizedBox(width: 4),
                  Text('Add new…'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Shared handling for every [OptionField] dropdown: forwards a normal
  /// pick straight to [onChanged], or prompts for a new value's label when
  /// the "Add new…" sentinel is chosen.
  Future<void> _handleOptionSelected(
    OptionField field,
    String? picked,
    ValueChanged<String> onChanged,
  ) async {
    if (picked == null) return;
    if (picked != addOptionSentinel) {
      onChanged(picked);
      return;
    }
    final created =
        await promptAddOption(context, ref, field, widget.projectId);
    if (created != null) onChanged(created.key);
  }

  /// IMAGE cell: thumbnail with a tap-to-change affordance.
  Widget _buildImageCell() {
    return InkWell(
      onTap: _pickImage,
      borderRadius: BorderRadius.circular(4),
      child: Stack(
        children: [
          ShotReferenceImage(
            storedPath: _imagePath,
            width: 84,
            height: 48,
          ),
          Positioned(
            right: 2,
            bottom: 2,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Icon(
                (_imagePath == null || _imagePath!.isEmpty)
                    ? Icons.add_a_photo
                    : Icons.edit,
                size: 12,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cellField({
    required TextEditingController controller,
    String? hint,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    TextStyle? textStyle,
    TextAlign textAlign = TextAlign.start,
    bool autofocus = false,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      style: textStyle ?? const TextStyle(fontSize: 12),
      textAlign: textAlign,
      maxLines: maxLines,
      textInputAction:
          maxLines == 1 ? TextInputAction.next : TextInputAction.newline,
      onSubmitted: maxLines == 1 ? (_) => _save() : null,
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _enumCell<T>({
    required T value,
    required List<T> values,
    required String Function(T) labelOf,
    String Function(T)? menuLabelOf,
    required ValueChanged<T> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          isExpanded: true,
          focusColor: Colors.transparent,
          style: const TextStyle(fontSize: 12),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          selectedItemBuilder: (context) => values
              .map((v) => Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      labelOf(v),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ))
              .toList(),
          items: values
              .map((v) => DropdownMenuItem<T>(
                    value: v,
                    child: Text((menuLabelOf ?? labelOf)(v)),
                  ))
              .toList(),
        ),
      ),
    );
  }

  /// Abbreviation for a Shot Size option. Built-in values (matched by their
  /// original enum name) get their old fixed abbreviation; a user-added
  /// custom value falls back to its first letters.
  String _shotSizeAbbr(OptionValue option) {
    switch (option.key) {
      case 'wideShot':
        return 'WS';
      case 'mediumShot':
        return 'MS';
      case 'closeUp':
        return 'CU';
      case 'extremeCloseUp':
        return 'ECU';
      case 'twoShot':
        return '2S';
      case 'overTheShoulder':
        return 'OTS';
      case 'pov':
        return 'POV';
      case 'establishing':
        return 'EST';
      case 'insert':
        return 'INS';
      case 'other':
        return 'OTH';
      default:
        final label = option.label;
        return label.length <= 4
            ? label.toUpperCase()
            : label.substring(0, 4).toUpperCase();
    }
  }

  Future<void> _pickImage() async {
    final relativePath = await showShotImageSuggestionPicker(
      context,
      ref,
      projectId: widget.projectId,
      shotTypeKey: _shotType,
      showDevicePicker: true,
    );
    if (relativePath != null && mounted) {
      setState(() => _imagePath = relativePath);
    }
  }

  /// When the Gear column is visible it owns the full equipment list (as
  /// free-form comma-separated text); otherwise Camera continues to just
  /// edit the one "CAM" entry within the existing list.
  List<String> _buildEquipment() {
    if (_gearColumnVisible) {
      return _splitCommaList(_gearController.text);
    }
    final existing = widget.shot?.equipment ?? const <String>[];
    final others =
        existing.where((e) => !e.toUpperCase().contains('CAM')).toList();
    final cam = _cameraController.text.trim();
    return cam.isEmpty ? others : [cam, ...others];
  }

  List<String> _splitCommaList(String text) =>
      text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  Future<void> _save() async {
    if (_saving) return;

    final shotNumber = int.tryParse(_shotNumberController.text.trim());
    if (shotNumber == null || shotNumber <= 0) {
      showErrorSnackBar(context, 'Shot number must be a positive number');
      return;
    }
    if (_descriptionController.text.trim().isEmpty) {
      showErrorSnackBar(context, 'Description is required');
      return;
    }
    if (_sceneController.text.trim().isEmpty) {
      showErrorSnackBar(context, 'Scene is required');
      return;
    }

    setState(() => _saving = true);

    final now = DateTime.now();
    final existing = widget.shot;
    final shot = Shot(
      id: existing?.id ?? '',
      projectId: widget.projectId,
      sceneNumber: _sceneController.text.trim(),
      shotNumber: shotNumber,
      shotType: _shotType,
      cameraAngle: _cameraAngle,
      cameraMovement: _cameraMovement,
      description: _descriptionController.text.trim(),
      location: existing?.location ?? '',
      characters: widget.columns.contains(ShotColumn.cast)
          ? _selectedCast
          : existing?.characters ?? const [],
      equipment: _buildEquipment(),
      estimatedDuration: existing?.estimatedDuration ?? 30,
      status: _status,
      referenceImageUrl: _imagePath,
      notes: existing?.notes,
      dayNumber: existing?.dayNumber,
      intExt: _intExt,
      dayNight: _dayNight,
      soundRequired: _soundRequired,
      setupTimeMinutes: int.tryParse(_setupMinutesController.text.trim()) ?? 0,
      setupTimeExtraSeconds:
          _clampSeconds(int.tryParse(_setupSecondsController.text.trim())),
      shootTimeMinutes: int.tryParse(_shootMinutesController.text.trim()) ?? 0,
      shootTimeExtraSeconds:
          _clampSeconds(int.tryParse(_shootSecondsController.text.trim())),
      orderIndex: existing?.orderIndex ?? now.microsecondsSinceEpoch,
      priority: _priority,
      customTagValues: _selectedCustomTagValues,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    try {
      final repository = ref.read(shotListRepositoryProvider);
      final Shot saved;
      if (existing == null) {
        saved = await repository.createShot(shot);
      } else {
        await repository.updateShot(shot);
        saved = shot;
      }
      if (mounted) {
        widget.onSaved?.call(saved);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showErrorSnackBar(context, 'Failed to save shot: $error');
      }
    }
  }

  /// Keeps a parsed seconds field within 0-59 (the field only limits digit
  /// count during typing -- this is the save-time backstop).
  int _clampSeconds(int? value) => (value ?? 0).clamp(0, 59);
}

/// Restricts a seconds field to 0-59 as the user types (two digits max, and
/// caps anything typed above 59).
class _SecondsInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) return newValue;
    final parsed = int.tryParse(newValue.text);
    if (parsed == null) return oldValue;
    if (newValue.text.length > 2 || parsed > 59) return oldValue;
    return newValue;
  }
}
