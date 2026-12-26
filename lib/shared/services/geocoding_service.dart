import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';
import 'package:logger/logger.dart';

/// One forward-geocoding search match: a place name/address plus where it
/// sits on the map.
class GeocodeResult {
  final String displayName;
  final LatLng point;

  const GeocodeResult({required this.displayName, required this.point});
}

/// Talks to OpenStreetMap's free Nominatim geocoding service -- no API key
/// or Google Cloud account required (unlike Google's Geocoding API). Used
/// by [LocationPickerDialog] to turn a typed search into a map position
/// (forward geocoding) and a tapped map position back into a readable
/// address (reverse geocoding).
///
/// Respects Nominatim's usage policy: every request identifies the app via
/// `User-Agent`, and this is only ever called from a single, user-triggered
/// action (a search submit or a map tap) -- never in a loop or as-you-type.
class GeocodingService {
  static const _userAgent = 'preCine/1.0 (desktop film pre-production app)';
  static const _host = 'nominatim.openstreetmap.org';

  final Logger _logger;

  GeocodingService({Logger? logger}) : _logger = logger ?? Logger();

  /// Searches for [query] and returns up to [limit] candidate matches.
  Future<List<GeocodeResult>> search(String query, {int limit = 5}) async {
    final uri = Uri.https(_host, '/search', {
      'format': 'jsonv2',
      'q': query,
      'limit': '$limit',
      'addressdetails': '1',
    });
    final body = await _get(uri);
    if (body == null) return const [];
    final decoded = jsonDecode(body);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(_toResult)
        .whereType<GeocodeResult>()
        .toList();
  }

  /// Looks up the human-readable address for a tapped map position.
  Future<String?> reverse(LatLng point) async {
    final uri = Uri.https(_host, '/reverse', {
      'format': 'jsonv2',
      'lat': '${point.latitude}',
      'lon': '${point.longitude}',
      'zoom': '18',
      'addressdetails': '1',
    });
    final body = await _get(uri);
    if (body == null) return null;
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;
    return decoded['display_name'] as String?;
  }

  GeocodeResult? _toResult(Map<String, dynamic> json) {
    final displayName = json['display_name'] as String?;
    final lat = double.tryParse('${json['lat']}');
    final lon = double.tryParse('${json['lon']}');
    if (displayName == null || lat == null || lon == null) return null;
    return GeocodeResult(displayName: displayName, point: LatLng(lat, lon));
  }

  Future<String?> _get(Uri uri) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        _logger.w('Geocoding request failed: HTTP ${response.statusCode}');
        return null;
      }
      return await response.transform(utf8.decoder).join();
    } catch (error, stackTrace) {
      _logger.w('Geocoding request failed',
          error: error, stackTrace: stackTrace);
      return null;
    } finally {
      client.close();
    }
  }
}
