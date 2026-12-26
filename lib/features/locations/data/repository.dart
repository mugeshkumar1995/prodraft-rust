import 'dart:async';

import 'package:logger/logger.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/image_storage_service.dart';
import 'models/location.dart';
import 'models/location_photo.dart';

/// Repository for scouted locations and their photos.
class LocationRepository {
  static const _locationsTable = AppDatabase.locationsTable;
  static const _photosTable = AppDatabase.locationPhotosTable;
  static const _uuid = Uuid();

  final AppDatabase _appDatabase;
  final Logger _logger;
  final StreamController<List<Location>> _locationsController =
      StreamController<List<Location>>.broadcast();
  final StreamController<List<LocationPhoto>> _photosController =
      StreamController<List<LocationPhoto>>.broadcast();

  LocationRepository({required AppDatabase appDatabase, Logger? logger})
      : _appDatabase = appDatabase,
        _logger = logger ?? Logger();

  Future<Database> get _db => _appDatabase.database;

  // --- locations -----------------------------------------------------------

  Stream<List<Location>> watchLocations(String projectId) {
    _emitLocations(projectId);
    return _locationsController.stream;
  }

  /// Re-runs both queries and re-emits, picking up rows written by another
  /// app instance (the streams otherwise only update on local writes).
  Future<void> refresh(String projectId) async {
    await _emitLocations(projectId);
    await _emitPhotos(projectId);
  }

  Future<List<Location>> fetchLocations(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _locationsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_locationFromRow).toList();
  }

  Future<Location> createLocation(Location location) async {
    final db = await _db;
    final now = DateTime.now();
    final id = location.id.isEmpty ? _uuid.v4() : location.id;
    final withId = location.copyWith(id: id, updatedAt: now);
    await db.insert(_locationsTable, _locationToRow(withId));
    await _emitLocations(location.projectId);
    return withId;
  }

  Future<void> updateLocation(Location location) async {
    final db = await _db;
    final updated = location.copyWith(updatedAt: DateTime.now());
    await db.update(
      _locationsTable,
      _locationToRow(updated),
      where: 'projectId = ? AND id = ?',
      whereArgs: [location.projectId, location.id],
    );
    await _emitLocations(location.projectId);
  }

  /// Deletes a location, its photo rows, and the photo files on disk.
  Future<void> deleteLocation(String projectId, String locationId) async {
    final db = await _db;
    final photoRows = await db.query(
      _photosTable,
      columns: ['imagePath'],
      where: 'projectId = ? AND locationId = ?',
      whereArgs: [projectId, locationId],
    );
    await db.transaction((txn) async {
      await txn.delete(
        _photosTable,
        where: 'projectId = ? AND locationId = ?',
        whereArgs: [projectId, locationId],
      );
      await txn.delete(
        _locationsTable,
        where: 'projectId = ? AND id = ?',
        whereArgs: [projectId, locationId],
      );
    });
    for (final row in photoRows) {
      await ImageStorageService.instance.delete(row['imagePath']! as String);
    }
    await _emitLocations(projectId);
    await _emitPhotos(projectId);
  }

  // --- photos --------------------------------------------------------------

  Stream<List<LocationPhoto>> watchPhotos(String projectId) {
    _emitPhotos(projectId);
    return _photosController.stream;
  }

  Future<List<LocationPhoto>> fetchPhotos(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      _photosTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
      orderBy: 'orderIndex ASC',
    );
    return rows.map(_photoFromRow).toList();
  }

  /// Records an already-imported managed image as a photo of [locationId].
  Future<LocationPhoto> addPhoto({
    required String projectId,
    required String locationId,
    required String imagePath,
  }) async {
    final db = await _db;
    final now = DateTime.now();
    final photo = LocationPhoto(
      id: _uuid.v4(),
      projectId: projectId,
      locationId: locationId,
      imagePath: imagePath,
      orderIndex: now.microsecondsSinceEpoch,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert(_photosTable, _photoToRow(photo));
    await _emitPhotos(projectId);
    return photo;
  }

  /// Deletes a photo row and its file on disk.
  Future<void> deletePhoto(String projectId, LocationPhoto photo) async {
    final db = await _db;
    await db.delete(
      _photosTable,
      where: 'projectId = ? AND id = ?',
      whereArgs: [projectId, photo.id],
    );
    await ImageStorageService.instance.delete(photo.imagePath);
    await _emitPhotos(projectId);
  }

  Future<void> deleteProjectData(DatabaseExecutor txn, String projectId) async {
    await txn.delete(
      _photosTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
    await txn.delete(
      _locationsTable,
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  // --- helpers -------------------------------------------------------------

  Future<void> _emitLocations(String projectId) async {
    try {
      final locations = await fetchLocations(projectId);
      if (!_locationsController.isClosed) {
        _locationsController.add(locations);
      }
    } catch (error, stackTrace) {
      _logger.e('Locations stream error', error: error, stackTrace: stackTrace);
      if (!_locationsController.isClosed) {
        _locationsController.addError(error, stackTrace);
      }
    }
  }

  Future<void> _emitPhotos(String projectId) async {
    try {
      final photos = await fetchPhotos(projectId);
      if (!_photosController.isClosed) {
        _photosController.add(photos);
      }
    } catch (error, stackTrace) {
      _logger.e('Location photos stream error',
          error: error, stackTrace: stackTrace);
      if (!_photosController.isClosed) {
        _photosController.addError(error, stackTrace);
      }
    }
  }

  Map<String, Object?> _locationToRow(Location location) {
    return {
      'id': location.id,
      'projectId': location.projectId,
      'name': location.name,
      'address': location.address,
      'permitStatus': location.permitStatus.name,
      'permitExpiresAt': location.permitExpiresAt?.millisecondsSinceEpoch,
      'notes': location.notes,
      'orderIndex': location.orderIndex,
      'createdAt': location.createdAt.millisecondsSinceEpoch,
      'updatedAt': location.updatedAt.millisecondsSinceEpoch,
    };
  }

  Location _locationFromRow(Map<String, Object?> row) {
    return Location(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      name: row['name']! as String,
      address: (row['address'] as String?) ?? '',
      permitStatus: PermitStatus.values
          .firstWhere((v) => v.name == row['permitStatus']! as String),
      permitExpiresAt: row['permitExpiresAt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              row['permitExpiresAt']! as int),
      notes: (row['notes'] as String?) ?? '',
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }

  Map<String, Object?> _photoToRow(LocationPhoto photo) {
    return {
      'id': photo.id,
      'projectId': photo.projectId,
      'locationId': photo.locationId,
      'imagePath': photo.imagePath,
      'orderIndex': photo.orderIndex,
      'createdAt': photo.createdAt.millisecondsSinceEpoch,
      'updatedAt': photo.updatedAt.millisecondsSinceEpoch,
    };
  }

  LocationPhoto _photoFromRow(Map<String, Object?> row) {
    return LocationPhoto(
      id: row['id']! as String,
      projectId: row['projectId']! as String,
      locationId: row['locationId']! as String,
      imagePath: row['imagePath']! as String,
      orderIndex: row['orderIndex']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['createdAt']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updatedAt']! as int),
    );
  }
}
