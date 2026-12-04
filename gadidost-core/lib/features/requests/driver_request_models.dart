import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/services/app_socket_service.dart';
import 'package:gadidost_core/features/auth/data/auth_models.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/shared/data/driver_request_negotiation.dart';

class DriverRequestItem {
  const DriverRequestItem({
    required this.id,
    required this.bookingId,
    required this.jobRequestId,
    this.isAdminAssigned = false,
    this.noNegotiation = false,
    required this.bookingNumber,
    required this.driverId,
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
    required this.isPartLoad,
    required this.truckCapacityTons,
    required this.truckSpareTons,
    required this.offerCount,
    required this.respondentCountersUsed,
    required this.maxCountersPerSide,
    required this.requestedAt,
    required this.updatedAt,
    required this.tripId,
    required this.raw,
  });

  final String id;
  final String bookingId;
  final String jobRequestId;

  /// Set by the backend only for admin-assign origin rows
  /// (`POST /api/admin/bookings/{id}/assign-driver`).
  final bool isAdminAssigned;

  /// Backend-provided lock: true for broker-assigned AND admin-assigned rows.
  /// This is the single source of truth for hiding Counter.
  final bool noNegotiation;
  final String bookingNumber;
  final String driverId;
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
  final bool isPartLoad;
  final double? truckCapacityTons;
  final double? truckSpareTons;
  final int offerCount;
  final int respondentCountersUsed;
  final int maxCountersPerSide;
  final DateTime? requestedAt;
  final DateTime? updatedAt;
  final String tripId;
  final Map<String, dynamic> raw;

  String get latestOfferBy {
    final history = _asList(raw['offerHistory'] ?? raw['offer_history']);
    if (history.isEmpty) return '';
    final last = _asMap(history.last);
    return _readString(last, const ['by', 'actor', 'from']).toLowerCase();
  }

  bool get canNegotiate {
    final normalizedStatus = status.trim().toLowerCase();
    final latestBy = latestOfferBy;
    return !driverTimedOut &&
        !noNegotiation &&
        (normalizedStatus.isEmpty ||
            normalizedStatus == 'requested' ||
            normalizedStatus == 'pending' ||
            (normalizedStatus == 'countered' &&
                (latestBy.isEmpty || latestBy == 'client')) ||
            (normalizedStatus == 'awaiting_confirmation' &&
                pendingConfirmationBy.toLowerCase() == 'client'));
  }

  bool get isVisibleInNewTravel {
    final normalized = status.trim().toLowerCase();
    return normalized.isEmpty ||
        normalized == 'requested' ||
        normalized == 'pending' ||
        normalized == 'countered' ||
        normalized == 'awaiting_confirmation';
  }

  bool get isAwaitingConfirmation =>
      status.trim().toLowerCase() == 'awaiting_confirmation';

  String get displayRef =>
      bookingNumber.isNotEmpty ? bookingNumber : (id.isNotEmpty ? id : '-');

  factory DriverRequestItem.fromMap(Map<String, dynamic> json) {
    final offerHistory = _asList(json['offerHistory'] ?? json['offer_history']);
    final client = _asMap(json['client']);
    final driver = _asMap(json['driver']);
    final broker = _asMap(json['broker']);
    final route = _asMap(json['route']);
    final truck = _asMap(json['truck']);
    final driverTimedOut = _readBool(json, const [
      'driverTimedOut',
      'driver_timed_out',
    ]);
    final status = _readString(json, const [
      'status',
      'request_status',
      'driverRequestStatus',
      'driver_request_status',
    ]).toLowerCase();
    final pendingConfirmationBy = _readString(json, const [
      'pendingConfirmationBy',
      'pending_confirmation_by',
    ]).toLowerCase();

    final jobRequestId = _readString(json, const [
      'jobRequestId',
      'job_request_id',
    ]);
    final isAdminAssigned = readIsAdminAssignedFlag(json);

    return DriverRequestItem(
      id: _readString(json, const [
        'driverRequestId',
        'driver_request_id',
        'id',
        'request_id',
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
      bookingNumber: _readString(json, const [
        'bookingNumber',
        'booking_number',
        'bookingRef',
        'booking_ref',
        'bookingNo',
        'booking_no',
      ]),
      pendingConfirmationBy: pendingConfirmationBy,
      driverId: _firstNonEmpty([
        _readString(json, const ['driverId', 'driver_id']),
        _readString(driver, const ['id', 'driverId', 'driver_id']),
      ]),
      clientName: _firstNonEmpty([
        _readString(json, const ['clientName', 'client_name']),
        _readString(client, const ['name', 'full_name', 'display_name']),
      ]),
      clientPhone: _firstNonEmpty([
        _readString(json, const ['clientPhone', 'client_phone']),
        _readString(client, const ['phone', 'mobile']),
      ]),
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
        _readString(truck, const ['registrationNumber', 'reg_number', 'plate']),
      ]),
      truckType: _firstNonEmpty([
        _readString(json, const ['truckType', 'truck_type']),
        _readString(truck, const ['type', 'truckType', 'truck_type']),
      ]),
      truckCategory: _firstNonEmpty([
        _readString(json, const ['truckCategory', 'truck_category']),
        _readString(truck, const [
          'category',
          'truckCategory',
          'truck_category',
        ]),
      ]),
      pickup: _firstNonEmpty([
        _readString(json, const [
          'pickup',
          'pickupLocation',
          'pickup_location',
          'pickup_address',
        ]),
        _readString(route, const ['from', 'pickup', 'origin', 'source']),
        _readString(_asMap(json['pickup']), const [
          'location',
          'address',
          'name',
        ]),
      ]),
      drop: _firstNonEmpty([
        _readString(json, const [
          'drop',
          'dropLocation',
          'drop_location',
          'dropoffLocation',
          'dropoff_location',
          'drop_address',
        ]),
        _readString(route, const ['to', 'dropoff', 'destination', 'target']),
        _readString(_asMap(json['drop']), const [
          'location',
          'address',
          'name',
        ]),
      ]),
      weight: _readString(json, const ['weight']),
      amount: _readDouble(json, const ['amount', 'price', 'value']),
      status: status.isEmpty ? 'requested' : status,
      driverTimedOut: driverTimedOut,
      isPartLoad: _readBool(json, const [
        'isPartLoad',
        'is_part_load',
        'partLoad',
        'part_load',
      ]),
      truckCapacityTons: _readOptionalDouble(json, const [
        'truckCapacityTons',
        'truck_capacity_tons',
        'capacityTons',
        'capacity_tons',
      ]),
      truckSpareTons: _readOptionalDouble(json, const [
        'truckSpareTons',
        'truck_spare_tons',
        'spareTons',
        'spare_tons',
      ]),
      offerCount: offerHistory.length,
      respondentCountersUsed:
          _readInt(json, const [
            'respondentCountersUsed',
            'respondent_counters_used',
          ]) ??
          0,
      maxCountersPerSide:
          _readInt(json, const [
            'maxCountersPerSide',
            'max_counters_per_side',
          ]) ??
          0,
      requestedAt: _parseDateTimeObject(
        json['createdAt'] ?? json['created_at'] ?? json['requested_at'],
      ),
      updatedAt: _parseDateTimeObject(json['updatedAt'] ?? json['updated_at']),
      tripId: _firstNonEmpty([
        _readString(json, const ['tripId', 'trip_id']),
        _readString(_asMap(json['trip']), const ['id', 'tripId', 'trip_id']),
      ]),
      raw: json,
    );
  }

  factory DriverRequestItem.fromExtra(Object? extra) {
    if (extra is DriverRequestItem) {
      return extra;
    }
    if (extra is Map<String, dynamic>) {
      return DriverRequestItem.fromMap(extra);
    }
    if (extra is Map) {
      return DriverRequestItem.fromMap(extra.cast<String, dynamic>());
    }
    return const DriverRequestItem(
      id: '',
      bookingId: '',
      jobRequestId: '',
      bookingNumber: '',
      driverId: '',
      pendingConfirmationBy: '',
      clientName: '',
      clientPhone: '',
      driverName: '',
      driverPhone: '',
      brokerName: '',
      brokerPhone: '',
      truckReg: '',
      truckType: '',
      truckCategory: '',
      pickup: '',
      drop: '',
      weight: '',
      amount: 0,
      status: 'requested',
      driverTimedOut: false,
      isPartLoad: false,
      truckCapacityTons: null,
      truckSpareTons: null,
      offerCount: 0,
      respondentCountersUsed: 0,
      maxCountersPerSide: 0,
      requestedAt: null,
      updatedAt: null,
      tripId: '',
      raw: <String, dynamic>{},
    );
  }
}

class DriverRequestPage {
  const DriverRequestPage({required this.requests});

  factory DriverRequestPage.fromJson(Map<String, dynamic> json) {
    final data = _asMap(json['data']);
    final requests = _extractItems(data, json)
        .whereType<Map<String, dynamic>>()
        .map(DriverRequestItem.fromMap)
        .where((item) => item.id.isNotEmpty)
        .toList();
    return DriverRequestPage(requests: requests);
  }

  final List<DriverRequestItem> requests;
}

final driverRequestsProvider =
    FutureProvider.autoDispose<List<DriverRequestItem>>((ref) async {
      final session = ref.watch(authSessionProvider).valueOrNull;
      if (session == null) {
        return const [];
      }

      final response = await ref
          .read(apiClientProvider)
          .getDriverRequests(
            accessToken: session.tokens.accessToken,
            page: 1,
            limit: 20,
          );
      return DriverRequestPage.fromJson(response).requests;
    });

final driverRequestFeedProvider =
    StateNotifierProvider.autoDispose<
      DriverRequestFeedController,
      AsyncValue<List<DriverRequestItem>>
    >((ref) {
      return DriverRequestFeedController(ref);
    });

class DriverRequestFeedController
    extends StateNotifier<AsyncValue<List<DriverRequestItem>>> {
  DriverRequestFeedController(this._ref)
    : super(const AsyncLoading<List<DriverRequestItem>>()) {
    _authSubscription = _ref.listen<AsyncValue<AuthSession?>>(
      authSessionProvider,
      (_, next) {
        unawaited(_syncSession(next.valueOrNull));
      },
      fireImmediately: true,
    );
  }

  final Ref _ref;
  StreamSubscription<Map<String, dynamic>>? _socketSubscription;
  Timer? _pollTimer;
  String? _accessToken;
  AuthSession? _currentSession;
  int _refreshSequence = 0;
  ProviderSubscription<AsyncValue<AuthSession?>>? _authSubscription;

  Future<void> _syncSession(AuthSession? session) async {
    if (!mounted) {
      return;
    }

    if (session == null) {
      _currentSession = null;
      _accessToken = null;
      await _disposeLiveHandles();
      state = const AsyncData<List<DriverRequestItem>>([]);
      return;
    }

    final nextToken = session.tokens.accessToken;
    final tokenChanged = _accessToken != nextToken;
    _currentSession = session;

    if (!tokenChanged && _socketSubscription != null && _pollTimer != null) {
      await _refreshFromServer(nextToken);
      return;
    }

    _accessToken = nextToken;
    state = const AsyncLoading<List<DriverRequestItem>>();
    await _disposeLiveHandles();

    await _refreshFromServer(nextToken);
    if (!mounted || _accessToken != nextToken) {
      return;
    }

    _pollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      unawaited(_refreshFromServer(nextToken));
    });

    final socketService = _ref.read(appSocketServiceProvider);
    developer.log(
      'Starting driver request feed for shared websocket updates.',
      name: 'SSK.DriverRequests',
    );
    try {
      await socketService.connect(nextToken);
      if (!mounted || _accessToken != nextToken) {
        return;
      }
      _socketSubscription = socketService.driverRequestStream.listen(
        _handleSocketPayload,
      );
    } catch (error, stackTrace) {
      developer.log(
        'Driver request websocket unavailable; continuing with polling.',
        name: 'SSK.DriverRequests',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> refresh() async {
    final token = _accessToken;
    if (token == null) {
      return;
    }
    await _refreshFromServer(token);
  }

  Future<void> _refreshFromServer(String accessToken) async {
    final session = _currentSession;
    if (session == null || !mounted || _accessToken != accessToken) {
      return;
    }
    final sequence = ++_refreshSequence;

    try {
      final response = await _ref
          .read(apiClientProvider)
          .getDriverRequests(accessToken: accessToken, page: 1, limit: 20);
      final requests = DriverRequestPage.fromJson(response).requests;
      if (!mounted ||
          _accessToken != accessToken ||
          sequence != _refreshSequence) {
        return;
      }
      state = AsyncData<List<DriverRequestItem>>(requests);
    } catch (error, stackTrace) {
      if (!mounted ||
          _accessToken != accessToken ||
          sequence != _refreshSequence) {
        return;
      }
      if (state.valueOrNull == null) {
        state = AsyncError<List<DriverRequestItem>>(error, stackTrace);
      }
    }
  }

  void _handleSocketPayload(Map<String, dynamic> payload) {
    final session = _currentSession;
    if (!mounted ||
        session == null ||
        session.user.role.trim().toLowerCase() != 'driver') {
      return;
    }
    final requestPayload = _requestPayloadMap(payload);
    final incoming = DriverRequestItem.fromMap(requestPayload);
    if (incoming.id.isEmpty || !mounted) {
      return;
    }

    final current = state.valueOrNull ?? const <DriverRequestItem>[];
    if (!current.any((request) => request.id == incoming.id)) {
      // Socket delivery alone does not establish that a new offer is still
      // eligible. Use the same server list as refresh before showing it.
      unawaited(_refreshFromServer(session.tokens.accessToken));
      return;
    }
    final next = _mergeRequest(current, incoming, requestPayload);
    state = AsyncData<List<DriverRequestItem>>(next);
  }

  List<DriverRequestItem> _mergeRequest(
    List<DriverRequestItem> requests,
    DriverRequestItem incoming,
    Map<String, dynamic> incomingPayload,
  ) {
    final next = List<DriverRequestItem>.from(requests);
    final index = next.indexWhere((request) => request.id == incoming.id);
    if (index == -1) {
      next.insert(0, incoming);
    } else {
      next[index] = _mergeSocketUpdate(
        existing: next[index],
        incoming: incoming,
        incomingPayload: incomingPayload,
      );
    }
    return next;
  }

  DriverRequestItem _mergeSocketUpdate({
    required DriverRequestItem existing,
    required DriverRequestItem incoming,
    required Map<String, dynamic> incomingPayload,
  }) {
    final mergedPayload = <String, dynamic>{
      ...existing.raw,
      ...incomingPayload,
    };
    final incomingStatus = incoming.status.trim().toLowerCase();
    final existingPending = existing.pendingConfirmationBy.trim().toLowerCase();
    final incomingHasPending = incoming.pendingConfirmationBy.trim().isNotEmpty;
    final incomingIsNewer =
        incoming.updatedAt == null ||
        existing.updatedAt == null ||
        incoming.updatedAt!.isAfter(existing.updatedAt!);

    if (incomingStatus == 'awaiting_confirmation' &&
        !incomingHasPending &&
        existingPending == 'respondent' &&
        incomingIsNewer) {
      mergedPayload['pendingConfirmationBy'] = 'client';
    }

    return DriverRequestItem.fromMap(mergedPayload);
  }

  Future<void> _disposeLiveHandles() async {
    await _socketSubscription?.cancel();
    _socketSubscription = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void dispose() {
    unawaited(_disposeLiveHandles());
    _authSubscription?.close();
    super.dispose();
  }
}

Map<String, dynamic> _requestPayloadMap(Map<String, dynamic> payload) {
  final data = _asMap(payload['data']);
  final request = _asMap(payload['request']).isNotEmpty
      ? _asMap(payload['request'])
      : _asMap(payload['driverRequest']).isNotEmpty
      ? _asMap(payload['driverRequest'])
      : _asMap(payload['driver_request']).isNotEmpty
      ? _asMap(payload['driver_request'])
      : _asMap(data['request']).isNotEmpty
      ? _asMap(data['request'])
      : _asMap(data['driverRequest']).isNotEmpty
      ? _asMap(data['driverRequest'])
      : _asMap(data['driver_request']);
  return request.isEmpty ? payload : request;
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return value.cast<String, dynamic>();
  }
  return <String, dynamic>{};
}

List<Object?> _asList(Object? value) {
  if (value is List) {
    return value;
  }
  return const <Object?>[];
}

List<Object?> _extractItems(
  Map<String, dynamic> data,
  Map<String, dynamic> root,
) {
  final candidates = <Object?>[
    data['requests'],
    data['driverRequests'],
    data['driver_requests'],
    data['items'],
    data['data'],
    root['requests'],
    root['driverRequests'],
    root['driver_requests'],
    root['items'],
  ];

  for (final candidate in candidates) {
    final items = _asList(candidate);
    if (items.isNotEmpty) {
      return items;
    }
  }

  return const <Object?>[];
}

String _readString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key]?.toString().trim();
    if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
      return value;
    }
  }
  return '';
}

double _readDouble(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is num) {
      return value.toDouble();
    }
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed != null) {
      return parsed;
    }
  }
  return 0;
}

double? _readOptionalDouble(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) continue;
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value.toString().trim());
    if (parsed != null) return parsed;
  }
  return null;
}

bool _readBool(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is bool) {
      return value;
    }
    final normalized = value?.toString().trim().toLowerCase();
    if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
      return true;
    }
    if (normalized == 'false' || normalized == '0' || normalized == 'no') {
      return false;
    }
  }
  return false;
}

int? _readInt(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.round();
    }
    final parsed = int.tryParse(value?.toString().trim() ?? '');
    if (parsed != null) {
      return parsed;
    }
  }
  return null;
}

DateTime? _parseDateTimeObject(Object? value) {
  if (value is DateTime) {
    return value;
  }
  return DateTime.tryParse(value?.toString() ?? '');
}

String _firstNonEmpty(List<String> values) {
  for (final value in values) {
    if (value.trim().isNotEmpty) {
      return value;
    }
  }
  return '';
}
