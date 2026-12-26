import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../schedule/data/models/schedule_enums.dart';
import '../providers/option_providers.dart';
import '../providers/shot_filter_provider.dart';
import '../providers/shot_list_provider.dart';

/// Bottom sheet for filtering and sorting shots.
///
/// Covers every filterable [ShotColumn] plus every sortable one -- see
/// `shot_columns.dart` for the source of truth on what columns exist.
class FilterBottomSheet extends ConsumerStatefulWidget {
  final String projectId;
  final List<String> availableLocations;
  final List<String> availableCharacters;
  final List<int> availableDays;

  const FilterBottomSheet({
    Key? key,
    required this.projectId,
    required this.availableLocations,
    required this.availableCharacters,
    required this.availableDays,
  }) : super(key: key);

  @override
  ConsumerState<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends ConsumerState<FilterBottomSheet> {
  late TextEditingController _locationController;
  late TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    final filterState = ref.read(shotFilterProvider);
    _locationController =
        TextEditingController(text: filterState.locationFilter ?? '');
    _searchController =
        TextEditingController(text: filterState.searchQuery);
  }

  @override
  void dispose() {
    _locationController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filterState = ref.watch(shotFilterProvider);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.9,
      builder: (context, scrollController) => SingleChildScrollView(
        controller: scrollController,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Filter & Sort',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),

              // Search field
              TextField(
                controller: _searchController,
                onChanged: (value) {
                  ref
                      .read(shotFilterProvider.notifier)
                      .setSearchQuery(value);
                },
                decoration: InputDecoration(
                  labelText: 'Search',
                  hintText: 'Description, location, character...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(shotFilterProvider.notifier)
                                .setSearchQuery('');
                          },
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Status filter
              Text(
                'Status',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // "All" chip
                  FilterChip(
                    label: const Text('All'),
                    selected: filterState.statusFilter == null,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setStatusFilter(null);
                      }
                    },
                  ),
                  ...ref.watch(statusOptionsProvider(widget.projectId)).map((status) {
                    return FilterChip(
                      label: Text(status.label),
                      selected: filterState.statusFilter == status.key,
                      onSelected: (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setStatusFilter(selected ? status.key : null);
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 16),

              // Day filter
              if (widget.availableDays.isNotEmpty) ...[
                Text(
                  'Shoot Day',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('All Days'),
                      selected: filterState.dayNumberFilter == null,
                      onSelected: (selected) {
                        if (selected) {
                          ref
                              .read(shotFilterProvider.notifier)
                              .setDayNumberFilter(null);
                        }
                      },
                    ),
                    ...widget.availableDays.map((day) {
                      return FilterChip(
                        label: Text('Day $day'),
                        selected: filterState.dayNumberFilter == day,
                        onSelected: (selected) {
                          ref
                              .read(shotFilterProvider.notifier)
                              .setDayNumberFilter(selected ? day : null);
                        },
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 16),
              ],

              // Location filter
              if (widget.availableLocations.isNotEmpty) ...[
                Text(
                  'Location',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _locationController,
                  onChanged: (value) {
                    ref
                        .read(shotFilterProvider.notifier)
                        .setLocationFilter(value.isEmpty ? null : value);
                  },
                  decoration: InputDecoration(
                    labelText: 'Filter by location',
                    prefixIcon: const Icon(Icons.location_on),
                    suffixIcon: _locationController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _locationController.clear();
                              ref
                                  .read(shotFilterProvider.notifier)
                                  .setLocationFilter(null);
                            },
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Characters filter
              if (widget.availableCharacters.isNotEmpty) ...[
                Text(
                  'Characters',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('All'),
                      selected: filterState.charactersFilter.isEmpty,
                      onSelected: (selected) {
                        if (selected) {
                          ref
                              .read(shotFilterProvider.notifier)
                              .setCharactersFilter([]);
                        }
                      },
                    ),
                    ...widget.availableCharacters.map((character) {
                      return FilterChip(
                        label: Text(character),
                        selected:
                            filterState.charactersFilter.contains(character),
                        onSelected: (selected) {
                          if (selected) {
                            ref
                                .read(shotFilterProvider.notifier)
                                .addCharacterToFilter(character);
                          } else {
                            ref
                                .read(shotFilterProvider.notifier)
                                .removeCharacterFromFilter(character);
                          }
                        },
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 16),
              ],

              // Priority filter
              Text(
                'Priority',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _buildPriorityFilter(context, filterState),
              const SizedBox(height: 16),

              // Shot Size filter
              Text(
                'Shot Size',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: filterState.shotSizeFilter == null,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setShotSizeFilter(null);
                      }
                    },
                  ),
                  ...ref
                      .watch(shotSizeOptionsProvider(widget.projectId))
                      .map((option) {
                    return FilterChip(
                      label: Text(option.label),
                      selected: filterState.shotSizeFilter == option.key,
                      onSelected: (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setShotSizeFilter(selected ? option.key : null);
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 16),

              // Shot Type filter
              Text(
                'Shot Type',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: filterState.shotTypeFilter == null,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setShotTypeFilter(null);
                      }
                    },
                  ),
                  ...ref
                      .watch(shotTypeOptionsProvider(widget.projectId))
                      .map((option) {
                    return FilterChip(
                      label: Text(option.label),
                      selected: filterState.shotTypeFilter == option.key,
                      onSelected: (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setShotTypeFilter(selected ? option.key : null);
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 16),

              // Movement filter
              Text(
                'Movement',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: filterState.movementFilter == null,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setMovementFilter(null);
                      }
                    },
                  ),
                  ...ref
                      .watch(movementOptionsProvider(widget.projectId))
                      .map((option) {
                    return FilterChip(
                      label: Text(option.label),
                      selected: filterState.movementFilter == option.key,
                      onSelected: (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setMovementFilter(selected ? option.key : null);
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 16),

              // Int/Ext filter
              Text(
                'Int/Ext',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: filterState.intExtFilter == null,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setIntExtFilter(null);
                      }
                    },
                  ),
                  ...IntExt.values.map((value) {
                    return FilterChip(
                      label: Text(value.label),
                      selected: filterState.intExtFilter == value,
                      onSelected: (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setIntExtFilter(selected ? value : null);
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 16),

              // Day/Night filter
              Text(
                'Day/Night',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: filterState.dayNightFilter == null,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setDayNightFilter(null);
                      }
                    },
                  ),
                  ...DayNight.values.map((value) {
                    return FilterChip(
                      label: Text(value.label),
                      selected: filterState.dayNightFilter == value,
                      onSelected: (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setDayNightFilter(selected ? value : null);
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: 16),

              // Sound filter
              Text(
                'Sound',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: filterState.soundFilter == null,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setSoundFilter(null);
                      }
                    },
                  ),
                  FilterChip(
                    label: const Text('Yes'),
                    selected: filterState.soundFilter == true,
                    onSelected: (selected) {
                      ref
                          .read(shotFilterProvider.notifier)
                          .setSoundFilter(selected ? true : null);
                    },
                  ),
                  FilterChip(
                    label: const Text('No'),
                    selected: filterState.soundFilter == false,
                    onSelected: (selected) {
                      ref
                          .read(shotFilterProvider.notifier)
                          .setSoundFilter(selected ? false : null);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Sort options -- a dropdown, since it now covers every
              // sortable column rather than just three choices.
              Text(
                'Sort By',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<SortBy>(
                value: filterState.sortBy,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                items: [
                  for (final option in SortBy.values)
                    DropdownMenuItem(value: option, child: Text(option.label)),
                ],
                onChanged: (value) {
                  if (value != null) {
                    ref.read(shotFilterProvider.notifier).setSortBy(value);
                  }
                },
              ),
              const SizedBox(height: 16),

              // Group by options
              Text(
                'Group By',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('None'),
                    selected: filterState.groupBy == GroupBy.none,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setGroupBy(GroupBy.none);
                      }
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Location'),
                    selected: filterState.groupBy == GroupBy.location,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setGroupBy(GroupBy.location);
                      }
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Cast'),
                    selected: filterState.groupBy == GroupBy.cast,
                    onSelected: (selected) {
                      if (selected) {
                        ref
                            .read(shotFilterProvider.notifier)
                            .setGroupBy(GroupBy.cast);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        ref
                            .read(shotFilterProvider.notifier)
                            .clearAllFilters();
                        _searchController.clear();
                        _locationController.clear();
                      },
                      child: const Text('Clear Filters'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Priority filter: a dropdown of serial numbers from 1 up to the current
  /// total shot count in the project, mirroring the priority dropdown used
  /// when editing a shot's own Priority cell.
  Widget _buildPriorityFilter(BuildContext context, ShotFilterState filterState) {
    final totalShots =
        ref.watch(shotListProvider(widget.projectId)).valueOrNull?.length ?? 0;
    return DropdownButtonFormField<int?>(
      value: filterState.priorityFilter,
      decoration: InputDecoration(
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('All')),
        for (var i = 1; i <= totalShots; i++)
          DropdownMenuItem<int?>(value: i, child: Text('$i')),
      ],
      onChanged: (value) {
        ref.read(shotFilterProvider.notifier).setPriorityFilter(value);
      },
    );
  }
}
