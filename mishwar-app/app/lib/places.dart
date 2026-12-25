import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'models.dart';

/// Address search with Nominatim (OpenStreetMap). The public server allows light use only: one
/// search per tap on "search", never while typing. The pilot needs the team's own server.
const _nominatim = String.fromEnvironment('NOMINATIM_URL', defaultValue: 'https://nominatim.openstreetmap.org');
const _headers = {'User-Agent': 'mishwar-app/0.1 (graduation project)'};

class SearchFailed implements Exception {}

String _short(Map<String, dynamic> j) {
  final name = '${j['name'] ?? ''}'.trim();
  final parts = '${j['display_name'] ?? ''}'.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  if (name.isEmpty) return parts.take(2).join('، ');
  final area = parts.where((p) => p != name).firstOrNull;
  return area == null ? name : '$name، $area';
}

Future<dynamic> _get(String path, Map<String, String> query) async {
  try {
    final uri = Uri.parse('$_nominatim/$path')
        .replace(queryParameters: {...query, 'format': 'jsonv2', 'accept-language': 'ar'});
    final r = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw SearchFailed();
    return jsonDecode(utf8.decode(r.bodyBytes));
  } on SearchFailed {
    rethrow;
  } on Exception {
    throw SearchFailed();
  }
}

Future<List<Place>> searchPlaces(String text) async {
  final list = await _get('search', {
    'q': text,
    'limit': '8',
    'viewbox': '35.165,31.945,35.245,31.860', // the backend's service area
    'bounded': '1',
  });
  return [
    for (final j in list as List)
      Place(LatLng(double.parse('${j['lat']}'), double.parse('${j['lon']}')), _short(j as Map<String, dynamic>)),
  ];
}

/// Readable name for a pin (FR-31). The ride works without it, so a failure is not an error.
Future<String?> nameOf(LatLng p) async {
  try {
    final j = await _get('reverse', {'lat': '${p.latitude}', 'lon': '${p.longitude}', 'zoom': '18'});
    final name = j is Map<String, dynamic> && j['error'] == null ? _short(j) : '';
    return name.isEmpty ? null : (name.length > 250 ? name.substring(0, 250) : name);
  } on SearchFailed {
    return null;
  }
}

class LocationProblem implements Exception {
  LocationProblem(this.text);
  final String text;
}

Future<void> _allowed() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw LocationProblem('خدمة الموقع مطفأة. شغّلها من إعدادات الهاتف.');
  }
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
    throw LocationProblem('لم تسمح لمشوار باستخدام موقعك. يمكنك السماح من إعدادات الهاتف.');
  }
}

Future<LatLng> myLocation() async {
  await _allowed();
  try {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(timeLimit: Duration(seconds: 15)),
    );
    return LatLng(p.latitude, p.longitude);
  } on Exception {
    throw LocationProblem('لم نتمكن من تحديد موقعك. حاول مرة أخرى.');
  }
}
