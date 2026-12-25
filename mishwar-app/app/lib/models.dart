import 'package:latlong2/latlong.dart';

import 'api.dart';

/// Money arrives as text such as "12.50", so it is never rounded by the app.
String money(Object? value) => '$value ₪';

/// Keeps plate, phone and licence numbers left to right inside Arabic text.
String ltr(Object? value) => '\u2066$value\u2069';

String km(Object? value) => '${double.parse('$value').toStringAsFixed(1)} كم';

String minutes(Object? value) {
  final n = double.parse('$value').ceil().clamp(1, 999);
  if (n == 1) return 'دقيقة';
  if (n == 2) return 'دقيقتين';
  return n <= 10 ? '$n دقائق' : '$n دقيقة';
}

String clock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
String day(DateTime t) => '${t.day}/${t.month}/${t.year}';

/// Arabic names for the vehicle types the backend is seeded with.
String vehicleName(String name) => const {'Car 4': 'سيارة 4 ركاب', 'Comfort Car 4': 'سيارة مريحة 4 ركاب'}[name] ?? name;

class Place {
  const Place(this.point, this.label);
  factory Place.fromJson(Json j) => Place(
    LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble()),
    (j['address'] as String?) ?? 'نقطة على الخريطة',
  );
  final LatLng point;
  final String label;
  Json toJson() => {'lat': point.latitude, 'lng': point.longitude, 'address': label};
}

List<LatLng> parseRoute(dynamic geometry) => [
  for (final p in (geometry as List?) ?? const []) LatLng((p[1] as num).toDouble(), (p[0] as num).toDouble()),
];

enum RideStatus {
  requested('requested', 'تم الطلب'),
  searching('searching', 'نبحث عن سائق'),
  accepted('accepted', 'السائق في الطريق'),
  arrived('driver_arrived', 'السائق وصل'),
  inProgress('in_progress', 'الرحلة جارية'),
  completed('completed', 'انتهت'),
  cancelled('cancelled', 'ملغاة'),
  noDriver('no_driver_found', 'لم نجد سائقاً'),
  unknown('', 'جارٍ التحديث');

  const RideStatus(this.wire, this.label);
  final String wire;
  final String label;
  static RideStatus parse(String s) => values.firstWhere((v) => v.wire == s, orElse: () => unknown);
  bool get searchingNow => this == requested || this == searching;
  bool get withDriver => this == accepted || this == arrived || this == inProgress;
  bool get closed => this == completed || this == cancelled || this == noDriver;
}

DateTime? _time(dynamic v) => v == null ? null : DateTime.parse('$v').toLocal();

class Ride {
  Ride(this.json)
    : id = json['ride_id'] as int,
      status = RideStatus.parse('${json['status']}'),
      pickup = Place.fromJson(json['pickup'] as Json),
      dropoff = Place.fromJson(json['dropoff'] as Json);
  final Json json;
  final int id;
  final RideStatus status;
  final Place pickup;
  final Place dropoff;

  String get fare => money(json['locked_fare']);
  String get distance => km(json['distance_km']);
  Json? get driver => json['driver'] as Json?;
  Json get passenger => json['passenger'] as Json;
  Json? get payment => json['payment'] as Json?;
  bool get paid => payment?['status'] == 'paid';
  bool get flagged => payment?['flagged'] == true;
  DateTime get requestedAt => _time(json['requested_at'])!;
  DateTime? get arrivedAt => _time(json['arrived_at']);
  DateTime? get startedAt => _time(json['started_at']);
  DateTime? get completedAt => _time(json['completed_at']);
}

class Offer {
  Offer(this.json)
    : id = json['offer_id'] as int,
      rideId = json['ride_id'] as int,
      expiresAt = _time(json['expires_at'])!,
      pickup = Place.fromJson(json['pickup'] as Json),
      dropoff = Place.fromJson(json['dropoff'] as Json);
  final Json json;
  final int id;
  final int rideId;
  final DateTime expiresAt;
  final Place pickup;
  final Place dropoff;
}
