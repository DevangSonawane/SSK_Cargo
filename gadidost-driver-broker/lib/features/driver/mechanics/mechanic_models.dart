/// Models for `GET /api/mechanics/nearby` (Google Places-backed workshop
/// search). Parsing is tolerant of camelCase / snake_case keys.
library;

class MechanicCategory {
  const MechanicCategory(this.value, this.label);

  final String value;
  final String label;

  static const truckRepair = MechanicCategory('truck_repair', 'Truck Repair');
  static const heavyVehicle = MechanicCategory(
    'heavy_vehicle',
    'Heavy Vehicle',
  );
  static const dieselEngine = MechanicCategory(
    'diesel_engine',
    'Diesel Engine',
  );
  static const tyreRepair = MechanicCategory('tyre_repair', 'Tyre Repair');
  static const roadsideAssistance = MechanicCategory(
    'roadside_assistance',
    'Roadside Assistance',
  );

  static const all = <MechanicCategory>[
    truckRepair,
    heavyVehicle,
    dieselEngine,
    tyreRepair,
    roadsideAssistance,
  ];

  static MechanicCategory fromValue(String? value) {
    final normalized = value?.trim().toLowerCase() ?? '';
    for (final category in all) {
      if (category.value == normalized) return category;
    }
    return truckRepair;
  }
}

const mechanicRadiusOptionsKm = <int>[10, 25, 50, 100];

class NearbyMechanic {
  const NearbyMechanic({
    required this.id,
    required this.name,
    required this.address,
    this.phone,
    this.rating,
    this.ratingCount,
    this.openNow,
    this.distanceKm,
    this.latitude,
    this.longitude,
    this.mapsUrl,
  });

  factory NearbyMechanic.fromJson(Map<String, dynamic> json) {
    final location = _map(json['location']) ?? _map(json['geometry']);
    final nestedLocation = _map(location?['location']);
    final latLngSource = nestedLocation ?? location ?? json;
    final displayName = json['displayName'];
    return NearbyMechanic(
      id: _string(json, const ['id', 'placeId', 'place_id']),
      name: displayName is Map
          ? (displayName['text']?.toString() ?? '')
          : _string(json, const ['name', 'displayName', 'display_name']),
      address: _string(json, const [
        'address',
        'formattedAddress',
        'formatted_address',
        'vicinity',
        'shortFormattedAddress',
      ]),
      phone: _nullable(
        _string(json, const [
          'phone',
          'phoneNumber',
          'phone_number',
          'nationalPhoneNumber',
          'national_phone_number',
          'internationalPhoneNumber',
          'international_phone_number',
        ]),
      ),
      rating: _double(json, const ['rating']),
      ratingCount: _double(json, const [
        'userRatingCount',
        'user_rating_count',
        'ratingCount',
        'rating_count',
        'userRatingsTotal',
        'user_ratings_total',
      ])?.round(),
      openNow: _bool(json, const ['openNow', 'open_now', 'isOpen', 'is_open']),
      distanceKm: _double(json, const ['distanceKm', 'distance_km', 'distance']),
      latitude: _double(latLngSource, const ['latitude', 'lat']),
      longitude: _double(latLngSource, const ['longitude', 'lng', 'lon']),
      mapsUrl: _nullable(
        _string(json, const [
          'googleMapsUrl',
          'google_maps_url',
          'googleMapsUri',
          'google_maps_uri',
          'mapsUrl',
          'maps_url',
          'directionsUrl',
          'directions_url',
        ]),
      ),
    );
  }

  final String id;
  final String name;
  final String address;
  final String? phone;
  final double? rating;
  final int? ratingCount;
  final bool? openNow;
  final double? distanceKm;
  final double? latitude;
  final double? longitude;
  final String? mapsUrl;

  Uri? get directionsUri {
    if (latitude != null && longitude != null) {
      return Uri.parse(
        'https://www.google.com/maps/dir/?api=1'
        '&destination=$latitude,$longitude&travelmode=driving',
      );
    }
    final url = mapsUrl;
    if (url != null) return Uri.tryParse(url);
    if (name.isNotEmpty || address.isNotEmpty) {
      return Uri.parse(
        'https://www.google.com/maps/search/?api=1&query='
        '${Uri.encodeComponent('$name $address'.trim())}',
      );
    }
    return null;
  }
}

class NearbyMechanicsResult {
  const NearbyMechanicsResult({
    required this.mechanics,
    this.disclaimer,
    this.attribution,
  });

  factory NearbyMechanicsResult.fromResponse(Map<String, dynamic> response) {
    final data = response['data'];
    final dataMap = data is Map<String, dynamic> ? data : null;
    final rawList = data is List
        ? data
        : dataMap?['mechanics'] ??
              dataMap?['results'] ??
              dataMap?['places'] ??
              dataMap?['items'] ??
              response['mechanics'] ??
              response['results'];
    final mechanics = rawList is List
        ? rawList
              .whereType<Map>()
              .map((e) => NearbyMechanic.fromJson(Map<String, dynamic>.from(e)))
              .where((m) => m.name.isNotEmpty)
              .toList(growable: false)
        : const <NearbyMechanic>[];
    final source = dataMap ?? response;
    return NearbyMechanicsResult(
      mechanics: mechanics,
      disclaimer: _nullable(_string(source, const ['disclaimer'])),
      attribution: _nullable(
        _string(source, const ['attribution', 'attributions']),
      ),
    );
  }

  final List<NearbyMechanic> mechanics;
  final String? disclaimer;
  final String? attribution;
}

Map<String, dynamic>? _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

String _string(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) continue;
    if (value is List) {
      final joined = value
          .map((e) => e is Map ? (e['text'] ?? e['name'] ?? '') : e)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .join(' · ');
      if (joined.isNotEmpty) return joined;
      continue;
    }
    final text = value.toString().trim();
    if (text.isNotEmpty && text != 'null') return text;
  }
  return '';
}

String? _nullable(String value) => value.isEmpty ? null : value;

double? _double(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed != null) return parsed;
  }
  return null;
}

bool? _bool(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is bool) return value;
    final text = value?.toString().trim().toLowerCase();
    if (text == 'true') return true;
    if (text == 'false') return false;
  }
  return null;
}
