import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/geocoding_service.dart';

/// Result of [showLocationPickerDialog]: the resolved address text to fill
/// into a form field, plus the point it was resolved from.
class PickedLocation {
  final String address;
  final LatLng point;

  const PickedLocation({required this.address, required this.point});
}

/// Opens an interactive OpenStreetMap picker: search for a place or tap
/// anywhere on the map to drop a pin, then confirm to return its address.
/// Free and key-less (backed by Nominatim), so it works without any Google
/// Cloud setup.
Future<PickedLocation?> showLocationPickerDialog(
  BuildContext context, {
  String? initialQuery,
}) {
  return showDialog<PickedLocation>(
    context: context,
    builder: (context) => LocationPickerDialog(initialQuery: initialQuery),
  );
}

class LocationPickerDialog extends StatefulWidget {
  final String? initialQuery;

  const LocationPickerDialog({Key? key, this.initialQuery}) : super(key: key);

  @override
  State<LocationPickerDialog> createState() => _LocationPickerDialogState();
}

class _LocationPickerDialogState extends State<LocationPickerDialog> {
  static const _worldCenter = LatLng(20, 0);
  static const _worldZoom = 2.0;
  static const _pinZoom = 15.0;

  final _mapController = MapController();
  final _searchController = TextEditingController();
  final _geocoding = GeocodingService();

  LatLng? _pickedPoint;
  String? _pickedAddress;
  bool _resolvingAddress = false;
  bool _searching = false;
  List<GeocodeResult> _searchResults = [];

  @override
  void initState() {
    super.initState();
    final query = widget.initialQuery?.trim();
    if (query != null && query.isNotEmpty) {
      _searchController.text = query;
      _runSearch(selectFirst: true);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: SizedBox(
        width: 620,
        height: 560,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search for a place or address',
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        suffixIcon: _searching
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : null,
                      ),
                      onSubmitted: (_) => _runSearch(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            if (_searchResults.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 140),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _searchResults.length,
                  itemBuilder: (context, index) {
                    final result = _searchResults[index];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.place_outlined, size: 12),
                      title: Text(
                        result.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _selectPoint(
                        result.point,
                        address: result.displayName,
                        recenter: true,
                      ),
                    );
                  },
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _worldCenter,
                  initialZoom: _worldZoom,
                  onTap: (tapPosition, point) => _selectPoint(point),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.prodraft.app',
                  ),
                  if (_pickedPoint != null)
                    MarkerLayer(markers: [
                      Marker(
                        point: _pickedPoint!,
                        width: 40,
                        height: 40,
                        alignment: Alignment.topCenter,
                        child: const Icon(Icons.location_pin,
                            size: 12, color: Colors.red),
                      ),
                    ]),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: _resolvingAddress
                        ? const Text('Looking up address...')
                        : Text(
                            _pickedAddress ??
                                'Tap the map or search to pick a location',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _pickedAddress == null
                                  ? Theme.of(context).colorScheme.outline
                                  : null,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: (_pickedPoint == null || _resolvingAddress)
                        ? null
                        : () => Navigator.pop(
                              context,
                              PickedLocation(
                                address: _pickedAddress!,
                                point: _pickedPoint!,
                              ),
                            ),
                    child: const Text('Use this location'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _runSearch({bool selectFirst = false}) async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    setState(() => _searching = true);
    final results = await _geocoding.search(query);
    if (!mounted) return;
    setState(() {
      _searching = false;
      _searchResults = selectFirst ? const [] : results;
    });
    if (selectFirst && results.isNotEmpty) {
      _selectPoint(results.first.point,
          address: results.first.displayName, recenter: true);
    }
  }

  Future<void> _selectPoint(
    LatLng point, {
    String? address,
    bool recenter = false,
  }) async {
    if (!mounted) return;
    setState(() {
      _pickedPoint = point;
      _searchResults = [];
      _pickedAddress = address;
      _resolvingAddress = address == null;
    });
    if (recenter) {
      _mapController.move(point, _pinZoom);
    }
    if (address != null) return;

    final resolved = await _geocoding.reverse(point);
    if (!mounted) return;
    setState(() {
      _resolvingAddress = false;
      _pickedAddress = resolved ??
          '${point.latitude.toStringAsFixed(5)}, '
              '${point.longitude.toStringAsFixed(5)}';
    });
  }
}
