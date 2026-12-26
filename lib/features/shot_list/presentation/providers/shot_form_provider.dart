import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';

import '../../data/models/shot.dart';
import 'shot_list_provider.dart';

final _logger = Logger();

/// State for add/edit shot form
class ShotFormState {
  /// The shot being edited (null if creating new)
  final Shot? editingShot;

  /// Current form field values
  final String sceneNumber;
  final int shotNumber;
  final String shotType;
  final String cameraAngle;
  final String cameraMovement;
  final String description;
  final String location;
  final List<String> characters;
  final List<String> equipment;
  final int estimatedDuration; // in seconds
  final String status;
  final String? referenceImageUrl;
  final String? notes;
  final int? dayNumber;
  final int orderIndex;

  /// Image file selected for upload
  final File? imageFile;

  /// Upload state for reference image
  final AsyncValue<String>? imageUploadState; // String is the download URL

  /// Form validation errors by field
  final Map<String, String> validationErrors;

  /// True if form has been submitted/touched
  final bool isSubmitted;

  const ShotFormState({
    this.editingShot,
    this.sceneNumber = '',
    this.shotNumber = 1,
    required this.shotType,
    required this.cameraAngle,
    required this.cameraMovement,
    this.description = '',
    this.location = '',
    this.characters = const [],
    this.equipment = const [],
    this.estimatedDuration = 30,
    required this.status,
    this.referenceImageUrl,
    this.notes,
    this.dayNumber,
    this.orderIndex = 0,
    this.imageFile,
    this.imageUploadState,
    this.validationErrors = const {},
    this.isSubmitted = false,
  });

  /// Creates a copy with modified fields
  ShotFormState copyWith({
    Shot? editingShot,
    String? sceneNumber,
    int? shotNumber,
    String? shotType,
    String? cameraAngle,
    String? cameraMovement,
    String? description,
    String? location,
    List<String>? characters,
    List<String>? equipment,
    int? estimatedDuration,
    String? status,
    String? referenceImageUrl,
    String? notes,
    int? dayNumber,
    int? orderIndex,
    File? imageFile,
    AsyncValue<String>? imageUploadState,
    Map<String, String>? validationErrors,
    bool? isSubmitted,
  }) {
    return ShotFormState(
      editingShot: editingShot ?? this.editingShot,
      sceneNumber: sceneNumber ?? this.sceneNumber,
      shotNumber: shotNumber ?? this.shotNumber,
      shotType: shotType ?? this.shotType,
      cameraAngle: cameraAngle ?? this.cameraAngle,
      cameraMovement: cameraMovement ?? this.cameraMovement,
      description: description ?? this.description,
      location: location ?? this.location,
      characters: characters ?? this.characters,
      equipment: equipment ?? this.equipment,
      estimatedDuration: estimatedDuration ?? this.estimatedDuration,
      status: status ?? this.status,
      referenceImageUrl: referenceImageUrl ?? this.referenceImageUrl,
      notes: notes ?? this.notes,
      dayNumber: dayNumber ?? this.dayNumber,
      orderIndex: orderIndex ?? this.orderIndex,
      imageFile: imageFile ?? this.imageFile,
      imageUploadState: imageUploadState ?? this.imageUploadState,
      validationErrors: validationErrors ?? this.validationErrors,
      isSubmitted: isSubmitted ?? this.isSubmitted,
    );
  }

  /// Clears all form data
  ShotFormState clear() {
    return ShotFormState(
      shotType: 'wideShot',
      cameraAngle: 'eyeLevel',
      cameraMovement: 'static',
      status: 'planned',
    );
  }

  /// Builds a Shot object from current form state
  /// Used for saving to Firestore
  Shot buildShot({
    required String id,
    required String projectId,
  }) {
    return Shot(
      id: id,
      projectId: projectId,
      sceneNumber: sceneNumber,
      shotNumber: shotNumber,
      shotType: shotType,
      cameraAngle: cameraAngle,
      cameraMovement: cameraMovement,
      description: description,
      location: location,
      characters: characters,
      equipment: equipment,
      estimatedDuration: estimatedDuration,
      status: status,
      referenceImageUrl: referenceImageUrl,
      notes: notes,
      dayNumber: dayNumber,
      orderIndex: orderIndex,
      createdAt: editingShot?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }
}

/// Notifier for managing shot form state
class ShotFormNotifier extends StateNotifier<ShotFormState> {
  ShotFormNotifier()
      : super(
          ShotFormState(
            shotType: 'wideShot',
            cameraAngle: 'eyeLevel',
            cameraMovement: 'static',
            status: 'planned',
          ),
        );

  /// Initialize form for creating a new shot
  void initializeForCreate() {
    _logger.i('Initializing form for new shot');
    state = state.clear();
  }

  /// Initialize form for editing an existing shot
  void initializeForEdit(Shot shot) {
    _logger.i('Initializing form for editing shot: ${shot.displayName}');
    state = ShotFormState(
      editingShot: shot,
      sceneNumber: shot.sceneNumber,
      shotNumber: shot.shotNumber,
      shotType: shot.shotType,
      cameraAngle: shot.cameraAngle,
      cameraMovement: shot.cameraMovement,
      description: shot.description,
      location: shot.location,
      characters: shot.characters,
      equipment: shot.equipment,
      estimatedDuration: shot.estimatedDuration,
      status: shot.status,
      referenceImageUrl: shot.referenceImageUrl,
      notes: shot.notes,
      dayNumber: shot.dayNumber,
      orderIndex: shot.orderIndex,
    );
  }

  /// Update a single form field
  void updateField(String fieldName, dynamic value) {
    _logger.d('Updating field: $fieldName = $value');

    switch (fieldName) {
      case 'sceneNumber':
        state = state.copyWith(sceneNumber: value as String);
        break;
      case 'shotNumber':
        state = state.copyWith(shotNumber: value as int);
        break;
      case 'shotType':
        state = state.copyWith(shotType: value as String);
        break;
      case 'cameraAngle':
        state = state.copyWith(cameraAngle: value as String);
        break;
      case 'cameraMovement':
        state = state.copyWith(cameraMovement: value as String);
        break;
      case 'description':
        state = state.copyWith(description: value as String);
        break;
      case 'location':
        state = state.copyWith(location: value as String);
        break;
      case 'characters':
        state = state.copyWith(characters: value as List<String>);
        break;
      case 'equipment':
        state = state.copyWith(equipment: value as List<String>);
        break;
      case 'estimatedDuration':
        state = state.copyWith(estimatedDuration: value as int);
        break;
      case 'status':
        state = state.copyWith(status: value as String);
        break;
      case 'notes':
        state = state.copyWith(notes: value as String);
        break;
      case 'dayNumber':
        state = state.copyWith(dayNumber: value as int?);
        break;
      default:
        _logger.w('Unknown field: $fieldName');
    }

    // Clear validation error for this field when user modifies it
    if (state.validationErrors.containsKey(fieldName)) {
      final updatedErrors = Map<String, String>.from(state.validationErrors);
      updatedErrors.remove(fieldName);
      state = state.copyWith(validationErrors: updatedErrors);
    }
  }

  /// Add character to characters list
  void addCharacter(String character) {
    if (character.isNotEmpty && !state.characters.contains(character)) {
      _logger.i('Adding character: $character');
      state = state.copyWith(
        characters: [...state.characters, character],
      );
    }
  }

  /// Remove character from characters list
  void removeCharacter(String character) {
    _logger.i('Removing character: $character');
    state = state.copyWith(
      characters: state.characters.where((c) => c != character).toList(),
    );
  }

  /// Add equipment to equipment list
  void addEquipment(String equipment) {
    if (equipment.isNotEmpty && !state.equipment.contains(equipment)) {
      _logger.i('Adding equipment: $equipment');
      state = state.copyWith(
        equipment: [...state.equipment, equipment],
      );
    }
  }

  /// Remove equipment from equipment list
  void removeEquipment(String equipment) {
    _logger.i('Removing equipment: $equipment');
    state = state.copyWith(
      equipment: state.equipment.where((e) => e != equipment).toList(),
    );
  }

  /// Set selected image file and clear upload state
  void selectImage(File imageFile) {
    _logger.i('Image selected for upload');
    state = state.copyWith(
      imageFile: imageFile,
      imageUploadState: null,
    );
  }

  /// Clear selected image
  void clearImage() {
    _logger.i('Clearing selected image');
    state = state.copyWith(
      imageFile: null,
      imageUploadState: null,
    );
  }

  /// Validate form and return true if valid
  ///
  /// Sets validationErrors in state
  bool validateForm() {
    _logger.i('Validating form');

    final errors = <String, String>{};

    if (state.sceneNumber.trim().isEmpty) {
      errors['sceneNumber'] = 'Scene number is required';
    }

    if (state.shotNumber <= 0) {
      errors['shotNumber'] = 'Shot number must be positive';
    }

    if (state.description.trim().isEmpty) {
      errors['description'] = 'Description is required';
    }

    if (state.estimatedDuration < 0 || state.estimatedDuration > 600) {
      errors['estimatedDuration'] =
          'Duration must be between 0 and 600 seconds';
    }

    state = state.copyWith(
      validationErrors: errors,
      isSubmitted: true,
    );

    final isValid = errors.isEmpty;
    _logger.i('Form validation result: ${isValid ? "VALID" : "INVALID"}');

    return isValid;
  }

  /// Reset form to initial state
  void reset() {
    _logger.i('Resetting form');
    state = state.clear();
  }

  /// Gets validation error for a field (null if no error)
  String? getError(String fieldName) {
    return state.validationErrors[fieldName];
  }

  /// Check if a field has been touched and has an error
  bool hasError(String fieldName) {
    return state.isSubmitted && state.validationErrors.containsKey(fieldName);
  }
}

/// Provider for shot form state management
final shotFormProvider =
    StateNotifierProvider<ShotFormNotifier, ShotFormState>((ref) {
  return ShotFormNotifier();
});

/// Provider for handling shot save operation
/// Returns AsyncValue indicating loading/error/success state
final saveShotProvider = FutureProvider.family<Shot, String>((ref, projectId) async {
  final formState = ref.watch(shotFormProvider);
  final repository = ref.watch(shotListRepositoryProvider);

  // Validate form first
  final formNotifier = ref.read(shotFormProvider.notifier);
  if (!formNotifier.validateForm()) {
    throw Exception('Form validation failed');
  }

  // Build shot from form
  final shot = formState.buildShot(
    id: formState.editingShot?.id ?? '',
    projectId: projectId,
  );

  // Save shot
  if (shot.id.isEmpty) {
    _logger.i('Creating new shot');
    return repository.createShot(shot);
  } else {
    _logger.i('Updating existing shot: ${shot.displayName}');
    await repository.updateShot(shot);
    return shot;
  }
});

/// Provider for handling shot deletion
final deleteShotProvider =
    FutureProvider.family<void, (String projectId, String shotId)>(
        (ref, params) async {
  final (projectId, shotId) = params;
  final repository = ref.watch(shotListRepositoryProvider);

  _logger.i('Deleting shot: $shotId');
  await repository.deleteShot(projectId, shotId);
});
