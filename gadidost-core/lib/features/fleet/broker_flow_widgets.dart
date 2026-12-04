import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/booking/data/client_booking_models.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/features/shared/data/driver_request_negotiation.dart';
import 'package:gadidost_core/features/shared/data/trip_route_stop.dart';

typedef BrokerTrucksQuery = ({String? status, int page, int limit});
typedef BrokerDriversQuery = ({String? status, int page, int limit});
typedef BrokerJobRequestsQuery = ({int page, int limit});
typedef BrokerDriverRequestsQuery = ({int page, int limit});

const int _brokerFetchPageLimit = 100;
const int _brokerFetchMaxPages = 50;

final brokerPendingRequestsProvider = FutureProvider.autoDispose<int>((
  ref,
) async {
  final session = ref.watch(authSessionProvider).valueOrNull;
  if (session == null) {
    throw StateError('No active session');
  }

  final requests = await fetchAllBrokerJobRequests(
    ref.watch(apiClientProvider),
    accessToken: session.tokens.accessToken,
  );

  return requests.where(isBrokerJobRequestAttentionCount).length;
});

final brokerActiveJobsCountProvider = FutureProvider.autoDispose<int>((
  ref,
) async {
  final session = ref.watch(authSessionProvider).valueOrNull;
  if (session == null) {
    throw StateError('No active session');
  }

  final response = await ref
      .watch(apiClientProvider)
      .getBookings(
        accessToken: session.tokens.accessToken,
        status:
            'assigned,accepted,confirmed,en_route_pickup,picked_up,in_transit',
        page: 1,
        limit: 1,
      )
      .catchError((_) => <String, dynamic>{});

  final data = _asMap(response['data']);
  return _readInt(response, const ['total', 'count']) ??
      _readInt(data, const ['total', 'count']) ??
      _extractItems(data, response).length;
});

final brokerHistoryProvider =
    FutureProvider.autoDispose<List<TrackingDemoShipment>>((ref) async {
      final session = ref.watch(authSessionProvider).valueOrNull;
      if (session == null) {
        throw StateError('No active session');
      }

      final requests = await fetchAllBrokerJobRequests(
        ref.watch(apiClientProvider),
        accessToken: session.tokens.accessToken,
      );

      return requests
          .where((request) => !isPendingBookingRequest(request))
          .map(brokerRequestToShipment)
          .toList();
    });

final brokerJobRequestsProvider = FutureProvider.autoDispose
    .family<List<BookingRequest>, BrokerJobRequestsQuery>((ref, query) async {
      final session = ref.watch(authSessionProvider).valueOrNull;
      if (session == null) {
        throw StateError('No active session');
      }

      return fetchAllBrokerJobRequests(
        ref.watch(apiClientProvider),
        accessToken: session.tokens.accessToken,
        initialPage: query.page,
        pageLimit: query.limit,
      );
    });

final brokerDriverRequestsProvider = FutureProvider.autoDispose
    .family<List<BrokerDriverRequest>, BrokerDriverRequestsQuery>((
      ref,
      query,
    ) async {
      final session = ref.watch(authSessionProvider).valueOrNull;
      if (session == null) {
        throw StateError('No active session');
      }

      final response = await ref
          .watch(apiClientProvider)
          .getDriverRequests(
            accessToken: session.tokens.accessToken,
            page: query.page,
            limit: query.limit,
          );

      return _BrokerDriverRequestPage.fromJson(
        response,
      ).requests.where((request) => request.driverTimedOut).toList();
    });

final brokerTrucksProvider = FutureProvider.autoDispose
    .family<List<BrokerVehicle>, BrokerTrucksQuery>((ref, query) async {
      final session = ref.watch(authSessionProvider).valueOrNull;
      if (session == null) {
        throw StateError('No active session');
      }

      final response = await ref
          .watch(apiClientProvider)
          .getTrucks(
            accessToken: session.tokens.accessToken,
            status: query.status,
            page: query.page,
            limit: query.limit,
          );

      return _BrokerTruckPage.fromJson(response).vehicles;
    });

final brokerDriversApiProvider = FutureProvider.autoDispose
    .family<List<BrokerDriver>, BrokerDriversQuery>((ref, query) async {
      final session = ref.watch(authSessionProvider).valueOrNull;
      if (session == null) {
        throw StateError('No active session');
      }

      final response = await ref
          .watch(apiClientProvider)
          .getDrivers(
            accessToken: session.tokens.accessToken,
            status: query.status,
            page: query.page,
            limit: query.limit,
          );

      return _BrokerDriverPage.fromJson(response).drivers;
    });

final brokerVehiclesProvider = FutureProvider.autoDispose<List<BrokerVehicle>>((
  ref,
) async {
  final session = ref.watch(authSessionProvider).valueOrNull;
  if (session == null) {
    throw StateError('No active session');
  }

  final response = await ref
      .watch(apiClientProvider)
      .getTrucks(accessToken: session.tokens.accessToken, page: 1, limit: 100);

  return _BrokerTruckPage.fromJson(response).vehicles;
});

final brokerDriversProvider = FutureProvider.autoDispose<List<BrokerDriver>>((
  ref,
) async {
  final session = ref.watch(authSessionProvider).valueOrNull;
  if (session == null) {
    throw StateError('No active session');
  }

  final response = await ref
      .watch(apiClientProvider)
      .getDrivers(accessToken: session.tokens.accessToken, page: 1, limit: 100);

  return _BrokerDriverPage.fromJson(response).drivers;
});

enum BrokerVehicleStatus { idle, onTrip, maintenance }

enum BrokerDriverStatus { onTrip, idle, offline }

class BookingRequest {
  const BookingRequest({
    required this.id,
    required this.status,
    required this.pendingConfirmationBy,
    required this.clientName,
    required this.clientPhone,
    required this.clientInitials,
    required this.productName,
    required this.from,
    required this.to,
    required this.weight,
    required this.vehicleType,
    required this.value,
    required this.distance,
    required this.etaText,
    required this.requestedAt,
    this.driverId = '',
    this.truckId = '',
    this.assignedDriverName = '',
    this.assignedTruckName = '',
    this.expiresInMinutes = 0,
    this.isExpress = false,
    this.respondentCountersUsed = 0,
    this.maxCountersPerSide = 0,
    this.offerHistory = const <BookingOfferHistoryEntry>[],
  });

  final String id;
  final String status;
  final String pendingConfirmationBy;
  final String clientName;
  final String clientPhone;
  final String clientInitials;
  final String productName;
  final String from;
  final String to;
  final String weight;
  final String vehicleType;
  final String value;
  final String distance;
  final String etaText;
  final String requestedAt;
  final String driverId;
  final String truckId;
  final String assignedDriverName;
  final String assignedTruckName;
  final int expiresInMinutes;
  final bool isExpress;
  final int respondentCountersUsed;
  final int maxCountersPerSide;
  final List<BookingOfferHistoryEntry> offerHistory;
}

class BookingOfferHistoryEntry {
  const BookingOfferHistoryEntry({required this.by, required this.amount});

  final String by;
  final double amount;
}

class BrokerContactInfo {
  const BrokerContactInfo({required this.name, required this.phone});

  final String name;
  final String phone;
}

class BrokerDriverRequest {
  const BrokerDriverRequest({
    required this.id,
    required this.bookingId,
    required this.jobRequestId,
    required this.bookingNumber,
    required this.pendingConfirmationBy,
    required this.clientName,
    required this.clientPhone,
    required this.driverName,
    required this.driverPhone,
    required this.brokerName,
    required this.brokerPhone,
    required this.truckReg,
    required this.truckType,
    required this.truckCategory,
    required this.pickup,
    required this.drop,
    required this.weight,
    required this.amount,
    required this.status,
    required this.driverTimedOut,
    required this.offerCount,
    required this.isExpress,
    required this.requestedAt,
    required this.updatedAt,
    required this.raw,
    this.isPartLoad = false,
    this.truckCapacityTons,
    this.truckSpareTons,
    this.isAdminAssigned = false,
    this.noNegotiation = false,
    this.respondentCountersUsed = 0,
    this.maxCountersPerSide = 0,
  });

  final String id;
  final String bookingId;
  final String jobRequestId;

  /// Counter-offers the responding side (driver/broker) has already used,
  /// and the server's per-side cap (0 = not sent → unlimited).
  final int respondentCountersUsed;
  final int maxCountersPerSide;

  /// Web parity (DriverRequestCard.jsx `respondentCounterLimitReached`):
  /// once the cap is used up only Accept/Decline remain.
  bool get counterLimitReached =>
      maxCountersPerSide > 0 && respondentCountersUsed >= maxCountersPerSide;

  /// Set by the backend only for admin-assign origin rows.
  final bool isAdminAssigned;

  /// Backend-provided lock: true for broker-assigned AND admin-assigned rows.
  /// Use this (not [jobRequestId]) to decide whether Counter is allowed.
  final bool noNegotiation;
  final String bookingNumber;
  final String pendingConfirmationBy;
  final String clientName;
  final String clientPhone;
  final String driverName;
  final String driverPhone;
  final String brokerName;
  final String brokerPhone;
  final String truckReg;
  final String truckType;
  final String truckCategory;
  final String pickup;
  final String drop;
  final String weight;
  final double amount;
  final String status;
  final bool driverTimedOut;
  final int offerCount;
  final bool isExpress;
  final bool isPartLoad;
  final double? truckCapacityTons;
  final double? truckSpareTons;
  final DateTime? requestedAt;
  final DateTime? updatedAt;
  final Map<String, dynamic> raw;
}

bool brokerLooksLikeTimedOutNegotiationPayload(Map<String, dynamic> payload) {
  final combinedText = [
    _readString(payload, const ['title']),
    _readString(payload, const ['message']),
    _readString(payload, const ['body']),
    _readString(payload, const ['type']),
  ].join(' ').toLowerCase();

  return combinedText.contains('timed out') ||
      combinedText.contains('broker handoff') ||
      combinedText.contains('negotiation') ||
      payload['driverTimedOut'] == true ||
      payload['driver_timed_out'] == true ||
      _readString(payload, const ['bookingId', 'booking_id']).isNotEmpty ||
      _readString(payload, const [
        'request_id',
        'driver_request_id',
      ]).isNotEmpty;
}

BrokerDriverRequest brokerDriverRequestFromNotificationPayload(
  Map<String, dynamic> payload,
) {
  final data = _asMap(payload['data']);
  final request = _asMap(data['request']);
  final source = request.isNotEmpty ? request : data;
  final route = _asMap(source['route']);
  final truck = _asMap(source['truck']);
  final driver = _asMap(source['driver']);
  final broker = _asMap(source['broker']);
  final load = _asMap(source['load']);
  final contact = brokerContactInfoFromPayload(payload);
  final bookingId = _readString(payload, const ['bookingId', 'booking_id']);
  final requestId = _readString(payload, const [
    'request_id',
    'driver_request_id',
    'id',
  ]);
  final bookingNumber = _readString(payload, const [
    'bookingNumber',
    'booking_number',
  ]);
  final pendingConfirmationBy = _readString(payload, const [
    'pendingConfirmationBy',
    'pending_confirmation_by',
  ]).toLowerCase();
  final status = _readString(payload, const ['status']).isEmpty
      ? 'requested'
      : _readString(payload, const ['status']);
  final jobRequestId = _firstNonEmpty([
    _readString(payload, const ['jobRequestId', 'job_request_id']),
    _readString(source, const ['jobRequestId', 'job_request_id']),
  ]);
  final isAdminAssigned =
      readIsAdminAssignedFlag(payload) || readIsAdminAssignedFlag(source);
  final noNegotiationSource = hasNoNegotiationFlag(payload) ? payload : source;
  return BrokerDriverRequest(
    id: requestId.isNotEmpty ? requestId : bookingId,
    bookingId: bookingId,
    jobRequestId: jobRequestId,
    isAdminAssigned: isAdminAssigned,
    noNegotiation: readNoNegotiationFlag(
      noNegotiationSource,
      jobRequestId: jobRequestId,
      isAdminAssigned: isAdminAssigned,
    ),
    respondentCountersUsed:
        _readInt(payload, _respondentCountersUsedKeys) ??
        _readInt(source, _respondentCountersUsedKeys) ??
        0,
    maxCountersPerSide:
        _readInt(payload, _maxCountersPerSideKeys) ??
        _readInt(source, _maxCountersPerSideKeys) ??
        0,
    bookingNumber: bookingNumber,
    pendingConfirmationBy: pendingConfirmationBy,
    clientName: contact.name,
    clientPhone: contact.phone,
    driverName: _firstNonEmpty([
      _readString(payload, const ['driverName', 'driver_name']),
      _readString(source, const ['driverName', 'driver_name']),
      _readString(driver, const ['name', 'full_name', 'display_name']),
    ]),
    driverPhone: _firstNonEmpty([
      _readString(payload, const ['driverPhone', 'driver_phone']),
      _readString(source, const ['driverPhone', 'driver_phone']),
      _readString(driver, const ['phone', 'mobile']),
    ]),
    brokerName: _firstNonEmpty([
      _readString(payload, const ['brokerName', 'broker_name']),
      _readString(source, const ['brokerName', 'broker_name']),
      _readString(broker, const ['name', 'full_name', 'display_name']),
    ]),
    brokerPhone: _firstNonEmpty([
      _readString(payload, const ['brokerPhone', 'broker_phone']),
      _readString(source, const ['brokerPhone', 'broker_phone']),
      _readString(broker, const ['phone', 'mobile']),
    ]),
    truckReg: _firstNonEmpty([
      _readString(payload, const ['truckReg', 'truck_reg']),
      _readString(source, const ['truckReg', 'truck_reg']),
      _readString(truck, const [
        'registrationNumber',
        'registration_number',
        'plateNumber',
        'plate_number',
        'plate',
      ]),
    ]),
    truckType: _firstNonEmpty([
      _readString(payload, const ['truckType', 'truck_type']),
      _readString(source, const ['truckType', 'truck_type']),
      _readString(truck, const [
        'type',
        'truckType',
        'truck_type',
        'vehicleType',
      ]),
    ]),
    truckCategory: _firstNonEmpty([
      _readString(payload, const ['truckCategory', 'truck_category']),
      _readString(source, const ['truckCategory', 'truck_category']),
      _readString(truck, const ['category', 'truckCategory', 'truck_category']),
    ]),
    pickup: _firstNonEmpty([
      _readString(payload, const ['pickup']),
      _readString(source, const [
        'pickup',
        'pickupLocation',
        'pickup_location',
      ]),
      _readString(route, const ['from', 'pickup', 'origin', 'source']),
    ]),
    drop: _firstNonEmpty([
      _readString(payload, const ['drop']),
      _readString(source, const [
        'drop',
        'dropoffLocation',
        'dropoff_location',
      ]),
      _readString(route, const ['to', 'dropoff', 'destination', 'target']),
    ]),
    weight: _firstNonEmpty([
      _readString(payload, const ['weight']),
      _readString(source, const ['weight']),
      _readString(load, const ['weight', 'cargo_weight', 'load_weight']),
    ]),
    amount: _readDouble(payload, const ['amount', 'price', 'value']),
    status: status,
    driverTimedOut: true,
    offerCount: 0,
    isExpress:
        _readBool(payload, const ['isExpress', 'is_express']) ||
        _readBool(source, const ['isExpress', 'is_express']),
    isPartLoad:
        _readBool(payload, const [
          'isPartLoad',
          'is_part_load',
          'partLoad',
          'part_load',
        ]) ||
        _readBool(source, const [
          'isPartLoad',
          'is_part_load',
          'partLoad',
          'part_load',
        ]),
    truckCapacityTons:
        _readOptionalDouble(payload, const [
          'truckCapacityTons',
          'truck_capacity_tons',
          'capacityTons',
          'capacity_tons',
        ]) ??
        _readOptionalDouble(source, const [
          'truckCapacityTons',
          'truck_capacity_tons',
          'capacityTons',
          'capacity_tons',
        ]) ??
        _readOptionalDouble(truck, const ['capacityTons', 'capacity_tons']),
    truckSpareTons:
        _readOptionalDouble(payload, const [
          'truckSpareTons',
          'truck_spare_tons',
          'spareTons',
          'spare_tons',
        ]) ??
        _readOptionalDouble(source, const [
          'truckSpareTons',
          'truck_spare_tons',
          'spareTons',
          'spare_tons',
        ]) ??
        _readOptionalDouble(truck, const ['spareTons', 'spare_tons']),
    requestedAt: _parseDateTimeObject(
      payload['createdAt'] ?? payload['created_at'] ?? payload['requested_at'],
    ),
    updatedAt: _parseDateTimeObject(
      payload['updatedAt'] ?? payload['updated_at'],
    ),
    raw: payload,
  );
}

class _BrokerJobRequestPage {
  const _BrokerJobRequestPage({required this.requests});

  factory _BrokerJobRequestPage.fromJson(Map<String, dynamic> json) {
    final data = _asMap(json['data']);
    final items = _extractItems(data, json);
    return _BrokerJobRequestPage(
      requests: items
          .whereType<Map<String, dynamic>>()
          .map(_bookingRequestFromJson)
          .where((request) => request.id.isNotEmpty)
          .toList(),
    );
  }

  final List<BookingRequest> requests;
}

class _BrokerDriverRequestPage {
  const _BrokerDriverRequestPage({required this.requests});

  factory _BrokerDriverRequestPage.fromJson(Map<String, dynamic> json) {
    final data = _asMap(json['data']);
    final items = _extractItems(data, json);
    return _BrokerDriverRequestPage(
      requests: items
          .whereType<Map<String, dynamic>>()
          .map(_brokerDriverRequestFromJson)
          .where((request) => request.id.isNotEmpty)
          .toList(),
    );
  }

  final List<BrokerDriverRequest> requests;
}

Future<List<BookingRequest>> fetchAllBrokerJobRequests(
  SskApiClient api, {
  required String accessToken,
  int initialPage = 1,
  int pageLimit = _brokerFetchPageLimit,
}) async {
  final requestsById = <String, BookingRequest>{};
  var page = initialPage < 1 ? 1 : initialPage;
  final limit = pageLimit <= 0 ? _brokerFetchPageLimit : pageLimit;

  for (
    var fetchedPages = 0;
    fetchedPages < _brokerFetchMaxPages;
    fetchedPages++
  ) {
    final response = await api.getJobRequests(
      accessToken: accessToken,
      page: page,
      limit: limit,
    );
    final pageRequests = _BrokerJobRequestPage.fromJson(response).requests;
    var addedThisPage = 0;
    for (final request in pageRequests) {
      if (!requestsById.containsKey(request.id)) {
        addedThisPage += 1;
      }
      requestsById[request.id] = request;
    }
    if (page > 1 && addedThisPage == 0) {
      break;
    }
    if (!_hasMoreBrokerPages(
      response,
      page: page,
      pageItemCount: pageRequests.length,
      accumulatedItemCount: requestsById.length,
      limit: limit,
    )) {
      break;
    }
    page += 1;
  }

  return requestsById.values.toList(growable: false);
}

BookingRequest _bookingRequestFromJson(Map<String, dynamic> json) {
  final offerHistory = _asList(json['offerHistory'] ?? json['offer_history'])
      .whereType<Map<String, dynamic>>()
      .map(
        (entry) => BookingOfferHistoryEntry(
          by: _readString(entry, const [
            'by',
            'actor',
            'side',
            'role',
          ]).toLowerCase(),
          amount: _readDouble(entry, const ['amount', 'price', 'value']),
        ),
      )
      .where((entry) => entry.amount > 0)
      .toList(growable: false);
  final load = _asMap(json['load']);
  final route = _asMap(json['route']);
  final cargo = _asMap(json['cargo']);
  final booking = _asMap(json['booking']);
  final request = _asMap(json['request']);
  final truck = _asMap(json['truck']);
  final driver = _asMap(json['driver']);
  final contact = brokerContactInfoFromPayload(json);
  final source = request.isNotEmpty
      ? request
      : booking.isNotEmpty
      ? booking
      : json;
  final sourceRoute = _asMap(source['route']);
  final sourceLoad = _asMap(source['load']);
  final bookingRoute = _asMap(booking['route']);
  final requestStatus = _firstNonEmpty([
    _readString(json, const [
      'status',
      'job_status',
      'jobStatus',
      'request_status',
      'requestStatus',
      'booking_status',
      'bookingStatus',
      'state',
    ]),
    _readString(source, const [
      'status',
      'job_status',
      'jobStatus',
      'request_status',
      'requestStatus',
      'booking_status',
      'bookingStatus',
      'state',
    ]),
    _readString(request, const [
      'status',
      'job_status',
      'jobStatus',
      'request_status',
      'requestStatus',
      'booking_status',
      'bookingStatus',
      'state',
    ]),
    _readString(booking, const [
      'status',
      'job_status',
      'jobStatus',
      'request_status',
      'requestStatus',
      'booking_status',
      'bookingStatus',
      'state',
    ]),
  ]).toLowerCase();
  final bookingStatus = _firstNonEmpty([
    _readString(booking, const [
      'status',
      'booking_status',
      'bookingStatus',
      'state',
    ]),
    _readString(json, const ['booking_status', 'bookingStatus']),
  ]).toLowerCase();
  final status = _isCancelledRequestStatus(bookingStatus)
      ? bookingStatus
      : requestStatus;
  final pendingConfirmationBy = _firstNonEmpty([
    _readString(json, const [
      'pendingConfirmationBy',
      'pending_confirmation_by',
    ]),
    _readString(source, const [
      'pendingConfirmationBy',
      'pending_confirmation_by',
    ]),
    _readString(request, const [
      'pendingConfirmationBy',
      'pending_confirmation_by',
    ]),
    _readString(booking, const [
      'pendingConfirmationBy',
      'pending_confirmation_by',
    ]),
  ]).toLowerCase();
  final createdAt = _readString(json, const [
    'created_at',
    'createdAt',
    'requested_at',
    'requestedAt',
  ]);
  final expiresIn =
      int.tryParse(_readString(json, const ['expires_in', 'expiresIn'])) ?? 0;
  final productName = _firstNonEmpty([
    _readString(json, const [
      'product_name',
      'cargo_name',
      'title',
      'shipment_name',
      'package_name',
    ]),
    _readString(source, const [
      'product_name',
      'cargo_name',
      'title',
      'shipment_name',
      'package_name',
    ]),
    _readString(cargo, const ['name', 'title', 'description']),
    'Booking request',
  ]);
  final fromLocation = _firstNonEmpty([
    _readLocationString(json, const [
      'pickup',
      'from',
      'pickup_location',
      'pickup_address',
      'pickupLocation',
      'pickupAddress',
      'pickup_location_name',
      'pickupLocationName',
      'origin',
      'origin_address',
      'originAddress',
      'source',
      'pickup_details',
      'pickupDetails',
    ]),
    _readLocationString(source, const [
      'pickup',
      'from',
      'pickup_location',
      'pickup_address',
      'pickupLocation',
      'pickupAddress',
      'pickup_location_name',
      'pickupLocationName',
      'origin',
      'origin_address',
      'originAddress',
      'source',
      'pickup_details',
      'pickupDetails',
    ]),
    _readLocationString(request, const [
      'pickup',
      'from',
      'pickup_location',
      'pickup_address',
      'pickupLocation',
      'pickupAddress',
      'pickup_location_name',
      'pickupLocationName',
      'origin',
      'origin_address',
      'originAddress',
      'source',
      'pickup_details',
      'pickupDetails',
    ]),
    _readLocationString(booking, const [
      'pickup',
      'from',
      'pickup_location',
      'pickup_address',
      'pickupLocation',
      'pickupAddress',
      'pickup_location_name',
      'pickupLocationName',
      'origin',
      'origin_address',
      'originAddress',
      'source',
      'pickup_details',
      'pickupDetails',
    ]),
    _readLocationString(route, const [
      'from',
      'pickup',
      'pickup_location',
      'pickup_address',
      'pickupLocation',
      'pickup_address',
      'pickupAddress',
      'pickup_location_name',
      'pickupLocationName',
      'origin',
      'origin_address',
      'originAddress',
      'source',
    ]),
    _readLocationString(sourceRoute, const [
      'from',
      'pickup',
      'pickup_location',
      'pickup_address',
      'pickupLocation',
      'pickup_address',
      'pickupAddress',
      'pickup_location_name',
      'pickupLocationName',
      'origin',
      'origin_address',
      'originAddress',
      'source',
    ]),
    _readLocationString(bookingRoute, const [
      'from',
      'pickup',
      'pickup_location',
      'pickup_address',
      'pickupLocation',
      'pickupAddress',
      'pickup_location_name',
      'pickupLocationName',
      'origin',
      'origin_address',
      'originAddress',
      'source',
    ]),
    'Pickup location not provided',
  ]);
  final toLocation = _firstNonEmpty([
    _readLocationString(json, const [
      'drop',
      'dropoff',
      'drop_off',
      'to',
      'dropoff_location',
      'drop_off_location',
      'drop_location',
      'dropoffLocation',
      'dropOffLocation',
      'dropoffAddress',
      'dropAddress',
      'drop_address',
      'drop_location_name',
      'dropLocationName',
      'destination',
      'destination_address',
      'destinationAddress',
      'target',
      'drop_details',
      'dropDetails',
      'dropoff_details',
      'dropoffDetails',
    ]),
    _readLocationString(source, const [
      'drop',
      'dropoff',
      'drop_off',
      'to',
      'dropoff_location',
      'drop_off_location',
      'drop_location',
      'dropoffLocation',
      'dropOffLocation',
      'dropoffAddress',
      'dropAddress',
      'drop_address',
      'drop_location_name',
      'dropLocationName',
      'destination',
      'destination_address',
      'destinationAddress',
      'target',
      'drop_details',
      'dropDetails',
      'dropoff_details',
      'dropoffDetails',
    ]),
    _readLocationString(request, const [
      'drop',
      'dropoff',
      'drop_off',
      'to',
      'dropoff_location',
      'drop_off_location',
      'drop_location',
      'dropoffLocation',
      'dropOffLocation',
      'dropoffAddress',
      'dropAddress',
      'drop_address',
      'drop_location_name',
      'dropLocationName',
      'destination',
      'destination_address',
      'destinationAddress',
      'target',
      'drop_details',
      'dropDetails',
      'dropoff_details',
      'dropoffDetails',
    ]),
    _readLocationString(booking, const [
      'drop',
      'dropoff',
      'drop_off',
      'to',
      'dropoff_location',
      'drop_off_location',
      'drop_location',
      'dropoffLocation',
      'dropOffLocation',
      'dropoffAddress',
      'dropAddress',
      'drop_address',
      'drop_location_name',
      'dropLocationName',
      'destination',
      'destination_address',
      'destinationAddress',
      'target',
      'drop_details',
      'dropDetails',
      'dropoff_details',
      'dropoffDetails',
    ]),
    _readLocationString(route, const [
      'to',
      'drop',
      'dropoff',
      'dropoff_location',
      'drop_location',
      'dropoffLocation',
      'dropOffLocation',
      'dropoffAddress',
      'dropAddress',
      'drop_address',
      'drop_location_name',
      'dropLocationName',
      'destination',
      'destination_address',
      'destinationAddress',
      'target',
    ]),
    _readLocationString(sourceRoute, const [
      'to',
      'drop',
      'dropoff',
      'dropoff_location',
      'drop_location',
      'dropoffLocation',
      'dropOffLocation',
      'dropoffAddress',
      'dropAddress',
      'drop_address',
      'drop_location_name',
      'dropLocationName',
      'destination',
      'destination_address',
      'destinationAddress',
      'target',
    ]),
    _readLocationString(bookingRoute, const [
      'to',
      'drop',
      'dropoff',
      'dropoff_location',
      'drop_location',
      'dropoffLocation',
      'dropOffLocation',
      'dropoffAddress',
      'dropAddress',
      'drop_address',
      'drop_location_name',
      'dropLocationName',
      'destination',
      'destination_address',
      'destinationAddress',
      'target',
    ]),
    'Drop-off location not provided',
  ]);
  final weight = _firstNonEmpty([
    _readString(json, const [
      'weight',
      'cargo_weight',
      'load_weight',
      'cargoWeight',
      'loadWeight',
    ]),
    _readString(load, const [
      'weight',
      'cargo_weight',
      'load_weight',
      'cargoWeight',
      'loadWeight',
    ]),
    _readString(source, const [
      'weight',
      'cargo_weight',
      'load_weight',
      'cargoWeight',
      'loadWeight',
    ]),
    _readString(sourceLoad, const [
      'weight',
      'cargo_weight',
      'load_weight',
      'cargoWeight',
      'loadWeight',
    ]),
    'N/A',
  ]);
  final vehicleType = _firstNonEmpty([
    _readString(json, const [
      'vehicle_type',
      'truck_type',
      'required_vehicle_type',
      'vehicleType',
      'truckType',
      'requiredVehicleType',
    ]),
    _readString(load, const [
      'vehicle_type',
      'truck_type',
      'required_vehicle_type',
      'vehicleType',
      'truckType',
      'requiredVehicleType',
    ]),
    _readString(source, const [
      'vehicle_type',
      'truck_type',
      'required_vehicle_type',
      'vehicleType',
      'truckType',
      'requiredVehicleType',
    ]),
    _readString(sourceLoad, const [
      'vehicle_type',
      'truck_type',
      'required_vehicle_type',
      'vehicleType',
      'truckType',
      'requiredVehicleType',
    ]),
    'Truck',
  ]);
  final value = _firstNonEmpty([
    _readString(json, const [
      'value',
      'price',
      'amount',
      'quoted_price',
      'fare',
    ]),
    _readString(load, const [
      'value',
      'price',
      'amount',
      'quoted_price',
      'fare',
    ]),
    _readString(source, const [
      'value',
      'price',
      'amount',
      'quoted_price',
      'fare',
    ]),
    _readString(sourceLoad, const [
      'value',
      'price',
      'amount',
      'quoted_price',
      'fare',
    ]),
    _readString(json, const ['amountText', 'priceText']),
    _readString(source, const ['amountText', 'priceText']),
    '₹0',
  ]);
  final driverId = _firstNonEmpty([
    _readString(json, const ['driver_id', 'driverId', 'assigned_driver_id']),
    _readString(source, const ['driver_id', 'driverId', 'assigned_driver_id']),
    _readString(request, const ['driver_id', 'driverId', 'assigned_driver_id']),
    _readString(booking, const ['driver_id', 'driverId', 'assigned_driver_id']),
  ]);
  final truckId = _firstNonEmpty([
    _readString(json, const ['truck_id', 'truckId', 'assigned_truck_id']),
    _readString(source, const ['truck_id', 'truckId', 'assigned_truck_id']),
    _readString(request, const ['truck_id', 'truckId', 'assigned_truck_id']),
    _readString(booking, const ['truck_id', 'truckId', 'assigned_truck_id']),
  ]);
  final assignedDriverName = _firstNonEmpty([
    _readString(json, const [
      'assigned_driver_name',
      'assignedDriverName',
      'driver_name',
      'driverName',
    ]),
    _readString(source, const [
      'assigned_driver_name',
      'assignedDriverName',
      'driver_name',
      'driverName',
    ]),
    _readString(request, const [
      'assigned_driver_name',
      'assignedDriverName',
      'driver_name',
      'driverName',
    ]),
    _readString(booking, const [
      'assigned_driver_name',
      'assignedDriverName',
      'driver_name',
      'driverName',
    ]),
    _readNestedName(driver, const ['name', 'full_name', 'display_name']),
  ]);
  final assignedTruckName = _firstNonEmpty([
    _readString(json, const [
      'assigned_truck_name',
      'assignedTruckName',
      'truck_name',
      'truckName',
      'truck_reg',
      'truckReg',
    ]),
    _readString(source, const [
      'assigned_truck_name',
      'assignedTruckName',
      'truck_name',
      'truckName',
      'truck_reg',
      'truckReg',
    ]),
    _readString(request, const [
      'assigned_truck_name',
      'assignedTruckName',
      'truck_name',
      'truckName',
      'truck_reg',
      'truckReg',
    ]),
    _readString(booking, const [
      'assigned_truck_name',
      'assignedTruckName',
      'truck_name',
      'truckName',
      'truck_reg',
      'truckReg',
    ]),
    _readNestedName(truck, const ['name', 'full_name', 'display_name']),
  ]);

  final requestId = _firstNonEmpty([
    _readString(json, const [
      'id',
      'requestId',
      'request_id',
      'jobRequestId',
      'job_request_id',
      'uuid',
    ]),
    _readString(request, const [
      'id',
      'requestId',
      'request_id',
      'jobRequestId',
      'job_request_id',
      'uuid',
    ]),
  ]);

  return BookingRequest(
    id: requestId,
    status: status.isEmpty ? 'unknown' : status,
    pendingConfirmationBy: pendingConfirmationBy,
    clientName: contact.name,
    clientPhone: contact.phone,
    clientInitials: _initials(contact.name),
    productName: productName,
    from: fromLocation,
    to: toLocation,
    weight: weight,
    vehicleType: vehicleType,
    value: value,
    distance: _readString(json, const [
      'distance',
      'trip_distance',
      'route_distance',
    ]),
    etaText: _firstNonEmpty([
      _readString(json, const ['eta_text', 'eta', 'eta_minutes']),
      _formatRelativeTime(createdAt),
    ]),
    requestedAt: _formatRelativeTime(createdAt),
    driverId: driverId,
    truckId: truckId,
    assignedDriverName: assignedDriverName,
    assignedTruckName: assignedTruckName,
    expiresInMinutes: expiresIn,
    isExpress:
        _readBool(json, const ['isExpress', 'is_express']) ||
        _readBool(source, const ['isExpress', 'is_express']) ||
        _readBool(booking, const ['isExpress', 'is_express']),
    respondentCountersUsed:
        _readInt(json, const [
          'respondentCountersUsed',
          'respondent_counters_used',
        ]) ??
        _readInt(source, const [
          'respondentCountersUsed',
          'respondent_counters_used',
        ]) ??
        0,
    maxCountersPerSide:
        _readInt(json, const ['maxCountersPerSide', 'max_counters_per_side']) ??
        _readInt(source, const [
          'maxCountersPerSide',
          'max_counters_per_side',
        ]) ??
        0,
    offerHistory: offerHistory,
  );
}

const _respondentCountersUsedKeys = [
  'respondentCountersUsed',
  'respondent_counters_used',
];
const _maxCountersPerSideKeys = ['maxCountersPerSide', 'max_counters_per_side'];

BrokerDriverRequest _brokerDriverRequestFromJson(Map<String, dynamic> json) {
  final offerHistory = _asList(json['offerHistory'] ?? json['offer_history']);
  final driverTimedOut =
      json['driverTimedOut'] == true || json['driver_timed_out'] == true;
  final route = _asMap(json['route']);
  final truck = _asMap(json['truck']);
  final driver = _asMap(json['driver']);
  final broker = _asMap(json['broker']);
  final load = _asMap(json['load']);
  final contact = brokerContactInfoFromPayload(json, fallbackName: '');
  final pendingConfirmationBy = _readString(json, const [
    'pendingConfirmationBy',
    'pending_confirmation_by',
  ]).toLowerCase();
  final jobRequestId = _readString(json, const [
    'jobRequestId',
    'job_request_id',
  ]);
  final isAdminAssigned = readIsAdminAssignedFlag(json);
  return BrokerDriverRequest(
    id: _readString(json, const [
      'id',
      'request_id',
      'driver_request_id',
      'uuid',
    ]),
    bookingId: _readString(json, const ['bookingId', 'booking_id']),
    jobRequestId: jobRequestId,
    isAdminAssigned: isAdminAssigned,
    noNegotiation: readNoNegotiationFlag(
      json,
      jobRequestId: jobRequestId,
      isAdminAssigned: isAdminAssigned,
    ),
    respondentCountersUsed: _readInt(json, _respondentCountersUsedKeys) ?? 0,
    maxCountersPerSide: _readInt(json, _maxCountersPerSideKeys) ?? 0,
    bookingNumber: _readString(json, const ['bookingNumber', 'booking_number']),
    pendingConfirmationBy: pendingConfirmationBy,
    clientName: contact.name,
    clientPhone: contact.phone,
    driverName: _firstNonEmpty([
      _readString(json, const ['driverName', 'driver_name']),
      _readString(driver, const ['name', 'full_name', 'display_name']),
    ]),
    driverPhone: _firstNonEmpty([
      _readString(json, const ['driverPhone', 'driver_phone']),
      _readString(driver, const ['phone', 'mobile']),
    ]),
    brokerName: _firstNonEmpty([
      _readString(json, const ['brokerName', 'broker_name']),
      _readString(broker, const ['name', 'full_name', 'display_name']),
    ]),
    brokerPhone: _firstNonEmpty([
      _readString(json, const ['brokerPhone', 'broker_phone']),
      _readString(broker, const ['phone', 'mobile']),
    ]),
    truckReg: _firstNonEmpty([
      _readString(json, const ['truckReg', 'truck_reg']),
      _readString(truck, const [
        'registrationNumber',
        'registration_number',
        'plateNumber',
        'plate_number',
        'plate',
      ]),
    ]),
    truckType: _firstNonEmpty([
      _readString(json, const ['truckType', 'truck_type']),
      _readString(truck, const [
        'type',
        'truckType',
        'truck_type',
        'vehicleType',
      ]),
    ]),
    truckCategory: _firstNonEmpty([
      _readString(json, const ['truckCategory', 'truck_category']),
      _readString(truck, const ['category', 'truckCategory', 'truck_category']),
    ]),
    pickup: _firstNonEmpty([
      _readString(json, const ['pickup']),
      _readString(route, const ['from', 'pickup', 'origin', 'source']),
    ]),
    drop: _firstNonEmpty([
      _readString(json, const ['drop']),
      _readString(route, const ['to', 'dropoff', 'destination', 'target']),
    ]),
    weight: _firstNonEmpty([
      _readString(json, const ['weight']),
      _readString(load, const ['weight', 'cargo_weight', 'load_weight']),
    ]),
    amount: _readDouble(json, const ['amount', 'price', 'value']),
    status: _readString(json, const ['status']).isEmpty
        ? 'pending'
        : _readString(json, const ['status']),
    driverTimedOut: driverTimedOut,
    offerCount: offerHistory.length,
    isExpress:
        _readBool(json, const ['isExpress', 'is_express']) ||
        _readBool(_asMap(json['booking']), const ['isExpress', 'is_express']),
    isPartLoad:
        _readBool(json, const [
          'isPartLoad',
          'is_part_load',
          'partLoad',
          'part_load',
        ]) ||
        _readBool(_asMap(json['booking']), const [
          'isPartLoad',
          'is_part_load',
          'partLoad',
          'part_load',
        ]),
    truckCapacityTons:
        _readOptionalDouble(json, const [
          'truckCapacityTons',
          'truck_capacity_tons',
          'capacityTons',
          'capacity_tons',
        ]) ??
        _readOptionalDouble(truck, const ['capacityTons', 'capacity_tons']),
    truckSpareTons:
        _readOptionalDouble(json, const [
          'truckSpareTons',
          'truck_spare_tons',
          'spareTons',
          'spare_tons',
        ]) ??
        _readOptionalDouble(truck, const ['spareTons', 'spare_tons']),
    requestedAt: _parseDateTimeObject(
      json['createdAt'] ?? json['created_at'] ?? json['requested_at'],
    ),
    updatedAt: _parseDateTimeObject(json['updatedAt'] ?? json['updated_at']),
    raw: json,
  );
}

class BrokerVehicle {
  const BrokerVehicle({
    required this.id,
    required this.label,
    required this.plateNumber,
    required this.capacity,
    required this.status,
    required this.assignedDriverName,
    required this.assetPath,
    this.driverId = '',
    this.truckType = '',
    this.category = '',
    this.make = '',
    this.year = '',
    this.insuranceExpiry = '',
    this.bodyType = '',
  });

  final String id;
  final String label;
  final String plateNumber;
  final String capacity;
  final BrokerVehicleStatus status;

  /// Display-only mapping for [label], which is built inside a pure JSON
  /// parser with no l10n available. Only the generic fallback is translated;
  /// real API-supplied labels pass through untouched.
  String labelDisplay(AppLocalizations l10n) =>
      label.trim() == 'Truck' ? l10n.truck : label;
  final String assignedDriverName;
  final String assetPath;
  final String driverId;
  final String truckType;
  final String category;
  final String make;
  final String year;
  final String insuranceExpiry;
  final String bodyType;
}

class _BrokerTruckPage {
  const _BrokerTruckPage({required this.vehicles});

  factory _BrokerTruckPage.fromJson(Map<String, dynamic> json) {
    final data = _asMap(json['data']);
    final items = _extractItems(data, json);
    return _BrokerTruckPage(
      vehicles: items
          .whereType<Map<String, dynamic>>()
          .map(_brokerVehicleFromJson)
          .toList(),
    );
  }

  final List<BrokerVehicle> vehicles;
}

BrokerVehicle _brokerVehicleFromJson(Map<String, dynamic> json) {
  final type = _readString(json, const ['type', 'truck_type', 'vehicle_type']);
  final category = _readString(json, const ['category', 'truck_category']);
  final label = type.isNotEmpty
      ? type
      : labelForTruckCategory(category, category);
  // Resolve art from the real category first — labels are free text and a
  // new category must never fall through to the pooling icon.
  final assetPath = category.isNotEmpty
      ? assetPathForTruckCategory(category)
      : _assetPathForLabel(label);
  final registration = _readString(json, const [
    'registration',
    'plate_number',
    'plate',
    'registration_number',
  ]);
  final capacity = _readString(json, const ['capacity', 'load_capacity']);
  final assignedDriver = _readNestedName(json, const [
    'driver',
    'assigned_driver',
  ]);
  final driverId = _readString(json, const ['driver_id', 'driverId']);
  final make = _readString(json, const ['make']);
  final year = _readString(json, const ['year']);
  final insuranceExpiry = _readString(json, const [
    'insurance_expiry',
    'insuranceExpiry',
  ]);
  final status = _vehicleStatusFromApi(_readString(json, const ['status']));

  return BrokerVehicle(
    id: _readString(json, const ['id', 'truck_id', 'uuid']),
    label: label.isEmpty ? 'Truck' : label,
    plateNumber: registration,
    capacity: capacity,
    status: status,
    assignedDriverName: assignedDriver.isEmpty ? 'Unassigned' : assignedDriver,
    assetPath: assetPath,
    driverId: driverId,
    truckType: type,
    category: category,
    make: make,
    year: year,
    insuranceExpiry: insuranceExpiry,
    bodyType: TruckBodyType.normalize(
      _readString(json, const ['bodyType', 'body_type']),
    ),
  );
}

BrokerVehicle brokerVehicleFromJson(Map<String, dynamic> json) {
  return _brokerVehicleFromJson(json);
}

String _assetPathForLabel(String label) {
  final text = label.toLowerCase();
  // New-type labels first (e.g. a fleet row whose `type` is '17ft Truck').
  if (text.contains('3 wheeler') || text.contains('3_wheeler')) {
    return 'packages/gadidost_core/assets/trucks/small truck.png';
  }
  if (text.contains('tata ace') || text.contains('tata_ace')) {
    return 'packages/gadidost_core/assets/trucks/small truck.png';
  }
  if (text.contains('pickup 8') || text.contains('pickup_8')) {
    return 'packages/gadidost_core/assets/trucks/small truck.png';
  }
  if (text.contains('pickup 10') || text.contains('pickup_10')) {
    return 'packages/gadidost_core/assets/trucks/medium truck.png';
  }
  if (text.contains('32ft') || text.contains('32 ft')) {
    return 'packages/gadidost_core/assets/trucks/big truck.png';
  }
  if (text.contains('22ft') ||
      text.contains('22 ft') ||
      text.contains('19ft') ||
      text.contains('19 ft') ||
      text.contains('17ft') ||
      text.contains('17 ft') ||
      text.contains('14ft') ||
      text.contains('14 ft')) {
    return text.contains('14ft') || text.contains('14 ft')
        ? 'packages/gadidost_core/assets/trucks/medium truck.png'
        : 'packages/gadidost_core/assets/trucks/big truck.png';
  }
  if (text.contains('small')) return 'packages/gadidost_core/assets/trucks/small truck.png';
  if (text.contains('medium')) return 'packages/gadidost_core/assets/trucks/medium truck.png';
  if (text.contains('big') || text.contains('large')) {
    return 'packages/gadidost_core/assets/trucks/big truck.png';
  }
  if (text.contains('part') || text.contains('pool')) {
    return 'packages/gadidost_core/assets/trucks/truck pooling.png';
  }
  // Unknown label — closest large-truck art rather than the pooling icon.
  return 'packages/gadidost_core/assets/trucks/big truck.png';
}

BrokerVehicleStatus _vehicleStatusFromApi(String status) {
  switch (status.toLowerCase()) {
    case 'on_trip':
    case 'in_transit':
    case 'assigned':
      return BrokerVehicleStatus.onTrip;
    case 'maintenance':
      return BrokerVehicleStatus.maintenance;
    case 'available':
    default:
      return BrokerVehicleStatus.idle;
  }
}

BrokerDriverStatus _driverStatusFromApi(String status) {
  switch (status.trim().toLowerCase().replaceAll('-', '_')) {
    case 'on_trip':
    case 'in_transit':
    case 'assigned':
    case 'busy':
      return BrokerDriverStatus.onTrip;
    case '':
    case 'available':
    case 'idle':
    case 'active':
    case 'online':
    case 'verified':
    case 'approved':
    case 'ready':
    case 'free':
      return BrokerDriverStatus.idle;
    case 'offline':
    case 'inactive':
    case 'suspended':
    default:
      return BrokerDriverStatus.offline;
  }
}

List<dynamic> _extractItems(
  Map<String, dynamic> data,
  Map<String, dynamic> root,
) {
  for (final candidate in [
    data['requests'],
    data['jobRequests'],
    data['job_requests'],
    data['drivers'],
    data['trucks'],
    data['vehicles'],
    data['items'],
    data['results'],
    data['rows'],
    data['data'],
    root['requests'],
    root['jobRequests'],
    root['job_requests'],
    root['drivers'],
    root['trucks'],
    root['vehicles'],
    root['items'],
    root['results'],
    root['rows'],
    root['data'],
  ]) {
    if (candidate is List) {
      return candidate;
    }
    final nestedItems = _extractNestedList(candidate);
    if (nestedItems.isNotEmpty) {
      return nestedItems;
    }
  }

  if (data.isNotEmpty &&
      data.values.every(
        (value) => value is Map<String, dynamic> || value is List,
      )) {
    return const <dynamic>[];
  }

  final nested = root['data'];
  if (nested is List) {
    return nested;
  }

  return const <dynamic>[];
}

List<dynamic> _extractNestedList(Object? value) {
  if (value is! Map) {
    return const <dynamic>[];
  }

  final map = value.cast<String, dynamic>();
  for (final key in const [
    'requests',
    'jobRequests',
    'job_requests',
    'drivers',
    'items',
    'trucks',
    'vehicles',
    'results',
    'rows',
    'data',
  ]) {
    final candidate = map[key];
    if (candidate is List) {
      return candidate;
    }
  }
  return const <dynamic>[];
}

bool _hasMoreBrokerPages(
  Map<String, dynamic> response, {
  required int page,
  required int pageItemCount,
  required int accumulatedItemCount,
  required int limit,
}) {
  if (pageItemCount <= 0) {
    return false;
  }

  final totalPages = _readPaginationInt(response, const [
    'totalPages',
    'total_pages',
    'pages',
    'pageCount',
    'page_count',
  ]);
  if (totalPages != null) {
    return page < totalPages;
  }

  final totalItems = _readPaginationInt(response, const [
    'total',
    'totalItems',
    'total_items',
    'totalCount',
    'total_count',
  ]);
  if (totalItems != null && totalItems > 0) {
    return accumulatedItemCount < totalItems;
  }

  return pageItemCount >= limit;
}

int? _readPaginationInt(Map<String, dynamic> response, List<String> keys) {
  final data = _asMap(response['data']);
  final meta = _asMap(response['meta']);
  final pagination = _asMap(response['pagination']);
  final dataMeta = _asMap(data['meta']);
  final dataPagination = _asMap(data['pagination']);

  return _readInt(response, keys) ??
      _readInt(data, keys) ??
      _readInt(meta, keys) ??
      _readInt(pagination, keys) ??
      _readInt(dataMeta, keys) ??
      _readInt(dataPagination, keys);
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return <String, dynamic>{};
}

List<dynamic> _asList(Object? value) {
  if (value is List) {
    return value;
  }
  return const <dynamic>[];
}

String _readString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) {
      continue;
    }
    final text = value.toString().trim();
    if (text.isNotEmpty && text.toLowerCase() != 'null') {
      return text;
    }
  }
  return '';
}

String _readLocationString(Map<String, dynamic> json, List<String> keys) {
  const locationKeys = [
    'formattedAddress',
    'formatted_address',
    'fullAddress',
    'full_address',
    'address',
    'addressLine',
    'address_line',
    'location',
    'name',
    'label',
    'description',
    'place',
    'city',
  ];

  for (final key in keys) {
    final value = json[key];
    if (value == null) {
      continue;
    }

    if (value is Map<String, dynamic>) {
      final nested = _firstNonEmpty([
        _readString(value, locationKeys),
        [
          _readString(value, const ['name', 'label', 'place']),
          _readString(value, const [
            'address',
            'formattedAddress',
            'formatted_address',
          ]),
        ].where((part) => part.isNotEmpty).join(', '),
      ]);
      if (nested.isNotEmpty) {
        return nested;
      }
      continue;
    }

    if (value is Map) {
      final nestedMap = value.map(
        (nestedKey, nestedValue) => MapEntry(nestedKey.toString(), nestedValue),
      );
      final nested = _readLocationString(nestedMap, locationKeys);
      if (nested.isNotEmpty) {
        return nested;
      }
      continue;
    }

    final text = value.toString().trim();
    if (text.isNotEmpty && text.toLowerCase() != 'null') {
      return text;
    }
  }

  return '';
}

bool _readBool(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) continue;
    if (value is bool) return value;
    if (value is num) return value != 0;
    final normalized = value.toString().trim().toLowerCase();
    if (normalized.isEmpty || normalized == 'null') continue;
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }
  return false;
}

double? _readCoordinate(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) {
      continue;
    }

    if (value is num) {
      return value.toDouble();
    }

    final parsed = double.tryParse(value.toString().trim());
    if (parsed != null) {
      return parsed;
    }
  }
  return null;
}

double _readDouble(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) {
      continue;
    }
    if (value is num) {
      return value.toDouble();
    }
    final parsed = double.tryParse(value.toString().trim());
    if (parsed != null) {
      return parsed;
    }
  }
  return 0;
}

double? _readOptionalDouble(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) {
      continue;
    }
    if (value is num) {
      return value.toDouble();
    }
    final parsed = double.tryParse(value.toString().trim());
    if (parsed != null) {
      return parsed;
    }
  }
  return null;
}

int? _readInt(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) {
      continue;
    }
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    final parsed = int.tryParse(value.toString().trim());
    if (parsed != null) {
      return parsed;
    }
  }
  return null;
}

DateTime? _parseDateTimeObject(Object? value) {
  final text = value?.toString();
  if (text == null || text.isEmpty || text.toLowerCase() == 'null') {
    return null;
  }
  return DateTime.tryParse(text);
}

String _firstNonEmpty(List<String> values) {
  for (final value in values) {
    final text = value.trim();
    if (text.isNotEmpty) {
      return text;
    }
  }
  return '';
}

/// Display-only mapping for relative-time strings produced by
/// [_formatRelativeTime] inside the pure data layer.
String brokerRelativeTimeDisplay(AppLocalizations l10n, String value) {
  final trimmed = value.trim();
  if (trimmed == 'Just now') return l10n.brokerHomeJustNow;
  final mins = RegExp(r'^(\d+) min ago$').firstMatch(trimmed);
  if (mins != null) return l10n.brokerFlowMinsAgo(int.parse(mins.group(1)!));
  final hours = RegExp(r'^(\d+)h ago$').firstMatch(trimmed);
  if (hours != null) return l10n.brokerFlowHoursAgo(int.parse(hours.group(1)!));
  final days = RegExp(r'^(\d+)d ago$').firstMatch(trimmed);
  if (days != null) return l10n.brokerFlowDaysAgo(int.parse(days.group(1)!));
  return trimmed;
}

String _formatRelativeTime(String isoDate) {
  final parsed = DateTime.tryParse(isoDate);
  if (parsed == null) {
    return '';
  }

  final diff = DateTime.now().difference(parsed);
  if (diff.inMinutes < 1) {
    return 'Just now';
  }
  if (diff.inMinutes < 60) {
    return '${diff.inMinutes} min ago';
  }
  if (diff.inHours < 24) {
    return '${diff.inHours}h ago';
  }
  return '${diff.inDays}d ago';
}

String _readNestedName(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is Map<String, dynamic>) {
      final nested = _readString(value, const [
        'name',
        'full_name',
        'display_name',
        'title',
      ]);
      if (nested.isNotEmpty) {
        return nested;
      }
    }

    final text = value?.toString().trim();
    if (text != null && text.isNotEmpty && text.toLowerCase() != 'null') {
      return text;
    }
  }
  return '';
}

BrokerContactInfo brokerContactInfoFromPayload(
  Map<String, dynamic> json, {
  String fallbackName = 'Customer',
  String fallbackPhone = '',
}) {
  final booking = _asMap(json['booking']);
  final request = _asMap(json['request']);
  final data = _asMap(json['data']);
  final dataRequest = _asMap(data['request']);
  final dataBooking = _asMap(data['booking']);
  final source = request.isNotEmpty
      ? request
      : booking.isNotEmpty
      ? booking
      : dataRequest.isNotEmpty
      ? dataRequest
      : dataBooking.isNotEmpty
      ? dataBooking
      : data.isNotEmpty
      ? data
      : json;
  final maps = <Map<String, dynamic>>[
    json,
    source,
    request,
    booking,
    data,
    dataRequest,
    dataBooking,
  ];
  final personMaps = <Map<String, dynamic>>[];

  for (final map in maps) {
    if (map.isEmpty) {
      continue;
    }
    for (final key in const [
      'client',
      'customer',
      'user',
      'shipper',
      'consignor',
      'sender',
      'owner',
      'createdBy',
      'created_by',
      'bookedBy',
      'booked_by',
      'clientDetails',
      'client_details',
      'customerDetails',
      'customer_details',
      'customerInfo',
      'customer_info',
      'contact',
      'contactDetails',
      'contact_details',
    ]) {
      final nested = _asMap(map[key]);
      if (nested.isNotEmpty) {
        personMaps.add(nested);
      }
    }
  }

  final name = _firstNonEmpty([
    for (final map in maps) _readPayloadContactName(map),
    for (final map in personMaps) _readPersonName(map),
    fallbackName,
  ]);
  final phone = _firstNonEmpty([
    for (final map in maps) _readPersonPhone(map),
    for (final map in personMaps) _readPersonPhone(map),
    fallbackPhone,
  ]);

  return BrokerContactInfo(name: name, phone: phone);
}

String _readPersonName(Map<String, dynamic> json) {
  final direct = _readString(json, const [
    'clientName',
    'client_name',
    'customerName',
    'customer_name',
    'shipperName',
    'shipper_name',
    'consignorName',
    'consignor_name',
    'senderName',
    'sender_name',
    'contactName',
    'contact_name',
    'name',
    'fullName',
    'full_name',
    'displayName',
    'display_name',
    'businessName',
    'business_name',
    'companyName',
    'company_name',
  ]);
  if (direct.isNotEmpty) {
    return direct;
  }

  return [
    _readString(json, const ['firstName', 'first_name']),
    _readString(json, const ['middleName', 'middle_name']),
    _readString(json, const ['lastName', 'last_name']),
  ].where((part) => part.isNotEmpty).join(' ').trim();
}

String _readPayloadContactName(Map<String, dynamic> json) {
  return _readString(json, const [
    'clientName',
    'client_name',
    'customerName',
    'customer_name',
    'shipperName',
    'shipper_name',
    'consignorName',
    'consignor_name',
    'senderName',
    'sender_name',
    'contactName',
    'contact_name',
  ]);
}

String _readPersonPhone(Map<String, dynamic> json) {
  return _readString(json, const [
    'clientPhone',
    'client_phone',
    'customerPhone',
    'customer_phone',
    'phone',
    'mobile',
    'phoneNumber',
    'phone_number',
    'mobileNumber',
    'mobile_number',
    'contactNumber',
    'contact_number',
    'contactPhone',
    'contact_phone',
    'whatsapp',
    'whatsappNumber',
    'whatsapp_number',
  ]);
}

class BrokerDriver {
  const BrokerDriver({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.licenseNo,
    required this.licenseExpiry,
    required this.aadhaar,
    required this.avatar,
    required this.vehicleType,
    required this.status,
    required this.currentLocation,
    this.currentLatitude,
    this.currentLongitude,
    required this.assignedVehicle,
    required this.onTripSince,
    required this.currentBookingRef,
    required this.activeTripId,
    required this.tripStatus,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String licenseNo;
  final String licenseExpiry;
  final String aadhaar;
  final String avatar;
  final String vehicleType;
  final BrokerDriverStatus status;
  final String currentLocation;
  final double? currentLatitude;
  final double? currentLongitude;
  final String assignedVehicle;
  final String onTripSince;
  final String currentBookingRef;
  final String activeTripId;
  final String tripStatus;

  bool get hasLiveCoordinates =>
      currentLatitude != null && currentLongitude != null;

  bool get hasActiveTrip => activeTripId.isNotEmpty;

  bool get hasCompletedTrip {
    final normalized = tripStatus.trim().toLowerCase();
    return const {
      'completed',
      'delivered',
      'closed',
      'settled',
    }.contains(normalized);
  }
}

class _BrokerDriverPage {
  const _BrokerDriverPage({required this.drivers});

  factory _BrokerDriverPage.fromJson(Map<String, dynamic> json) {
    final data = _asMap(json['data']);
    final items = _extractItems(data, json);
    return _BrokerDriverPage(
      drivers: items
          .whereType<Map<String, dynamic>>()
          .map(_brokerDriverFromJson)
          .where((driver) => driver.id.isNotEmpty)
          .toList(),
    );
  }

  final List<BrokerDriver> drivers;
}

BrokerDriver _brokerDriverFromJson(Map<String, dynamic> json) {
  final user = _asMap(json['user']);
  final truck = _asMap(json['truck']);
  final name = _readString(json, const ['name', 'full_name', 'display_name']);
  final userName = _readString(user, const [
    'name',
    'full_name',
    'display_name',
  ]);
  final email = _readString(json, const ['email', 'email_address']);
  final userEmail = _readString(user, const ['email', 'email_address']);
  final phone = _readString(json, const ['phone', 'mobile', 'contact_number']);
  final userPhone = _readString(user, const [
    'phone',
    'mobile',
    'contact_number',
  ]);
  final licenseNo = _readString(json, const [
    'license_no',
    'license_number',
    'driver_license_no',
  ]);
  final licenseExpiry = _readString(json, const [
    'license_expiry',
    'licenseExpiry',
  ]);
  final aadhaar = _readString(json, const ['aadhaar', 'aadhar']);
  final avatar = _readString(json, const ['avatar', 'profile_image']);
  final vehicleType = _readString(json, const [
    'vehicle_type',
    'truck_type',
    'assigned_vehicle_type',
  ]);
  final assignedVehicle = _readString(json, const [
    'assigned_vehicle',
    'truck_number',
    'truck_registration',
  ]);
  final truckPlate = _readString(truck, const [
    'registration',
    'plate_number',
    'plate',
    'registration_number',
  ]);
  final currentLocation = _readString(json, const [
    'current_location',
    'location',
    'last_location',
  ]);
  final currentLatitude = _readCoordinate(json, const [
    'current_lat',
    'latitude',
    'lat',
    'location_lat',
  ]);
  final currentLongitude = _readCoordinate(json, const [
    'current_lng',
    'current_lon',
    'longitude',
    'lng',
    'lon',
    'location_lng',
    'location_lon',
  ]);
  final onTripSince = _readString(json, const ['on_trip_since', 'trip_since']);
  final currentBookingRef = _readString(json, const [
    'current_booking_ref',
    'booking_ref',
  ]);
  final activeTripId = _readString(json, const [
    'active_trip_id',
    'current_trip_id',
    'trip_id',
    'activeTripId',
    'tripId',
  ]);
  final tripStatus = _readString(json, const [
    'trip_status',
    'current_trip_status',
    'delivery_status',
    'shipment_status',
    'booking_status',
  ]);
  final status = _driverStatusFromApi(
    _firstNonEmpty([
      _readString(json, const [
        'status',
        'availability_status',
        'availabilityStatus',
        'driver_status',
        'driverStatus',
      ]),
      _readString(user, const [
        'status',
        'availability_status',
        'availabilityStatus',
      ]),
    ]),
  );

  return BrokerDriver(
    id: _readString(json, const ['id', 'driver_id', 'user_id', 'uuid']),
    name: name.isNotEmpty ? name : userName,
    email: email.isNotEmpty ? email : userEmail,
    phone: phone.isNotEmpty ? phone : userPhone,
    licenseNo: licenseNo,
    licenseExpiry: licenseExpiry,
    aadhaar: aadhaar,
    avatar: avatar,
    vehicleType: vehicleType,
    status: status,
    currentLocation: currentLocation,
    currentLatitude: currentLatitude,
    currentLongitude: currentLongitude,
    assignedVehicle: assignedVehicle.isNotEmpty ? assignedVehicle : truckPlate,
    onTripSince: onTripSince,
    currentBookingRef: currentBookingRef,
    activeTripId: activeTripId,
    tripStatus: tripStatus,
  );
}

TrackingDemoShipment bookingRequestToShipment(
  BookingRequest request, {
  String status = 'Accepted',
  String? assignedDriverName,
  String? assignedTruckName,
}) {
  return TrackingDemoShipment(
    packageName: request.productName,
    trackingId: 'TRK-${request.id.toUpperCase()}',
    fromLocation: request.from,
    toLocation: request.to,
    status: status,
    customerName: request.clientName,
    weight: request.weight,
    isExpress: request.isExpress,
    assignedDriverName: assignedDriverName,
    assignedTruckName: assignedTruckName,
    timeline: [
      const TrackingTimelineStep(
        title: 'Request received',
        subtitle: 'Broker inbox',
        completed: true,
      ),
      TrackingTimelineStep(
        title: 'Broker $status',
        subtitle: 'Assignment pending',
        completed: true,
      ),
      TrackingTimelineStep(
        title: 'In transit',
        subtitle: 'Vehicle assignment pending',
        completed: false,
      ),
      TrackingTimelineStep(
        title: 'Delivered',
        subtitle: 'Awaiting pickup',
        completed: false,
      ),
    ],
  );
}

TrackingDemoShipment brokerRequestToShipment(BookingRequest request) {
  final status = _normalizeRequestStatus(request.status);
  final shipmentStatus = switch (status) {
    'completed' => 'Completed',
    'assigned' => 'Assigned',
    'confirmed' => 'Accepted',
    'accepted' => 'Accepted',
    _
        when status == 'cancelled' ||
            status == 'declined' ||
            status == 'rejected' ||
            status == 'expired' =>
      'Cancelled',
    _ => request.status.isEmpty ? 'Pending' : request.status,
  };

  return bookingRequestToShipment(request, status: shipmentStatus);
}

TrackingDemoShipment brokerDriverRequestToShipment(
  BrokerDriverRequest request,
) {
  final status = request.status.trim().toLowerCase();
  final shipmentStatus = switch (status) {
    'accepted' => 'Accepted',
    'countered' => 'Fare changed',
    'declined' || 'rejected' => 'Rejected',
    _ when request.driverTimedOut => 'Driver timed out',
    _ => request.status.isEmpty ? 'Pending' : request.status,
  };

  return TrackingDemoShipment(
    packageName: request.bookingNumber.isNotEmpty
        ? request.bookingNumber
        : 'Timed-out negotiation',
    trackingId: request.bookingNumber.isNotEmpty
        ? request.bookingNumber
        : request.bookingId,
    fromLocation: request.pickup.isNotEmpty
        ? request.pickup
        : 'Pickup location not provided',
    toLocation: request.drop.isNotEmpty
        ? request.drop
        : 'Drop-off location not provided',
    status: shipmentStatus,
    customerName: request.clientName.isNotEmpty ? request.clientName : 'Client',
    weight: request.weight.isNotEmpty ? request.weight : 'N/A',
    amount: request.amount,
    paymentStatus: request.driverTimedOut ? 'pending' : 'confirmed',
    bookingId: request.bookingId,
    bookingStatus: status,
    stops: tripRouteStopsFromSource(request.raw),
    isExpress: request.isExpress,
    assignedDriverName: request.driverName.isNotEmpty
        ? request.driverName
        : request.brokerName,
    assignedTruckName: request.truckReg.isNotEmpty
        ? '${request.truckType} • ${request.truckReg}'
        : request.truckType,
    timeline: [
      TrackingTimelineStep(
        title: 'Driver request sent',
        subtitle: request.pickup.isNotEmpty
            ? request.pickup
            : 'Pickup location not provided',
        completed: true,
      ),
      TrackingTimelineStep(
        title: request.driverTimedOut ? 'Driver timed out' : 'Driver response',
        subtitle: request.driverTimedOut
            ? 'Broker handoff is active'
            : (request.status.isNotEmpty ? request.status : 'Waiting'),
        completed: true,
      ),
      TrackingTimelineStep(
        title: 'Broker negotiation',
        subtitle: request.drop.isNotEmpty
            ? request.drop
            : 'Drop-off location not provided',
        completed: status == 'accepted',
      ),
      TrackingTimelineStep(
        title: 'Assigned',
        subtitle: status == 'accepted'
            ? 'Truck assignment confirmed'
            : 'Awaiting broker action',
        completed: status == 'accepted',
      ),
    ],
  );
}

bool isPendingBookingRequest(BookingRequest request) {
  final status = _normalizeRequestStatus(request.status);
  const pendingStatuses = {
    'pending',
    'requested',
    'new',
    'open',
    'open_request',
    'review',
    'review_request',
    'awaiting',
    'awaiting_action',
    'waiting',
    'accepted',
    'awaiting_confirmation',
    'countered',
  };

  return pendingStatuses.contains(status);
}

bool isBrokerJobRequestAttentionCount(BookingRequest request) {
  final status = _normalizeRequestStatus(request.status);
  return status == 'requested' || status == 'pending' || status == 'accepted';
}

bool isCompletedBookingRequest(BookingRequest request) {
  return _normalizeRequestStatus(request.status) == 'completed';
}

bool isCancelledBookingRequest(BookingRequest request) {
  final status = _normalizeRequestStatus(request.status);
  return status == 'cancelled' ||
      status == 'canceled' ||
      status == 'declined' ||
      status == 'rejected' ||
      status == 'expired';
}

bool isAcceptedBookingRequest(BookingRequest request) {
  final status = _normalizeRequestStatus(request.status);
  return status == 'accepted' || status == 'confirmed' || status == 'assigned';
}

bool isDeclinedBookingRequest(BookingRequest request) {
  final status = _normalizeRequestStatus(request.status);
  return status == 'declined' ||
      status == 'rejected' ||
      status == 'expired' ||
      status == 'cancelled' ||
      status == 'canceled';
}

bool isActiveBrokerDriverRequest(BrokerDriverRequest request) {
  final status = _normalizeRequestStatus(request.status);
  return request.driverTimedOut &&
      (status == 'requested' ||
          status == 'pending' ||
          status == 'countered' ||
          status == 'awaiting_confirmation');
}

String _normalizeRequestStatus(String status) {
  return status.trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');
}

bool _isCancelledRequestStatus(String status) {
  final normalized = _normalizeRequestStatus(status);
  return normalized == 'cancelled' || normalized == 'canceled';
}

class BrokerHeader extends StatelessWidget {
  BrokerHeader({
    super.key,
    required this.highlighted,
    required this.title,
    this.subtitle,
    required this.pendingRequestsCount,
    required this.onAvatarTap,
    this.onNotificationsTap,
    this.onChatTap,
    this.chatUnreadCount = 0,
  });

  final bool highlighted;
  final String title;
  final String? subtitle;
  final int pendingRequestsCount;
  final VoidCallback onAvatarTap;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onChatTap;
  final int chatUnreadCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final backgroundColor = highlighted
        ? AppColors.surface
        : Colors.transparent;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 12,
        16,
        12,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: highlighted
            ? const BorderRadius.only(
                bottomLeft: Radius.circular(AppRadius.card),
                bottomRight: Radius.circular(AppRadius.card),
              )
            : BorderRadius.zero,
        boxShadow: highlighted ? AppShadows.card : const [],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _HeaderIconButton(
            icon: AppIcons.chat_bubble_outline_rounded,
            hasBadge: chatUnreadCount > 0,
            badgeColor: AppColors.brand,
            size: 30,
            badgeOffset: const Offset(5, 2),
            onTap: onChatTap ?? () {},
          ),
          const SizedBox(width: 8),
          _HeaderIconButton(
            icon: AppIcons.notifications_none_rounded,
            hasBadge: pendingRequestsCount > 0,
            badgeColor: AppColors.brand,
            size: 30,
            badgeOffset: const Offset(5, 2),
            onTap: onNotificationsTap ?? () {},
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: onAvatarTap,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.line, width: 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.asset('packages/gadidost_core/assets/user.png', fit: BoxFit.cover),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.hasBadge,
    required this.badgeColor,
    required this.size,
    required this.badgeOffset,
    required this.onTap,
  });

  final IconData icon;
  final bool hasBadge;
  final Color badgeColor;
  final double size;
  final Offset badgeOffset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: AppColors.fillSubtle,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.textSecondary, size: 16),
          ),
          if (hasBadge)
            Positioned(
              right: badgeOffset.dx,
              top: badgeOffset.dy,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: badgeColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: badgeColor.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class BrokerBottomBar extends StatelessWidget {
  BrokerBottomBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.pendingRequestsCount,
    this.activeJobsCount = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int pendingRequestsCount;
  final int activeJobsCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final items = <_BrokerNavItem>[
      _BrokerNavItem(
        icon: AppIcons.inbox_rounded,
        label: l10n.navNewBooking,
        showDot: pendingRequestsCount > 0,
      ),
      _BrokerNavItem(
        icon: AppIcons.assignment_turned_in_rounded,
        label: l10n.navActive,
        showDot: activeJobsCount > 0,
      ),
      _BrokerNavItem(
        icon: AppIcons.local_shipping_rounded,
        label: l10n.navVehicles,
      ),
      _BrokerNavItem(icon: AppIcons.gps_fixed_rounded, label: l10n.navTracking),
      _BrokerNavItem(icon: AppIcons.history_rounded, label: l10n.navHistory),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(
                  color: AppColors.surface.withValues(alpha: 0.72),
                  width: 1.2,
                ),
                boxShadow: AppShadows.float,
              ),
              child: SizedBox(
                height: 58,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final itemWidth = constraints.maxWidth / items.length;
                    const indicatorSize = 50.0;
                    final left =
                        (itemWidth * currentIndex) +
                        ((itemWidth - indicatorSize) / 2);

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 360),
                          curve: Curves.easeOutCubic,
                          left: left,
                          top: 4,
                          width: indicatorSize,
                          height: indicatorSize,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.brand,
                              shape: BoxShape.circle,
                              boxShadow: AppShadows.brandGlow,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var index = 0; index < items.length; index++)
                              Expanded(
                                child: _BrokerBottomBarItem(
                                  item: items[index],
                                  selected: currentIndex == index,
                                  onTap: () => onTap(index),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrokerNavItem {
  const _BrokerNavItem({
    required this.icon,
    required this.label,
    this.showDot = false,
  });

  final IconData icon;
  final String label;
  final bool showDot;
}

class _BrokerBottomBarItem extends StatelessWidget {
  const _BrokerBottomBarItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _BrokerNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final iconColor = selected ? Colors.white : const Color(0xFF64748B);

    return Tooltip(
      message: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onTap,
        child: Center(
          child: SizedBox(
            width: 50,
            height: 50,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                AnimatedScale(
                  scale: selected ? 1.14 : 1,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  child: Icon(item.icon, color: iconColor, size: 22),
                ),
                if (item.showDot)
                  Positioned(
                    right: 7,
                    top: 7,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: AppColors.brand,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.2),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.brand.withValues(alpha: 0.32),
                            blurRadius: 7,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  StatusPill({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: textColor),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class BrokerRequestCard extends StatelessWidget {
  BrokerRequestCard({super.key, required this.request, required this.onTap});

  final BookingRequest request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final status = _normalizeRequestStatus(request.status);
    final statusVisual = _bookingRequestStatusVisual(status, l10n);
    final pickupText = _bookingRequestLocationText(
      request.from,
      l10n.brokerHomePickupUnavailable,
    );
    final dropText = _bookingRequestLocationText(
      request.to,
      l10n.brokerFlowDropOffUnavailable,
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.brokerFlowLoadID(request.id.toUpperCase()),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          letterSpacing: 0.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        request.productName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: statusVisual.backgroundColor,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusVisual.label,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: statusVisual.textColor,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.brandTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    request.value,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.brandInk,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                SizedBox(width: 28, child: _RouteLine()),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LoadPoint(
                        label: AppLocalizations.of(context)!.brokerFlowPickup,
                        icon: AppIcons.location_on_rounded,
                        iconColor: AppColors.brandBright,
                        place: pickupText,
                        timeText: request.requestedAt,
                      ),
                      const SizedBox(height: 14),
                      _LoadPoint(
                        label: AppLocalizations.of(context)!.brokerFlowDropOff,
                        icon: AppIcons.near_me_rounded,
                        iconColor: AppColors.dangerIcon,
                        place: dropText,
                        timeText: '',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.brandFill,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    AppIcons.inventory_2_rounded,
                    size: 18,
                    color: Color(0xFF667085),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${request.weight} • ${request.vehicleType}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (isPendingBookingRequest(request))
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brand,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.brokerFlowReviewRequest,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: statusVisual.backgroundColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusVisual.borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    Icon(
                      statusVisual.icon,
                      size: 16,
                      color: statusVisual.textColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        statusVisual.description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: statusVisual.textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RouteLine extends StatelessWidget {
  _RouteLine();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: AppColors.brand.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Container(
              width: 4,
              height: 4,
              decoration: const BoxDecoration(
                color: AppColors.brand,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
        Container(
          width: 2,
          height: 54,
          margin: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.textTertiary.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: AppColors.brand.withValues(alpha: 0.20),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Container(
              width: 4,
              height: 4,
              decoration: const BoxDecoration(
                color: AppColors.brand,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LoadPoint extends StatelessWidget {
  const _LoadPoint({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.place,
    required this.timeText,
  });

  final String label;
  final IconData icon;
  final Color iconColor;
  final String place;
  final String timeText;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                place,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (timeText.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  timeText,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _BookingRequestStatusVisual {
  const _BookingRequestStatusVisual({
    required this.label,
    required this.description,
    required this.backgroundColor,
    required this.borderColor,
    required this.textColor,
    required this.icon,
  });

  final String label;
  final String description;
  final Color backgroundColor;
  final Color borderColor;
  final Color textColor;
  final IconData icon;
}

_BookingRequestStatusVisual _bookingRequestStatusVisual(
  String status,
  AppLocalizations l10n,
) {
  switch (status) {
    case 'accepted':
    case 'confirmed':
    case 'assigned':
      return _BookingRequestStatusVisual(
        label: l10n.brokerStatusAccepted,
        description: l10n.brokerStatusAcceptedBookingConfirmed,
        backgroundColor: Color(0xFFEAF8EF),
        borderColor: Color(0xFFB7E4C7),
        textColor: Color(0xFF136F3E),
        icon: AppIcons.check_circle_rounded,
      );
    case 'countered':
      return _BookingRequestStatusVisual(
        label: l10n.brokerStatusFareChanged,
        description: l10n.brokerStatusFareChangedWaiting,
        backgroundColor: Color(0xFFFEF3C7),
        borderColor: Color(0xFFFCD34D),
        textColor: Color(0xFFB45309),
        icon: AppIcons.payments_rounded,
      );
    case 'awaiting_confirmation':
      return _BookingRequestStatusVisual(
        label: l10n.brokerStatusAwaitingConfirmation,
        description: l10n.brokerStatusWaitingOtherSideConfirm,
        backgroundColor: Color(0xFFEAF4FB),
        borderColor: Color(0xFFC7DAFF),
        textColor: AppColors.accentBlue,
        icon: AppIcons.hourglass_top_rounded,
      );
    case 'declined':
    case 'rejected':
    case 'expired':
      return _BookingRequestStatusVisual(
        label: l10n.brokerStatusDeclined,
        description: l10n.brokerStatusDeclinedUnavailable,
        backgroundColor: Color(0xFFFDECEC),
        borderColor: Color(0xFFF7B4B4),
        textColor: Color(0xFFB42318),
        icon: AppIcons.cancel_rounded,
      );
    default:
      return _BookingRequestStatusVisual(
        label: l10n.brokerStatusPending,
        description: l10n.brokerStatusReviewRequest,
        backgroundColor: Color(0xFFEAF8EF),
        borderColor: Color(0xFFB7E4C7),
        textColor: Color(0xFF136F3E),
        icon: AppIcons.inbox_rounded,
      );
  }
}

String _bookingRequestLocationText(String value, String fallback) {
  final text = value.trim();
  if (text.isEmpty) {
    return fallback;
  }

  final normalized = text.toLowerCase();
  if (normalized.contains('not provided') ||
      normalized == 'pickup' ||
      normalized == 'drop' ||
      normalized == 'drop-off') {
    return fallback;
  }

  return text;
}

class VehicleCard extends StatelessWidget {
  const VehicleCard({super.key, required this.vehicle, required this.onTap});

  final BrokerVehicle vehicle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final meta = _vehicleCardMeta(vehicle.status, l10n);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: meta.iconBackground,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Image.asset(vehicle.assetPath, fit: BoxFit.contain),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                vehicle.plateNumber,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      fontSize: 16,
                                      height: 1.05,
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w900,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            _VehicleStatusBadge(
                              label: vehicleStatusLabel(vehicle.status, l10n),
                              backgroundColor: meta.badgeBackground,
                              textColor: meta.badgeText,
                            ),
                            const SizedBox(width: 6),
                            const Icon(
                              AppIcons.chevron_right_rounded,
                              size: 22,
                              color: Color(0xFF98A2B3),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                vehicle.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      fontSize: 12,
                                      color: const Color(0xFF667085),
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            if (TruckBodyType.normalize(
                              vehicle.bodyType,
                            ).isNotEmpty) ...[
                              const SizedBox(width: 6),
                              TruckBodyTypeTag(bodyType: vehicle.bodyType),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              AppIcons.person_outline_rounded,
                              size: 15,
                              color: Color(0xFF667085),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                vehicle.assignedDriverName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      fontSize: 12,
                                      color: const Color(0xFF667085),
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(height: 1, color: AppColors.line),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _VehicleStatBlock(
                    label: AppLocalizations.of(context)!.brokerFlowCapacity,
                    value: vehicle.capacity,
                    icon: AppIcons.shopping_bag_outlined,
                  ),
                ),
                const SizedBox(width: 12),
                Container(width: 1, height: 28, color: AppColors.line),
                const SizedBox(width: 12),
                Expanded(
                  child: _VehicleStatBlock(
                    label: AppLocalizations.of(context)!.brokerFlowLocation,
                    value: meta.secondaryValue,
                    icon: AppIcons.location_on_outlined,
                    valueColor: meta.secondaryValueColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleStatusBadge extends StatelessWidget {
  const _VehicleStatusBadge({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      constraints: const BoxConstraints(minWidth: 56),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: textColor,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _VehicleStatBlock extends StatelessWidget {
  const _VehicleStatBlock({
    required this.label,
    required this.value,
    required this.icon,
    this.valueColor = AppColors.textPrimary,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textTertiary,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: valueColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VehicleCardMeta {
  const _VehicleCardMeta({
    required this.iconBackground,
    required this.badgeBackground,
    required this.badgeText,
    required this.secondaryLabel,
    required this.secondaryValue,
    required this.secondaryValueColor,
  });

  final Color iconBackground;
  final Color badgeBackground;
  final Color badgeText;
  final String secondaryLabel;
  final String secondaryValue;
  final Color secondaryValueColor;
}

_VehicleCardMeta _vehicleCardMeta(
  BrokerVehicleStatus status,
  AppLocalizations l10n,
) {
  switch (status) {
    case BrokerVehicleStatus.idle:
      return _VehicleCardMeta(
        iconBackground: AppColors.brandFill,
        badgeBackground: AppColors.brandFill,
        badgeText: AppColors.brand,
        secondaryLabel: l10n.brokerFlowLocation,
        secondaryValue: 'Main Hub A',
        secondaryValueColor: AppColors.textPrimary,
      );
    case BrokerVehicleStatus.onTrip:
      return _VehicleCardMeta(
        iconBackground: AppColors.brandFill,
        badgeBackground: const Color(0xFFFFF0DB),
        badgeText: const Color(0xFFB45309),
        secondaryLabel: l10n.brokerFlowVehicleHeadingTo,
        secondaryValue: 'In transit',
        secondaryValueColor: AppColors.textPrimary,
      );
    case BrokerVehicleStatus.maintenance:
      return _VehicleCardMeta(
        iconBackground: const Color(0xFFFFF1F1),
        badgeBackground: const Color(0xFFFDECEC),
        badgeText: const Color(0xFFD92D20),
        secondaryLabel: l10n.brokerFlowVehicleLastKnown,
        secondaryValue: 'Service Bay',
        secondaryValueColor: const Color(0xFFD92D20),
      );
  }
}

class DriverListTile extends StatelessWidget {
  const DriverListTile({
    super.key,
    required this.driver,
    this.onEdit,
    required this.onRemove,
    this.onTap,
  });

  final BrokerDriver driver;
  final VoidCallback? onEdit;
  final VoidCallback onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final meta = _driverCardMeta(driver, l10n);
    final visuals = _driverCardVisuals(driver);
    final canCall = driver.phone.trim().isNotEmpty;

    return InkWell(
      onTap: onTap,
      onLongPress: onRemove,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: visuals.backgroundColor,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: visuals.borderColor),
          boxShadow: AppShadows.card,
        ),
        child: Opacity(
          opacity: visuals.opacity,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 560;

              final leftColumn = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DriverAvatar(
                    initials: _initials(driver.name),
                    backgroundColor: visuals.avatarBackgroundColor,
                    textColor: visuals.avatarTextColor,
                    statusColor: visuals.statusDotColor,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                driver.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontSize: 15,
                                      color: const Color(0xFF101828),
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _DriverCardMetaChip(
                              label: driverStatusLabel(driver.status, l10n),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.brokerFlowID(driver.id.toUpperCase()),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              meta.statusIcon,
                              size: 16,
                              color: visuals.statusTextColor,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                meta.statusLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      fontSize: 12,
                                      color: visuals.statusTextColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              AppIcons.local_shipping_rounded,
                              size: 16,
                              color: AppColors.brand,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                driver.assignedVehicle.isEmpty
                                    ? l10n.brokerFlowNoVehicleAssigned
                                    : driver.assignedVehicle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final footer = Row(
                children: [
                  if (onEdit != null) ...[
                    Expanded(
                      child: _DriverFooterButton(
                        icon: AppIcons.edit_rounded,
                        label: AppLocalizations.of(context)!.brokerFlowEdit,
                        iconColor: AppColors.brand,
                        onTap: onEdit,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: _DriverFooterButton(
                      icon: AppIcons.call_rounded,
                      label: AppLocalizations.of(context)!.brokerFlowCall,
                      iconColor: AppColors.brand,
                      onTap: canCall
                          ? () async {
                              final uri = Uri.parse('tel:${driver.phone}');
                              await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DriverFooterButton(
                      icon: AppIcons.delete_outline_rounded,
                      label: AppLocalizations.of(context)!.brokerFlowRemove,
                      iconColor: AppColors.dangerIcon,
                      onTap: onRemove,
                    ),
                  ),
                ],
              );

              if (isWide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    leftColumn,
                    const SizedBox(height: 14),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.line,
                    ),
                    const SizedBox(height: 6),
                    footer,
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  leftColumn,
                  const SizedBox(height: 14),
                  const Divider(height: 1, thickness: 1, color: AppColors.line),
                  const SizedBox(height: 6),
                  footer,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DriverAvatar extends StatelessWidget {
  const _DriverAvatar({
    required this.initials,
    required this.backgroundColor,
    required this.textColor,
    required this.statusColor,
  });

  final String initials;
  final Color backgroundColor;
  final Color textColor;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      width: 52,
      height: 52,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              color: backgroundColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 13,
                color: textColor,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverCardMetaChip extends StatelessWidget {
  const _DriverCardMetaChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: 10,
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _DriverFooterButton extends StatelessWidget {
  const _DriverFooterButton({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DriverCardVisuals {
  const _DriverCardVisuals({
    required this.backgroundColor,
    required this.borderColor,
    required this.avatarBackgroundColor,
    required this.avatarTextColor,
    required this.statusDotColor,
    required this.statusTextColor,
    required this.ctaBackgroundColor,
    required this.ctaForegroundColor,
    required this.opacity,
  });

  final Color backgroundColor;
  final Color borderColor;
  final Color avatarBackgroundColor;
  final Color avatarTextColor;
  final Color statusDotColor;
  final Color statusTextColor;
  final Color ctaBackgroundColor;
  final Color ctaForegroundColor;
  final double opacity;
}

_DriverCardVisuals _driverCardVisuals(BrokerDriver driver) {
  if (driver.hasCompletedTrip) {
    return const _DriverCardVisuals(
      backgroundColor: Color(0xFFF0FBF4),
      borderColor: Color(0xFFB7E4C7),
      avatarBackgroundColor: Color(0xFFD9F6E3),
      avatarTextColor: Color(0xFF136F3E),
      statusDotColor: Color(0xFF22C55E),
      statusTextColor: Color(0xFF136F3E),
      ctaBackgroundColor: Color(0xFF15803D),
      ctaForegroundColor: Colors.white,
      opacity: 1,
    );
  }

  switch (driver.status) {
    case BrokerDriverStatus.onTrip:
      return const _DriverCardVisuals(
        backgroundColor: Color(0xFFF0FBF4),
        borderColor: Color(0xFFB7E4C7),
        avatarBackgroundColor: Color(0xFFD9F6E3),
        avatarTextColor: Color(0xFF136F3E),
        statusDotColor: Color(0xFF22C55E),
        statusTextColor: Color(0xFF136F3E),
        ctaBackgroundColor: Color(0xFF15803D),
        ctaForegroundColor: Colors.white,
        opacity: 1,
      );
    case BrokerDriverStatus.idle:
      return const _DriverCardVisuals(
        backgroundColor: Colors.white,
        borderColor: AppColors.line,
        avatarBackgroundColor: Color(0xFFD9F6E3),
        avatarTextColor: Color(0xFF136F3E),
        statusDotColor: Color(0xFF22C55E),
        statusTextColor: Color(0xFF136F3E),
        ctaBackgroundColor: Color(0xFF136F3E),
        ctaForegroundColor: Colors.white,
        opacity: 1,
      );
    case BrokerDriverStatus.offline:
      return const _DriverCardVisuals(
        backgroundColor: Color(0xFFF9FAFB),
        borderColor: AppColors.line,
        avatarBackgroundColor: Color(0xFFF2F4F7),
        avatarTextColor: Color(0xFF667085),
        statusDotColor: Color(0xFF9CA3AF),
        statusTextColor: Color(0xFF667085),
        ctaBackgroundColor: Color(0xFF667085),
        ctaForegroundColor: Colors.white,
        opacity: 0.8,
      );
  }
}

class _DriverCardMeta {
  const _DriverCardMeta({
    required this.statusLine,
    required this.lastSeen,
    required this.ctaLabel,
    required this.ctaIcon,
    required this.statusIcon,
  });

  final String statusLine;
  final String lastSeen;
  final String ctaLabel;
  final IconData ctaIcon;
  final IconData statusIcon;
}

_DriverCardMeta _driverCardMeta(BrokerDriver driver, AppLocalizations l10n) {
  if (driver.hasCompletedTrip) {
    return _DriverCardMeta(
      statusLine: driver.tripStatus.isNotEmpty
          ? l10n.brokerFlowTripWithStatus(_prettyTripStatus(driver.tripStatus))
          : l10n.tripCompleted,
      lastSeen: driver.onTripSince.isEmpty
          ? l10n.brokerFlowRecentlyCompleted
          : l10n.brokerFlowSinceAgo(driver.onTripSince),
      ctaLabel: l10n.settlements,
      ctaIcon: AppIcons.payments_rounded,
      statusIcon: AppIcons.verified_rounded,
    );
  }

  switch (driver.status) {
    case BrokerDriverStatus.onTrip:
      return _DriverCardMeta(
        statusLine: driver.tripStatus.isNotEmpty
            ? l10n.brokerFlowTripWithStatus(
                _prettyTripStatus(driver.tripStatus),
              )
            : driver.currentBookingRef.isEmpty
            ? l10n.brokerFlowActiveOnTrip
            : l10n.brokerFlowActiveOnBooking(driver.currentBookingRef),
        lastSeen: driver.onTripSince.isEmpty
            ? l10n.brokerHomeJustNow
            : l10n.brokerFlowSinceAgo(driver.onTripSince),
        ctaLabel: l10n.brokerFlowCtaViewMap,
        ctaIcon: AppIcons.map_outlined,
        statusIcon: AppIcons.check_circle,
      );
    case BrokerDriverStatus.idle:
      return _DriverCardMeta(
        statusLine: l10n.brokerFlowIdleAwaitingAssignment,
        lastSeen: '14 mins ago',
        ctaLabel: '',
        ctaIcon: AppIcons.add_task_rounded,
        statusIcon: AppIcons.schedule,
      );
    case BrokerDriverStatus.offline:
      return _DriverCardMeta(
        statusLine: l10n.addDriverOffline,
        lastSeen: l10n.brokerFlowLastSeenUnavailable,
        ctaLabel: l10n.brokerFlowCtaViewDetails,
        ctaIcon: AppIcons.info_outline_rounded,
        statusIcon: AppIcons.do_not_disturb_on_outlined,
      );
  }
}

String _prettyTripStatus(String value) {
  final normalized = value.trim().replaceAll(RegExp(r'[_-]+'), ' ');
  if (normalized.isEmpty) return 'active';
  return normalized
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1))
      .join(' ');
}

class BrokerProfileActionCard extends StatelessWidget {
  BrokerProfileActionCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    required this.backgroundColor,
    required this.iconColor,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 86,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 28, color: iconColor),
            const SizedBox(height: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF101828),
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 8,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class BrokerMenuTile extends StatelessWidget {
  BrokerMenuTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    required this.onTap,
    this.titleColor = AppColors.textPrimary,
    this.iconColor = AppColors.textPrimary,
    this.completed = false,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final Color titleColor;
  final Color iconColor;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.line),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: AppColors.brandFill,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: completed ? const Color(0xFF2FA56E) : iconColor,
                size: 17,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: completed ? const Color(0xFF1F7A52) : titleColor,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 8,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (completed) ...[
              const Icon(
                AppIcons.check_circle_rounded,
                color: Color(0xFF2FA56E),
                size: 18,
              ),
              const SizedBox(width: 8),
            ],
            const Icon(
              AppIcons.chevron_right_rounded,
              color: Color(0xFF98A2B3),
            ),
          ],
        ),
      ),
    );
  }
}

class SheetContainer extends StatelessWidget {
  const SheetContainer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: child,
    );
  }
}

class OptionTile extends StatelessWidget {
  const OptionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final selectedColor = AppColors.brand;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? selectedColor.withValues(alpha: 0.08)
              : AppColors.fillSubtle,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? selectedColor.withValues(alpha: 0.28)
                : AppColors.line,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: selected
                    ? selectedColor.withValues(alpha: 0.12)
                    : Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                color: selected ? selectedColor : AppColors.textTertiary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF101828),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFF667085),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VehicleSelectionTile extends StatelessWidget {
  const VehicleSelectionTile({
    super.key,
    required this.vehicle,
    required this.selected,
    required this.onTap,
  });

  final VehicleOption vehicle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final accent = selected ? AppColors.brand : AppColors.textTertiary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.brandFill : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.brand : AppColors.line,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: AppColors.brandFill,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.all(5),
                  child: Image.asset(vehicle.assetPath, fit: BoxFit.contain),
                ),
                const Spacer(),
                Icon(
                  selected
                      ? AppIcons.radio_button_checked_rounded
                      : AppIcons.radio_button_off_rounded,
                  color: accent,
                  size: 26,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              vehicle.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(AppIcons.scale_outlined, color: accent, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    vehicle.capacity,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Color vehicleStatusBackground(BrokerVehicleStatus status) {
  switch (status) {
    case BrokerVehicleStatus.idle:
      return const Color(0xFFF5F7FB);
    case BrokerVehicleStatus.onTrip:
      return const Color(0xFFE0F4E8);
    case BrokerVehicleStatus.maintenance:
      return const Color(0xFFFFF3D9);
  }
}

Color vehicleStatusColor(BrokerVehicleStatus status) {
  switch (status) {
    case BrokerVehicleStatus.idle:
      return const Color(0xFF667085);
    case BrokerVehicleStatus.onTrip:
      return const Color(0xFF2FA56E);
    case BrokerVehicleStatus.maintenance:
      return const Color(0xFFF59E0B);
  }
}

String vehicleStatusLabel(
  BrokerVehicleStatus status, [
  AppLocalizations? l10n,
]) {
  switch (status) {
    case BrokerVehicleStatus.idle:
      return l10n?.brokerFlowVehicleIdle ?? 'Idle';
    case BrokerVehicleStatus.onTrip:
      return l10n?.brokerFlowOnTrip ?? 'On Trip';
    case BrokerVehicleStatus.maintenance:
      return l10n?.brokerFlowMaintenance ?? 'Maintenance';
  }
}

Color driverStatusBackground(BrokerDriverStatus status) {
  switch (status) {
    case BrokerDriverStatus.onTrip:
      return const Color(0xFFE0F4E8);
    case BrokerDriverStatus.idle:
      return const Color(0xFFF5F7FB);
    case BrokerDriverStatus.offline:
      return const Color(0xFFF3F4F6);
  }
}

Color driverStatusColor(BrokerDriverStatus status) {
  switch (status) {
    case BrokerDriverStatus.onTrip:
      return const Color(0xFF2FA56E);
    case BrokerDriverStatus.idle:
      return const Color(0xFF667085);
    case BrokerDriverStatus.offline:
      return const Color(0xFF98A2B3);
  }
}

String driverStatusLabel(BrokerDriverStatus status, [AppLocalizations? l10n]) {
  switch (status) {
    case BrokerDriverStatus.onTrip:
      return l10n?.brokerFlowOnTrip ?? 'On Trip';
    case BrokerDriverStatus.idle:
      return l10n?.brokerFlowVehicleIdle ?? 'Idle';
    case BrokerDriverStatus.offline:
      return l10n?.addDriverOffline ?? 'Offline';
  }
}

Color driverAvatarColor(BrokerDriverStatus status) {
  switch (status) {
    case BrokerDriverStatus.onTrip:
      return const Color(0xFFE0F4E8);
    case BrokerDriverStatus.idle:
      return AppColors.brandFill;
    case BrokerDriverStatus.offline:
      return const Color(0xFFF3F4F6);
  }
}

Color driverAvatarTextColor(BrokerDriverStatus status) {
  switch (status) {
    case BrokerDriverStatus.onTrip:
      return AppColors.brandInk;
    case BrokerDriverStatus.idle:
      return AppColors.brandInk;
    case BrokerDriverStatus.offline:
      return AppColors.textTertiary;
  }
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return '${parts.first.substring(0, 1)}${parts[1].substring(0, 1)}'
      .toUpperCase();
}

String maskPersonName(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty);
  return parts.map(_maskWord).join(' ');
}

String _maskWord(String word) {
  final normalized = word.toLowerCase();
  if (normalized.length <= 2) {
    return '${normalized.substring(0, 1)}*';
  }
  if (normalized.length == 3) {
    return '${normalized[0]}*${normalized[2]}';
  }

  final middleLength = normalized.length - 2;
  final maskedMiddle = middleLength <= 3
      ? '*' * middleLength
      : '${'*' * (middleLength - 2)}${normalized[normalized.length - 2]}*';

  return '${normalized[0]}$maskedMiddle${normalized[normalized.length - 1]}';
}

InputDecoration brokerFieldDecoration({
  required String labelText,
  required IconData prefixIcon,
  String? hintText,
  IconData? suffixIcon,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    filled: true,
    fillColor: Colors.white,
    prefixIcon: Icon(prefixIcon, color: AppColors.brand),
    suffixIcon: suffixIcon == null
        ? null
        : Icon(suffixIcon, color: AppColors.textSecondary),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    labelStyle: const TextStyle(
      color: AppColors.textPrimary,
      fontSize: 13,
      fontWeight: FontWeight.w700,
    ),
    floatingLabelStyle: const TextStyle(
      color: AppColors.brand,
      fontSize: 12,
      fontWeight: FontWeight.w800,
    ),
    hintStyle: const TextStyle(
      color: AppColors.textTertiary,
      fontSize: 14,
      fontWeight: FontWeight.w400,
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.brand, width: 1.6),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.dangerIcon, width: 1.2),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.dangerIcon, width: 1.6),
    ),
  );
}

class BrokerBackButton extends StatelessWidget {
  BrokerBackButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      onPressed: onTap,
      icon: const Icon(
        AppIcons.arrow_back_rounded,
        color: AppColors.textPrimary,
      ),
      iconSize: 24,
      padding: const EdgeInsets.all(8),
      alignment: Alignment.centerLeft,
      color: AppColors.textPrimary,
      style: IconButton.styleFrom(
        backgroundColor: Colors.transparent,
        minimumSize: const Size(40, 40),
        shape: const RoundedRectangleBorder(),
      ),
    );
  }
}
