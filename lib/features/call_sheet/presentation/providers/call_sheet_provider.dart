import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../data/models/call_sheet.dart';
import '../../data/models/call_sheet_cast_member.dart';
import '../../data/models/call_sheet_crew_member.dart';
import '../../data/models/call_sheet_scene.dart';
import '../../data/repository.dart';

/// Provider for the singleton CallSheetRepository.
final callSheetRepositoryProvider = Provider<CallSheetRepository>((ref) {
  return CallSheetRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of call sheets for a project.
final callSheetsProvider =
    StreamProvider.family<List<CallSheet>, String>((ref, projectId) {
  final repository = ref.watch(callSheetRepositoryProvider);
  return repository.watchCallSheets(projectId);
});

/// Real-time stream of all scene rows across a project's call sheets.
final callSheetScenesProvider =
    StreamProvider.family<List<CallSheetScene>, String>((ref, projectId) {
  final repository = ref.watch(callSheetRepositoryProvider);
  return repository.watchScenes(projectId);
});

/// Real-time stream of all cast rows across a project's call sheets.
final callSheetCastProvider =
    StreamProvider.family<List<CallSheetCastMember>, String>((ref, projectId) {
  final repository = ref.watch(callSheetRepositoryProvider);
  return repository.watchCast(projectId);
});

/// Real-time stream of all crew rows across a project's call sheets.
final callSheetCrewProvider =
    StreamProvider.family<List<CallSheetCrewMember>, String>((ref, projectId) {
  final repository = ref.watch(callSheetRepositoryProvider);
  return repository.watchCrew(projectId);
});

/// This call sheet's scenes, sorted by orderIndex.
final callSheetSceneRowsProvider =
    Provider.family<List<CallSheetScene>, (String projectId, String callSheetId)>(
        (ref, args) {
  final (projectId, callSheetId) = args;
  final scenes = ref.watch(callSheetScenesProvider(projectId)).valueOrNull ?? [];
  return scenes.where((s) => s.callSheetId == callSheetId).toList()
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
});

/// This call sheet's cast rows, sorted by orderIndex.
final callSheetCastRowsProvider = Provider.family<List<CallSheetCastMember>,
    (String projectId, String callSheetId)>((ref, args) {
  final (projectId, callSheetId) = args;
  final cast = ref.watch(callSheetCastProvider(projectId)).valueOrNull ?? [];
  return cast.where((c) => c.callSheetId == callSheetId).toList()
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
});

/// This call sheet's crew rows, sorted by orderIndex.
final callSheetCrewRowsProvider = Provider.family<List<CallSheetCrewMember>,
    (String projectId, String callSheetId)>((ref, args) {
  final (projectId, callSheetId) = args;
  final crew = ref.watch(callSheetCrewProvider(projectId)).valueOrNull ?? [];
  return crew.where((c) => c.callSheetId == callSheetId).toList()
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
});
