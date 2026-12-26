import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../shot_list/data/repository.dart';
import '../../../shot_list/presentation/providers/shot_list_provider.dart';
import '../../data/models/schedule_day.dart';
import '../../data/models/schedule_strip.dart';
import '../../data/repository.dart';

/// Provider for the singleton ScheduleRepository.
final scheduleRepositoryProvider = Provider<ScheduleRepository>((ref) {
  return ScheduleRepository(appDatabase: ref.watch(appDatabaseProvider));
});

/// Real-time stream of shooting days for a project.
final scheduleDaysProvider =
    StreamProvider.family<List<ScheduleDay>, String>((ref, projectId) {
  final repository = ref.watch(scheduleRepositoryProvider);
  return repository.watchDays(projectId);
});

/// Real-time stream of scene strips for a project.
final scheduleStripsProvider =
    StreamProvider.family<List<ScheduleStrip>, String>((ref, projectId) {
  final repository = ref.watch(scheduleRepositoryProvider);
  return repository.watchStrips(projectId);
});

/// A single stripboard row: either a day header or a scene strip.
sealed class StripboardRow {
  const StripboardRow();
}

class DayHeaderRow extends StripboardRow {
  final ScheduleDay day;
  final int totalMinutes;

  const DayHeaderRow(this.day, this.totalMinutes);
}

class BoneyardHeaderRow extends StripboardRow {
  const BoneyardHeaderRow();
}

class StripRow extends StripboardRow {
  final ScheduleStrip strip;
  final int estimatedMinutes;

  const StripRow(this.strip, this.estimatedMinutes);
}

/// Per-strip effective duration: manual override if set, else the sum of
/// shot estimatedDuration (seconds) for shots in that scene, in minutes.
final stripDurationProvider =
    Provider.family<int, (String projectId, ScheduleStrip strip)>((ref, args) {
  final (projectId, strip) = args;
  if (strip.estimatedMinutes > 0) {
    return strip.estimatedMinutes;
  }
  final shots = ref.watch(
    shotsInSceneProvider((projectId, strip.sceneNumber)),
  );
  final totalSeconds = ShotListRepository.calculateTotalDuration(shots);
  return (totalSeconds / 60).ceil();
});

/// The full stripboard as a flat, ordered list of rows: each day header
/// followed by its strips, then a boneyard header followed by unscheduled
/// strips. This shape is what the single flat ReorderableListView renders.
final stripboardProvider =
    Provider.family<List<StripboardRow>, String>((ref, projectId) {
  final daysAsync = ref.watch(scheduleDaysProvider(projectId));
  final stripsAsync = ref.watch(scheduleStripsProvider(projectId));

  final days = daysAsync.valueOrNull ?? [];
  final strips = stripsAsync.valueOrNull ?? [];

  final rows = <StripboardRow>[];
  for (final day in [...days]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex))) {
    final dayStrips = strips.where((s) => s.dayId == day.id).toList()
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    var total = 0;
    for (final strip in dayStrips) {
      total += ref.watch(stripDurationProvider((projectId, strip)));
    }
    rows.add(DayHeaderRow(day, total));
    for (final strip in dayStrips) {
      rows.add(StripRow(strip, ref.watch(stripDurationProvider((projectId, strip)))));
    }
  }

  final unscheduled = strips.where((s) => s.dayId == null).toList()
    ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  rows.add(const BoneyardHeaderRow());
  for (final strip in unscheduled) {
    rows.add(StripRow(strip, ref.watch(stripDurationProvider((projectId, strip)))));
  }

  return rows;
});
