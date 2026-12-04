import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_driver_broker/features/broker/presentation/screens/broker_settlements_screen.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/features/shared/data/trip_route_stop.dart';
import 'package:gadidost_core/network/api_client.dart';

/// Server-side driver totals (`GET /api/trips/dashboard-summary`) — web
/// driver Home.jsx parity. Kept separate from [driverDashboardProvider] so a
/// failure here never blanks the rest of the dashboard.
class DriverDashboardSummary {
  const DriverDashboardSummary({
    required this.trips,
    required this.distanceKm,
    required this.earnings,
    this.tripsTrend,
    this.distanceTrend,
    this.earningsTrend,
  });

  factory DriverDashboardSummary.fromResponse(Map<String, dynamic> response) {
    final rawData = response['data'];
    final data = rawData is Map<String, dynamic> ? rawData : response;
    final rawTrend = data['trend'];
    final trend = rawTrend is Map<String, dynamic>
        ? rawTrend
        : const <String, dynamic>{};
    double number(Object? v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
    double? optional(Object? v) =>
        v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
    return DriverDashboardSummary(
      trips: number(data['trips']).round(),
      distanceKm: number(data['distance']),
      earnings: number(data['earnings']),
      tripsTrend: optional(trend['trips']),
      distanceTrend: optional(trend['distance']),
      earningsTrend: optional(trend['earnings']),
    );
  }

  final int trips;
  final double distanceKm;
  final double earnings;

  /// % change this month; null when the backend has no comparison yet.
  final double? tripsTrend;
  final double? distanceTrend;
  final double? earningsTrend;
}

final driverDashboardSummaryProvider =
    FutureProvider.autoDispose<DriverDashboardSummary>((ref) async {
      final session = ref.watch(authSessionProvider).valueOrNull;
      if (session == null) {
        throw StateError('No active session');
      }
      final response = await ref
          .read(apiClientProvider)
          .getDriverDashboardSummary(accessToken: session.tokens.accessToken);
      if (response['success'] == false) {
        throw ApiException(
          response['message']?.toString() ?? 'Could not load summary',
        );
      }
      return DriverDashboardSummary.fromResponse(response);
    });

class DriverDashboardData {
  const DriverDashboardData({
    required this.activeTrip,
    required this.upcomingTrip,
    required this.history,
    required this.tripFeed,
    required this.assignedTruck,
    this.thisMonth,
    this.lastMonth,
    this.activeTrips = const [],
  });

  final TrackingDemoShipment? activeTrip;

  /// Part-Load: all active trips (1 normally, 2 when a shared load was
  /// accepted alongside the original). Empty only when [activeTrip] is null.
  final List<TrackingDemoShipment> activeTrips;
  final TrackingDemoShipment? upcomingTrip;
  final List<BrokerSettlement> history;
  final List<DriverTripSummary> tripFeed;
  final Map<String, dynamic>? assignedTruck;

  /// Month totals straight from /api/analytics/broker (web Earnings.jsx
  /// parity). Null when the backend omits them — callers fall back to
  /// bucketing `history` client-side.
  final double? thisMonth;
  final double? lastMonth;
}

final driverDashboardProvider = FutureProvider.autoDispose<DriverDashboardData>(
  (ref) async {
    final session = ref.watch(authSessionProvider).valueOrNull;
    if (session == null) {
      throw StateError('No active session');
    }

    final api = ref.read(apiClientProvider);
    final results = await Future.wait([
      api.getActiveTrip(accessToken: session.tokens.accessToken),
      api.getUpcomingTrip(accessToken: session.tokens.accessToken),
      api.getBrokerAnalytics(accessToken: session.tokens.accessToken),
      api.getTrips(
        accessToken: session.tokens.accessToken,
        status: 'delivered,completed,in_transit,cancelled',
        limit: 100,
      ),
      api.getDriverTruck(accessToken: session.tokens.accessToken),
    ]);

    final activeTrip = _shipmentFromTripResponse(results[0]);
    final activeTrips = _shipmentsFromTripResponse(results[0]);
    final upcomingTrip = _shipmentFromTripResponse(results[1]);
    final analyticsRaw = results[2];
    final analytics = _analyticsFromResponse(analyticsRaw);
    final tripFeed = _tripFeedFromResponse(results[3]);
    final truck = _truckFromResponse(results[4]);

    try {
      // ignore: avoid_print
      final data = analyticsRaw['data'];
      final dataMap = data is Map<String, dynamic> ? data : analyticsRaw;
      developer.log(
        'dashboard: analyticsKeys=${dataMap.keys.toList()} '
        'tripHistory=${analytics.length} trips=${tripFeed.length}',
        name: 'SSK.Earnings',
      );
    } catch (_) {}

    return DriverDashboardData(
      activeTrip: activeTrip,
      activeTrips: activeTrips,
      upcomingTrip: upcomingTrip,
      history: analytics,
      tripFeed: tripFeed,
      assignedTruck: truck,
      thisMonth: _monthTotalFromAnalytics(analyticsRaw, const [
        'thisMonth',
        'this_month',
      ]),
      lastMonth: _monthTotalFromAnalytics(analyticsRaw, const [
        'lastMonth',
        'last_month',
      ]),
    );
  },
);

double? _monthTotalFromAnalytics(
  Map<String, dynamic> response,
  List<String> keys,
) {
  final data = response['data'] is Map<String, dynamic>
      ? response['data'] as Map<String, dynamic>
      : response;
  for (final source in [data, response]) {
    for (final key in keys) {
      final raw = source[key];
      if (raw is num) return raw.toDouble();
      final parsed = double.tryParse(raw?.toString().trim() ?? '');
      if (parsed != null) return parsed;
    }
  }
  return null;
}

TrackingDemoShipment? _shipmentFromTripResponse(Map<String, dynamic> response) {
  final trips = _shipmentsFromTripResponse(response);
  return trips.isEmpty ? null : trips.first;
}

/// Part-Load: reads the new `trips[]` array when present, falls back to the
/// legacy single `trip` object so old backends keep working.
List<TrackingDemoShipment> _shipmentsFromTripResponse(
    Map<String, dynamic> response) {
  final data = response['data'];
  if (data is Map<String, dynamic>) {
    final trips = data['trips'];
    if (trips is List && trips.isNotEmpty) {
      final out = <TrackingDemoShipment>[];
      for (final item in trips) {
        if (item is Map<String, dynamic> &&
            !_looksLikePlaceholderTrip(item)) {
          out.add(_shipmentFromTrip(item));
        } else if (item is Map) {
          final m = item.cast<String, dynamic>();
          if (!_looksLikePlaceholderTrip(m)) out.add(_shipmentFromTrip(m));
        }
      }
      if (out.isNotEmpty) return out;
    }
  }
  final single = () {
    final data = response['data'];
    final trip = data is Map<String, dynamic>
        ? (data['trip'] is Map<String, dynamic>
              ? data['trip'] as Map<String, dynamic>
              : data)
        : response['trip'];
    if (trip is Map<String, dynamic>) {
      if (_looksLikePlaceholderTrip(trip)) return null;
      return _shipmentFromTrip(trip);
    }
    return null;
  }();
  return single == null ? const [] : [single];
}

// Kept as a compatibility helper for hot-reloaded isolates that may still
// reference the old dashboard filtering path.
// ignore: unused_element
bool _isLiveTrip(String status) {
  final normalized = status.trim().toLowerCase();
  if (normalized.isEmpty) return false;

  const liveStatuses = {
    'accepted',
    'confirmed',
    'live',
    'ongoing',
    'ontrip',
    'on_trip',
    'en_route_pickup',
    'in_transit',
    'in transit',
    'picked_up',
    'picked up',
    'en_route',
    'en route',
    'started',
    'delivered',
  };

  const inactiveStatuses = {
    'requested',
    'pending',
    'completed',
    'delivered',
    'cancelled',
    'canceled',
    'rejected',
    'declined',
  };

  if (inactiveStatuses.contains(normalized)) {
    return false;
  }

  return liveStatuses.contains(normalized);
}

List<BrokerSettlement> _analyticsFromResponse(Map<String, dynamic> response) {
  final data = response['data'] is Map<String, dynamic>
      ? response['data'] as Map<String, dynamic>
      : response;
  final history =
      data['tripHistory'] ?? data['trip_history'] ?? const <dynamic>[];
  if (history is! List) {
    return const <BrokerSettlement>[];
  }
  return history
      .whereType<Map<String, dynamic>>()
      .map(_driverSettlementFromAnalytics)
      .toList();
}

BrokerSettlement _driverSettlementFromAnalytics(Map<String, dynamic> json) {
  final earnings = _mapFrom(json['earnings']);
  final amount = _doubleFrom(json, const [
    'amount',
    'grossAmount',
    'gross_amount',
    'fare',
    'price',
  ]);
  final netEarnings = _doubleFrom(json, const [
    'netEarnings',
    'net_earnings',
    'net',
    'driverEarnings',
    'driver_earnings',
    'amount',
  ]);
  final nestedEarnings = _doubleFrom(earnings, const [
    'amount',
    'net',
    'netEarnings',
    'net_earnings',
  ]);

  return BrokerSettlement(
    id: _stringFrom(json, const ['id', 'tripId', 'trip_id']),
    bookingId: _stringFrom(json, const ['bookingId', 'booking_id']),
    bookingNumber:
        _stringFrom(json, const ['bookingNumber', 'booking_number']).isNotEmpty
        ? _stringFrom(json, const ['bookingNumber', 'booking_number'])
        : 'Booking',
    route: _stringFrom(json, const ['route']),
    truck: _stringFrom(json, const ['truck', 'truckReg', 'truck_reg']),
    driver: _stringFrom(json, const ['driver', 'driverName', 'driver_name']),
    amount: amount > 0 ? amount : nestedEarnings,
    platformFee: _doubleFrom(json, const ['platformFee', 'platform_fee']),
    netEarnings: netEarnings > 0 ? netEarnings : nestedEarnings,
    status: _stringFrom(json, const ['status', 'rawStatus']).isNotEmpty
        ? _stringFrom(json, const ['status', 'rawStatus'])
        : 'pending',
    settledAt: _stringFrom(json, const [
      'settledAt',
      'settled_at',
      'paidAt',
      'paid_at',
      'deliveredAt',
      'delivered_at',
      'completedAt',
      'completed_at',
      'updatedAt',
      'updated_at',
      'createdAt',
      'created_at',
      'date',
      'tripDate',
      'trip_date',
    ]),
  );
}

Map<String, dynamic>? _truckFromResponse(Map<String, dynamic> response) {
  final data = response['data'];
  if (data is Map<String, dynamic>) {
    final truck = data['truck'];
    if (truck is Map<String, dynamic>) {
      return truck;
    }
  }
  return null;
}

List<DriverTripSummary> _tripFeedFromResponse(Map<String, dynamic> response) {
  final data = response['data'] is Map<String, dynamic>
      ? response['data'] as Map<String, dynamic>
      : response;
  final trips =
      data['trips'] ??
      data['items'] ??
      data['rows'] ??
      data['results'] ??
      data['data'] ??
      const <dynamic>[];
  if (trips is! List) {
    return const <DriverTripSummary>[];
  }

  return trips
      .whereType<Map<String, dynamic>>()
      .map(DriverTripSummary.fromJson)
      .toList()
    ..sort((a, b) {
      final aTime = a.activityTime;
      final bTime = b.activityTime;
      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      return bTime.compareTo(aTime);
    });
}

TrackingDemoShipment _shipmentFromTrip(Map<String, dynamic> trip) {
  final pickup = _mapFrom(trip['pickup'] ?? trip['pickupLocation']);
  final drop = _mapFrom(trip['drop'] ?? trip['dropoffLocation']);
  final currentLocation = _mapFrom(
    trip['currentLocation'] ?? trip['liveLocation'] ?? trip['truckLocation'],
  );
  final status = _stringFrom(trip, const ['status', 'rawStatus']);
  final bookingNumber = _stringFrom(trip, const [
    'bookingNumber',
    'booking_number',
  ]);
  final id = _stringFrom(trip, const ['id', 'tripId', 'trip_id']);
  final pickupLabel = _locationLabel(pickup, 'Pickup location not provided');
  final dropLabel = _locationLabel(drop, 'Drop-off location not provided');
  final timeline = _timelineForStatus(status, pickupLabel, dropLabel);
  final weight = _stringFrom(trip, const [
    'weight',
    'cargoWeight',
    'cargo_weight',
  ]);
  final amount = _doubleFrom(trip, const ['earnings', 'amount', 'price']);
  final packageName = _stringFrom(trip, const ['packageName', 'cargoName']);

  return TrackingDemoShipment(
    packageName: packageName.isNotEmpty
        ? packageName
        : (bookingNumber.isNotEmpty ? bookingNumber : 'Trip'),
    trackingId: bookingNumber.isNotEmpty ? bookingNumber : id,
    fromLocation: pickupLabel,
    toLocation: dropLabel,
    status: status.isEmpty ? 'Assigned' : status,
    customerName: _stringFrom(trip, const ['customerName', 'clientName']),
    weight: weight.isEmpty ? 'N/A' : weight,
    timeline: timeline,
    amount: amount,
    pickupLat: _doubleFrom(pickup, const ['lat', 'latitude']),
    pickupLng: _doubleFrom(pickup, const ['lng', 'longitude']),
    dropLat: _doubleFrom(drop, const ['lat', 'latitude']),
    dropLng: _doubleFrom(drop, const ['lng', 'longitude']),
    liveLat: _doubleFrom(currentLocation, const ['lat', 'latitude']),
    liveLng: _doubleFrom(currentLocation, const ['lng', 'longitude']),
    isExpress: _boolFrom(trip, const ['isExpress', 'is_express']),
    expectedDeliveryHours: _optionalDoubleFrom(trip, const [
      'expectedDeliveryHours',
      'expected_delivery_hours',
    ]),
    estimatedDeliveryDate: _dateTimeFrom(trip, const [
      'estimatedDeliveryDate',
      'estimated_delivery_date',
    ]),
    estimatedDeliveryDays: _optionalIntFrom(trip, const [
      'estimatedDeliveryDays',
      'estimated_delivery_days',
    ]),
    slaOverageHours: _doubleFrom(trip, const [
      'slaOverageHours',
      'sla_overage_hours',
    ]),
    slaOverageCharge: _doubleFrom(trip, const [
      'slaOverageCharge',
      'sla_overage_charge',
    ]),
    tripId: id,
    bookingId: _stringFrom(trip, const ['bookingId', 'booking_id']),
    bookingStatus: status,
    assignedDriverName: _stringFrom(trip, const ['driverName', 'driver_name']),
    assignedTruckName: _stringFrom(trip, const ['truckName', 'truck_name']),
    stops: tripRouteStopsFromSource(trip),
  );
}

List<TrackingTimelineStep> _timelineForStatus(
  String status,
  String pickup,
  String drop,
) {
  final normalized = status.toLowerCase();
  if (normalized == 'completed' || normalized == 'delivered') {
    return [
      TrackingTimelineStep(
        title: 'Assigned',
        subtitle: pickup,
        completed: true,
      ),
      TrackingTimelineStep(
        title: 'In transit',
        subtitle: drop,
        completed: true,
      ),
      TrackingTimelineStep(
        title: 'Delivered',
        subtitle: 'Completed successfully',
        completed: true,
      ),
    ];
  }

  if (normalized == 'in_transit' || normalized == 'picked_up') {
    return [
      TrackingTimelineStep(
        title: 'Assigned',
        subtitle: pickup,
        completed: true,
      ),
      TrackingTimelineStep(
        title: 'Picked up',
        subtitle: pickup,
        completed: true,
      ),
      TrackingTimelineStep(
        title: 'In transit',
        subtitle: drop,
        completed: true,
      ),
      TrackingTimelineStep(
        title: 'Delivered',
        subtitle: 'Pending',
        completed: false,
      ),
    ];
  }

  return [
    TrackingTimelineStep(title: 'Assigned', subtitle: pickup, completed: true),
    TrackingTimelineStep(title: 'En route', subtitle: drop, completed: false),
    TrackingTimelineStep(
      title: 'Delivered',
      subtitle: 'Pending',
      completed: false,
    ),
  ];
}

Map<String, dynamic> _mapFrom(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  return <String, dynamic>{};
}

String _locationLabel(Map<String, dynamic> value, String fallback) {
  final label = _stringFrom(value, const ['location', 'address', 'name']);
  return label.isEmpty ? fallback : label;
}

String _stringFrom(Map<String, dynamic> value, List<String> keys) {
  for (final key in keys) {
    final raw = value[key]?.toString().trim();
    if (raw != null && raw.isNotEmpty && raw.toLowerCase() != 'null') {
      return raw;
    }
  }
  return '';
}

/// Returns the value only when it is a plain (non-map/list) string — for
/// APIs that send `pickup`/`drop` as bare address strings instead of
/// `{location, lat, lng}` objects.
String _plainString(Object? value) {
  if (value is! String) return '';
  final trimmed = value.trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return '';
  return trimmed;
}

String _firstNonEmpty(List<String> values) {
  for (final value in values) {
    if (value.trim().isNotEmpty) return value.trim();
  }
  return '';
}

double _doubleFrom(Map<String, dynamic> value, List<String> keys) {
  for (final key in keys) {
    final raw = value[key];
    if (raw is num) return raw.toDouble();
    final parsed = double.tryParse(raw?.toString() ?? '');
    if (parsed != null) return parsed;
  }
  return 0;
}

double? _optionalDoubleFrom(Map<String, dynamic> value, List<String> keys) {
  for (final key in keys) {
    final raw = value[key];
    if (raw is num) return raw.toDouble();
    final parsed = double.tryParse(raw?.toString() ?? '');
    if (parsed != null) return parsed;
  }
  return null;
}

int? _optionalIntFrom(Map<String, dynamic> value, List<String> keys) {
  for (final key in keys) {
    final raw = value[key];
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    final parsed = int.tryParse(raw?.toString().trim() ?? '');
    if (parsed != null) return parsed;
  }
  return null;
}

bool _boolFrom(Map<String, dynamic> value, List<String> keys) {
  for (final key in keys) {
    final raw = value[key];
    if (raw == null) continue;
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    final normalized = raw.toString().trim().toLowerCase();
    if (normalized.isEmpty || normalized == 'null') continue;
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }
  return false;
}

DateTime? _dateTimeFrom(Map<String, dynamic> value, List<String> keys) {
  for (final key in keys) {
    final raw = value[key];
    if (raw is DateTime) return raw.toLocal();
    final parsed = DateTime.tryParse(raw?.toString().trim() ?? '');
    if (parsed != null) return parsed.toLocal();
  }
  return null;
}

bool _looksLikePlaceholderTrip(Map<String, dynamic> trip) {
  final status = _stringFrom(trip, const [
    'status',
    'rawStatus',
  ]).trim().toLowerCase();
  if (status.isEmpty) {
    return false;
  }

  const placeholderStatuses = {'assigned', 'pending', 'requested'};
  if (!placeholderStatuses.contains(status)) {
    return false;
  }

  final pickup = _mapFrom(trip['pickup'] ?? trip['pickupLocation']);
  final drop = _mapFrom(trip['drop'] ?? trip['dropoffLocation']);
  final currentLocation = _mapFrom(
    trip['currentLocation'] ?? trip['liveLocation'] ?? trip['truckLocation'],
  );
  final bookingNumber = _stringFrom(trip, const [
    'bookingNumber',
    'booking_number',
  ]);
  final id = _stringFrom(trip, const ['id', 'tripId', 'trip_id']);

  final hasLocationData =
      pickup.isNotEmpty ||
      drop.isNotEmpty ||
      currentLocation.isNotEmpty ||
      _doubleFrom(pickup, const ['lat', 'latitude']) != 0 ||
      _doubleFrom(pickup, const ['lng', 'longitude']) != 0 ||
      _doubleFrom(drop, const ['lat', 'latitude']) != 0 ||
      _doubleFrom(drop, const ['lng', 'longitude']) != 0 ||
      _doubleFrom(currentLocation, const ['lat', 'latitude']) != 0 ||
      _doubleFrom(currentLocation, const ['lng', 'longitude']) != 0;

  return !hasLocationData && bookingNumber.isEmpty && id.isEmpty;
}

class DriverTripSummary {
  const DriverTripSummary({
    required this.id,
    required this.bookingId,
    required this.bookingNumber,
    required this.fromLocation,
    required this.toLocation,
    required this.distanceKm,
    required this.status,
    required this.bookingTime,
    required this.activityTime,
    required this.amount,
    required this.driverName,
    required this.truckReg,
  });

  factory DriverTripSummary.fromJson(Map<String, dynamic> json) {
    final trip = _mapFrom(json['trip']);
    final booking = _mapFrom(json['booking']);
    final pickup = _mapFrom(json['pickup']);
    final drop = _mapFrom(json['drop']);
    final createdAt = _stringFrom(json, const ['createdAt', 'created_at']);
    final deliveredAt = _stringFrom(json, const [
      'deliveredAt',
      'delivered_at',
    ]);
    final activityTime = _dateTimeFrom(json, const [
      'updatedAt',
      'updated_at',
      'deliveredAt',
      'delivered_at',
      'completedAt',
      'completed_at',
      'cancelledAt',
      'cancelled_at',
      'canceledAt',
      'canceled_at',
      'createdAt',
      'created_at',
      'date',
      'tripDate',
      'trip_date',
    ]);
    return DriverTripSummary(
      id: _stringFrom(json, const ['id', 'tripId', 'trip_id']),
      bookingId: _stringFrom(json, const ['bookingId', 'booking_id']),
      bookingNumber: _stringFrom(json, const [
        'bookingNumber',
        'booking_number',
        'booking_no',
        'bookingNo',
      ]),
      // The trips list shape varies: nested pickup/drop objects, nested
      // trip/booking envelopes, or flat address strings. Try them all so
      // cards show real addresses instead of ids/coordinates.
      fromLocation: _firstNonEmpty([
        _stringFrom(pickup, const [
          'location',
          'address',
          'name',
          'formattedAddress',
          'formatted_address',
        ]),
        _plainString(json['pickup']),
        _plainString(trip['pickup']),
        _plainString(trip['pickupLocation']),
        _plainString(booking['pickup']),
        _stringFrom(trip, const [
          'pickupLocation',
          'pickup_location',
          'pickupAddress',
          'pickup_address',
        ]),
        _stringFrom(booking, const [
          'pickup',
          'pickupLocation',
          'pickup_location',
          'pickupAddress',
          'pickup_address',
        ]),
        _stringFrom(json, const [
          'pickup_location',
          'pickupLocation',
          'pickupAddress',
          'pickup_address',
          'from',
          'origin',
          'source',
          'sourceLocation',
          'source_location',
        ]),
      ]),
      toLocation: _firstNonEmpty([
        _stringFrom(drop, const [
          'location',
          'address',
          'name',
          'formattedAddress',
          'formatted_address',
        ]),
        _plainString(json['drop']),
        _plainString(json['dropoff']),
        _plainString(trip['drop']),
        _plainString(trip['dropoffLocation']),
        _plainString(booking['drop']),
        _stringFrom(trip, const [
          'dropLocation',
          'drop_location',
          'dropoff',
          'dropoffLocation',
          'dropoff_location',
          'dropAddress',
          'drop_address',
        ]),
        _stringFrom(booking, const [
          'drop',
          'dropLocation',
          'drop_location',
          'dropoff',
          'dropoffLocation',
          'dropoff_location',
          'dropAddress',
          'drop_address',
        ]),
        _stringFrom(json, const [
          'drop_location',
          'dropLocation',
          'dropoff_location',
          'dropoffLocation',
          'dropAddress',
          'drop_address',
          'dropoffAddress',
          'dropoff_address',
          'to',
          'destination',
          'destinationLocation',
          'destination_location',
        ]),
      ]),
      distanceKm: _readTripDistance(json),
      status: _stringFrom(json, const [
        'status',
        'rawStatus',
        'trip_status',
        'tripStatus',
        'state',
      ]).isNotEmpty
          ? _stringFrom(json, const [
              'status',
              'rawStatus',
              'trip_status',
              'tripStatus',
              'state',
            ])
          : 'pending',
      bookingTime: _firstNonEmpty([
        deliveredAt,
        _stringFrom(json, const ['completedAt', 'completed_at']),
        _stringFrom(json, const ['updatedAt', 'updated_at']),
        createdAt,
      ]),
      activityTime: activityTime,
      amount: _doubleFrom(json, const [
        'earnings',
        'amountToCollect',
        'amount_to_collect',
        'amount',
        'fare',
        'price',
        'total',
        'total_amount',
        'totalAmount',
        'driverEarnings',
        'driver_earnings',
        'net',
        'netEarnings',
        'net_earnings',
      ]),
      driverName: _stringFrom(json, const ['driverName', 'driver_name']),
      truckReg: _stringFrom(json, const ['truckReg', 'truck_reg']),
    );
  }

  final String id;
  final String bookingId;
  final String bookingNumber;
  final String fromLocation;
  final String toLocation;
  final double distanceKm;
  final String status;
  final String bookingTime;
  final DateTime? activityTime;
  final double amount;
  final String driverName;
  final String truckReg;

  String get distanceLabel => distanceKm > 0
      ? '${distanceKm.toStringAsFixed(distanceKm % 1 == 0 ? 0 : 1)} km'
      : '—';

  BrokerSettlement toSettlement() {
    return BrokerSettlement(
      id: id,
      bookingId: bookingId,
      bookingNumber: bookingNumber.isNotEmpty ? bookingNumber : 'Booking',
      route: '$fromLocation -> $toLocation',
      truck: truckReg,
      driver: driverName,
      amount: amount,
      platformFee: 0,
      netEarnings: amount,
      status: status,
      settledAt: bookingTime.isNotEmpty ? bookingTime : null,
    );
  }
}

double _readTripDistance(Map<String, dynamic> json) {
  final raw = json['distance'];
  if (raw is num) return raw.toDouble();
  final parsed = double.tryParse(raw?.toString() ?? '');
  if (parsed != null) return parsed;
  return _doubleFrom(json, const [
    'distance_km',
    'distanceKm',
    'route_distance',
  ]);
}
