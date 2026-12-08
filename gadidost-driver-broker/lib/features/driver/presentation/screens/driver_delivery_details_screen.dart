import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/providers/driver_location_tracker_provider.dart';
import 'package:gadidost_core/providers/driver_tracking_state_provider.dart';
import 'package:gadidost_core/services/app_socket_service.dart';
import 'package:gadidost_driver_broker/core/services/driver_external_navigation_service.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/features/booking/widgets/tracking_route_map_view.dart';
import 'package:gadidost_core/features/shared/data/trip_route_stop.dart';
import 'package:gadidost_core/features/shared/presentation/widgets/express_badge.dart';
import 'package:gadidost_core/features/shared/presentation/widgets/halting_timer_card.dart';
import 'package:gadidost_driver_broker/features/driver/data/driver_dashboard_models.dart';
import 'package:gadidost_core/features/requests/driver_request_models.dart';
import 'package:gadidost_driver_broker/features/driver/data/driver_trip_handoff_utils.dart';
import 'package:gadidost_core/features/part_load/part_load_active_trips.dart';
import 'package:gadidost_core/features/part_load/part_load_providers.dart';
import 'package:gadidost_core/features/chat/presentation/widgets/booking_chat_view.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/widgets/slide_to_confirm.dart';
import 'package:gadidost_driver_broker/features/driver/mechanics/find_technician_sheet.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class _TripStop {
  const _TripStop({
    required this.index,
    required this.type,
    required this.location,
    required this.status,
  });

  final int index;
  final String type;
  final String location;
  final String status;

  bool get done => status == 'done' || status == 'completed';
  bool get loading => type == 'loading';
  String label(AppLocalizations l10n) => loading
      ? l10n.deliveryDetailsLoadingPoint
      : l10n.deliveryDetailsUnloadingPoint;
  String actionLabel(AppLocalizations l10n) =>
      loading ? l10n.markLoaded : l10n.markUnloaded;

  factory _TripStop.fromJson({
    required int index,
    required Map<String, dynamic> json,
  }) {
    String read(List<String> keys) {
      for (final key in keys) {
        final value = json[key]?.toString().trim();
        if (value != null &&
            value.isNotEmpty &&
            value.toLowerCase() != 'null') {
          return value;
        }
      }
      return '';
    }

    return _TripStop(
      index: index,
      type: read(const ['type']).toLowerCase(),
      location: read(const ['location', 'address']),
      status: read(const ['status']).toLowerCase(),
    );
  }
}

class _TripStopTile extends StatelessWidget {
  const _TripStopTile({
    required this.stop,
    required this.actionableIndex,
    required this.completing,
    required this.onComplete,
  });

  final _TripStop stop;
  final int actionableIndex;
  final bool completing;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final actionable = stop.index == actionableIndex;
    final color = stop.loading ? AppColors.warningText : AppColors.dangerIcon;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: stop.done ? AppColors.brandTint : AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: stop.done ? AppColors.brandBorder : AppColors.fillSubtle,
        ),
      ),
      child: Row(
        children: [
          Icon(
            stop.done
                ? AppIcons.check_circle_rounded
                : stop.loading
                ? AppIcons.inventory_2_outlined
                : AppIcons.inventory_2_rounded,
            color: stop.done ? AppColors.brand : color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stop.label(AppLocalizations.of(context)!),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  stop.location.isEmpty ? '—' : stop.location,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          if (!stop.done) ...[
            const SizedBox(width: 8),
            FilledButton(
              onPressed: actionable && !completing ? onComplete : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.brand,
                disabledBackgroundColor: AppColors.line,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: completing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      stop.actionLabel(AppLocalizations.of(context)!),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class DriverDeliveryDetailsScreen extends ConsumerStatefulWidget {
  const DriverDeliveryDetailsScreen({
    super.key,
    this.tripId = '',
    this.bookingId,
  });

  final String tripId;
  final String? bookingId;

  @override
  ConsumerState<DriverDeliveryDetailsScreen> createState() =>
      _DriverDeliveryDetailsScreenState();
}

class _DriverDeliveryDetailsScreenState
    extends ConsumerState<DriverDeliveryDetailsScreen>
    with WidgetsBindingObserver {
  bool _showArrivalSwipe = false;
  bool _arrivalFlowActive = false;
  bool _detailsPanelExpanded = true;
  bool _loadingTrip = true;
  bool _confirmingArrival = false;
  bool _decliningTrip = false;
  int? _completingStopIndex;
  String _tripStatus = 'confirmed';
  String _customerName = 'Customer';
  String _customerPhone = '';
  String _dropLocation = 'Drop location not provided';
  TrackingDemoShipment? _shipment;
  Map<String, dynamic> _tripRaw = const <String, dynamic>{};
  String? _resolvedBookingId;
  Timer? _tripRefreshTimer;
  StreamSubscription<Map<String, dynamic>>? _tripStatusSubscription;
  StreamSubscription<Map<String, dynamic>>? _tripJoinRequestSubscription;
  bool _loadingTripInFlight = false;
  bool _reloadTripAfterInFlight = false;
  String? _resolvedTripId;
  bool _awaitingOverlayPermission = false;
  bool _requestSheetOpen = false;
  bool _togglingAcceptingLoads = false;
  bool? _optimisticAcceptingLoads;
  int _acceptingLoadsSeq = 0;
  final Set<String> _shownRequestSheetIds = <String>{};
  int _tripPagerIndex = 0;
  bool _togglingMaintenance = false;
  Map<String, dynamic>? _activeIncident;
  DateTime? _activeIncidentFetchedAt;
  bool _loadingActiveIncident = false;

  /// Latest unresolved incident (`trip_incidents`) for this trip — drives the
  /// "Breakdown Reported" / "Issue Reported" pill and the breakdown banner.
  /// Separate from the Under Maintenance flag; both can be active at once.
  Future<void> _loadActiveIncident({bool force = false}) async {
    final tripId = _tripId;
    if (tripId.isEmpty || _loadingActiveIncident) return;
    final last = _activeIncidentFetchedAt;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 30)) {
      return;
    }
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    _loadingActiveIncident = true;
    try {
      final response = await ref
          .read(apiClientProvider)
          .getTripIncidents(
            accessToken: session.tokens.accessToken,
            tripId: tripId,
          );
      final data = response['data'];
      final items = data is Map<String, dynamic>
          ? (data['incidents'] ?? data['items'] ?? data['results'])
          : data is List
          ? data
          : response['incidents'] ?? response['items'];
      final list = items is List
          ? items.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : <Map<String, dynamic>>[];
      Map<String, dynamic>? active;
      DateTime? activeAt;
      for (final incident in list) {
        final status = (incident['status'] ?? '').toString().toLowerCase();
        final resolvedAt = incident['resolvedAt'] ?? incident['resolved_at'];
        if (status == 'resolved' ||
            (resolvedAt != null && resolvedAt.toString().isNotEmpty)) {
          continue;
        }
        final reportedAt = DateTime.tryParse(
          (incident['reportedAt'] ?? incident['reported_at'] ?? '').toString(),
        );
        if (active == null ||
            (reportedAt != null &&
                (activeAt == null || reportedAt.isAfter(activeAt)))) {
          active = incident;
          activeAt = reportedAt;
        }
      }
      if (!mounted || _tripId != tripId) return;
      setState(() {
        _activeIncident = active;
        _activeIncidentFetchedAt = DateTime.now();
      });
    } catch (_) {
      // Best effort — the pill/banner just stays as it was.
    } finally {
      _loadingActiveIncident = false;
    }
  }

  bool get _activeIncidentIsBreakdown =>
      (_activeIncident?['reason'] ?? '').toString().toLowerCase() ==
      'breakdown';
  bool? _optimisticMaintenance;
  DateTime? _optimisticMaintenanceSince;

  static const Set<String> _maintenanceEligibleStatuses = {
    'confirmed',
    'en_route_pickup',
    'picked_up',
    'in_transit',
  };

  /// "Under Maintenance" overlay flag — independent of [_tripStatus]; the
  /// trip's real status is never touched by it.
  bool get _serverUnderMaintenance =>
      _readTruckBool(_tripRaw, const ['underMaintenance', 'under_maintenance']);

  bool get _underMaintenance =>
      _optimisticMaintenance ?? _serverUnderMaintenance;

  DateTime? get _maintenanceSince {
    if (!_underMaintenance) return null;
    if (_optimisticMaintenance != null) return _optimisticMaintenanceSince;
    final raw = _tripRaw['maintenanceSince'] ?? _tripRaw['maintenance_since'];
    return DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
  }

  bool get _canToggleMaintenance =>
      _tripId.isNotEmpty &&
      _maintenanceEligibleStatuses.contains(_tripStatus.trim().toLowerCase());

  Future<void> _onMaintenanceToggle(bool value) async {
    if (_togglingMaintenance || value == _underMaintenance) return;
    if (value) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Mark trip under maintenance?'),
          content: const Text(
            'The client and your admin will both be notified right away '
            'that your truck needs attention. Your trip status will not '
            'change.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.warningText,
              ),
              child: const Text('Notify & turn on'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _setMaintenance(value);
  }

  Future<void> _setMaintenance(bool value) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final tripId = _tripId;
    if (session == null || tripId.isEmpty) return;
    final previous = _optimisticMaintenance;
    final previousSince = _optimisticMaintenanceSince;
    setState(() {
      _togglingMaintenance = true;
      _optimisticMaintenance = value;
      _optimisticMaintenanceSince = value ? DateTime.now() : null;
    });
    try {
      final response = await ref
          .read(apiClientProvider)
          .setTripMaintenance(
            accessToken: session.tokens.accessToken,
            tripId: tripId,
            underMaintenance: value,
          );
      if (!mounted) return;
      final data = response['data'];
      final trip = data is Map<String, dynamic>
          ? (data['trip'] is Map<String, dynamic>
                ? data['trip'] as Map<String, dynamic>
                : data)
          : const <String, dynamic>{};
      final sinceRaw = trip['maintenanceSince'] ?? trip['maintenance_since'];
      setState(() {
        _togglingMaintenance = false;
        _optimisticMaintenanceSince =
            DateTime.tryParse(sinceRaw?.toString() ?? '')?.toLocal() ??
            _optimisticMaintenanceSince;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            value
                ? 'Marked under maintenance. Client & admin notified.'
                : 'Maintenance cleared. Client notified you are back on the way.',
          ),
          backgroundColor: value ? AppColors.warningText : AppColors.brand,
        ),
      );
      unawaited(_loadTrip());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _togglingMaintenance = false;
        _optimisticMaintenance = previous;
        _optimisticMaintenanceSince = previousSince;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    }
  }

  void _openNearbyMechanics({bool roadside = false}) {
    context.push(
      roadside
          ? '/driver/mechanics?category=roadside_assistance'
          : '/driver/mechanics',
    );
  }

  String get _tripId => _resolvedTripId?.trim().isNotEmpty == true
      ? _resolvedTripId!.trim()
      : widget.tripId.trim();

  String get _bookingId => _resolvedBookingId?.trim().isNotEmpty == true
      ? _resolvedBookingId!.trim()
      : widget.bookingId?.trim() ?? '';

  void _setTripSession({
    required String tripId,
    String? bookingId,
    String? bookingNumber,
    String? status,
    String? paymentStatus,
  }) {
    final resolvedTripId = tripId.trim();
    if (resolvedTripId.isEmpty) {
      return;
    }

    ref.read(driverActiveTripIdProvider.notifier).state = resolvedTripId;
    ref.read(driverTripSessionProvider.notifier).state = DriverTripSession(
      tripId: resolvedTripId,
      bookingId: bookingId?.trim().isNotEmpty == true
          ? bookingId!.trim()
          : null,
      bookingNumber: bookingNumber?.trim().isNotEmpty == true
          ? bookingNumber!.trim()
          : null,
      status: status?.trim().isNotEmpty == true ? status!.trim() : null,
      paymentStatus: paymentStatus?.trim().isNotEmpty == true
          ? paymentStatus!.trim()
          : null,
    );
  }

  void _clearTripSession() {
    ref.read(driverActiveTripIdProvider.notifier).state = null;
    ref.read(driverTripSessionProvider.notifier).state = null;
  }

  bool _readTruckBool(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return false;
    for (final key in keys) {
      final value = json[key];
      if (value is bool) return value;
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

  Future<void> _toggleAcceptingLoads(Map<String, dynamic>? truck) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || truck == null) return;
    final serverCurrent = _readTruckBool(truck, const [
      'acceptingLoads',
      'accepting_loads',
    ]);
    final effective = _optimisticAcceptingLoads ?? serverCurrent;
    final desired = !effective;
    // Instant flip — sync in background so the button never feels stuck.
    final seq = ++_acceptingLoadsSeq;
    setState(() {
      _optimisticAcceptingLoads = desired;
      _togglingAcceptingLoads = true;
    });
    try {
      await ref
          .read(apiClientProvider)
          .updateDriverAcceptingLoads(
            accessToken: session.tokens.accessToken,
            acceptingLoads: desired,
          );
      if (seq != _acceptingLoadsSeq) return; // superseded by a newer tap
      ref.invalidate(driverDashboardProvider);
    } on ApiException catch (error) {
      if (seq != _acceptingLoadsSeq) return;
      if (mounted) {
        setState(() => _optimisticAcceptingLoads = serverCurrent);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
      }
    } finally {
      if (mounted && seq == _acceptingLoadsSeq) {
        setState(() => _togglingAcceptingLoads = false);
      }
    }
  }

  Set<String> _knownTripKeys() {
    final keys = <String>{};
    void add(Object? value) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) keys.add(text);
    }

    add(_tripId);
    add(_bookingId);
    add(_resolvedTripId);
    add(_resolvedBookingId);
    add(_shipment?.tripId);
    add(_shipment?.bookingId);
    add(_shipment?.trackingId);
    for (final s in _siblingTrips) {
      add(_keyOf(s));
      add(s.tripId);
      add(s.bookingId);
      add(s.trackingId);
    }
    add(_tripRaw['bookingNumber']);
    add(_tripRaw['booking_number']);
    add(_tripRaw['bookingId']);
    add(_tripRaw['booking_id']);
    return keys;
  }

  String _normalizeRef(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  bool _isRequestForKnownTrip(DriverRequestItem request) {
    final keys = _knownTripKeys();
    if (keys.isEmpty) return false;
    final normalizedKeys = <String>{
      for (final key in keys)
        if (_normalizeRef(key).isNotEmpty) _normalizeRef(key),
    };
    bool hit(String value) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return false;
      if (keys.contains(trimmed)) return true;
      final normalized = _normalizeRef(trimmed);
      return normalized.isNotEmpty && normalizedKeys.contains(normalized);
    }

    return hit(request.tripId) ||
        hit(request.bookingId) ||
        hit(request.bookingNumber);
  }

  void _maybeShowIncomingRequestSheet(List<DriverRequestItem>? requests) {
    if (!mounted || _requestSheetOpen || requests == null) return;
    // Trip not loaded yet — known-trip keys are incomplete (siblings/raw
    // still in flight). Defer WITHOUT marking shown, so the just-accepted
    // load can't misclassify as new; re-evaluated on the next build.
    if (_loadingTrip && _tripRaw.isEmpty && _shipment == null) return;
    final visible = requests.where((request) {
      return request.isVisibleInNewTravel &&
          request.id.isNotEmpty &&
          !_shownRequestSheetIds.contains(request.id) &&
          !_isRequestForKnownTrip(request);
    }).toList();
    if (visible.isEmpty) return;
    final request = visible.first;
    _shownRequestSheetIds.add(request.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _requestSheetOpen) return;
      unawaited(_showIncomingRequestSheet(request));
    });
  }

  Future<void> _showIncomingRequestSheet(DriverRequestItem request) async {
    setState(() => _requestSheetOpen = true);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (sheetContext) => _IncomingDriverRequestSheet(
        request: request,
        onOpen: () {
          Navigator.of(sheetContext).pop();
          context.push('/driver/request', extra: request.raw);
        },
      ),
    );
    if (mounted) {
      setState(() => _requestSheetOpen = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initialTripId = widget.tripId.trim();
    if (initialTripId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _setTripSession(tripId: initialTripId);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadTrip());
      unawaited(_startLiveUpdates());
      _tripRefreshTimer?.cancel();
      _tripRefreshTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        if (mounted) {
          unawaited(_loadTrip());
        }
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tripRefreshTimer?.cancel();
    _tripStatusSubscription?.cancel();
    _tripJoinRequestSubscription?.cancel();
    unawaited(DriverExternalNavigationService.hideBubble());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // User is back from system Settings after the overlay permission prompt:
    // continue automatically instead of making them tap the menu again.
    if (state == AppLifecycleState.resumed && _awaitingOverlayPermission) {
      _awaitingOverlayPermission = false;
      unawaited(_continueAfterOverlaySettings());
    }
  }

  Future<void> _continueAfterOverlaySettings() async {
    if (!mounted) return;
    final granted = await DriverExternalNavigationService.hasBubblePermission();
    if (!mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Floating button is still off. Opening Maps without it — '
            'you can enable it later from the menu.',
          ),
          duration: Duration(seconds: 3),
        ),
      );
    }
    await _openMapsDirect();
  }

  Future<void> _startLiveUpdates() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || !mounted) {
      return;
    }

    final socketService = ref.read(appSocketServiceProvider);
    await socketService.ensureConnected(
      accessToken: session.tokens.accessToken,
    );

    await _tripStatusSubscription?.cancel();
    _tripStatusSubscription = socketService.tripStatusStream.listen((payload) {
      if (!mounted || !_matchesTripStatusPayload(payload)) {
        return;
      }
      unawaited(_loadTrip());
    });
    await _tripJoinRequestSubscription?.cancel();
    _tripJoinRequestSubscription = socketService.tripJoinRequestStream.listen((
      _,
    ) {
      if (!mounted) return;
      ref.invalidate(driverDashboardProvider);
      unawaited(_loadSiblingTrips());
    });
  }

  bool _matchesTripStatusPayload(Map<String, dynamic> payload) {
    final currentTripId = _tripId;
    final bookingId = _bookingId;
    if (currentTripId.isEmpty && bookingId.isEmpty) {
      return false;
    }

    return tripMatchesContext(
      payload,
      bookingId: bookingId,
      tripId: currentTripId,
    );
  }

  Future<void> _loadTrip() async {
    if (_loadingTripInFlight) {
      _reloadTripAfterInFlight = true;
      return;
    }

    _loadingTripInFlight = true;
    try {
      final session = ref.read(authSessionProvider).valueOrNull;
      if (session == null) {
        if (!mounted) return;
        setState(() => _loadingTrip = false);
        return;
      }

      final api = ref.read(apiClientProvider);
      var tripId = _tripId;
      if (tripId.isEmpty && _bookingId.isNotEmpty) {
        final bookingResponse = await api.getBookingById(
          accessToken: session.tokens.accessToken,
          id: _bookingId,
        );
        final bookingData = bookingResponse['data'];
        final booking = bookingData is Map<String, dynamic>
            ? (bookingData['booking'] is Map<String, dynamic>
                  ? bookingData['booking'] as Map<String, dynamic>
                  : bookingData)
            : bookingResponse;
        tripId = _readString(booking, const ['tripId', 'trip_id']);
        if (tripId.isEmpty) {
          final requestResponse = await api.getDriverRequestByBooking(
            accessToken: session.tokens.accessToken,
            bookingId: _bookingId,
          );
          final requestData = requestResponse['data'];
          final request = requestData is Map<String, dynamic>
              ? (requestData['request'] is Map<String, dynamic>
                    ? requestData['request'] as Map<String, dynamic>
                    : requestData)
              : requestResponse;
          tripId = _readString(request, const ['tripId', 'trip_id']);
        }

        if (tripId.isEmpty) {
          final activeResponse = await api.getActiveTrip(
            accessToken: session.tokens.accessToken,
          );
          final activeTrip = extractTripFromResponse(activeResponse);
          if (activeTrip != null &&
              tripMatchesContext(
                activeTrip,
                bookingId: _bookingId,
                bookingNumber: _readString(booking, const [
                  'bookingNumber',
                  'booking_number',
                ]),
              )) {
            tripId = extractTripId(activeTrip);
          }
        }

        if (tripId.isEmpty) {
          if (!mounted) return;
          setState(() => _loadingTrip = true);
          return;
        }

        if (mounted) {
          _resolvedTripId = tripId;
          _setTripSession(
            tripId: tripId,
            bookingId: _bookingId,
            bookingNumber: _readString(booking, const [
              'bookingNumber',
              'booking_number',
            ]),
          );
        }
      }

      // Pin this load: if the driver swipes to another load mid-flight,
      // the late response must not overwrite the newly viewed trip.
      final requestTripId = tripId;
      final response = await api.getTrip(
        accessToken: session.tokens.accessToken,
        tripId: tripId,
      );
      if (!mounted || _tripId != requestTripId) return;
      final data = response['data'];
      final trip = data is Map<String, dynamic>
          ? (data['trip'] is Map<String, dynamic>
                ? data['trip'] as Map<String, dynamic>
                : data)
          : response;
      if (!mounted) return;
      final resolvedTripId = _readString(trip, const [
        'id',
        'tripId',
        'trip_id',
      ]);
      final tripBooking = _readMap(trip, const ['booking']);
      final resolvedBookingId =
          _readString(trip, const ['bookingId', 'booking_id']).isNotEmpty
          ? _readString(trip, const ['bookingId', 'booking_id'])
          : _readString(tripBooking, const ['id', 'bookingId', 'booking_id']);
      if (resolvedBookingId.isNotEmpty) {
        _resolvedBookingId = resolvedBookingId;
      }
      if (resolvedTripId.isNotEmpty) {
        _resolvedTripId = resolvedTripId;
        _setTripSession(
          tripId: resolvedTripId,
          bookingId: _bookingId,
          bookingNumber: _readString(trip, const [
            'bookingNumber',
            'booking_number',
          ]),
          status: _readString(trip, const ['status', 'rawStatus']),
          paymentStatus: _readString(trip, const [
            'paymentStatus',
            'payment_status',
          ]),
        );
      }

      setState(() {
        _shipment = _shipmentFromTrip(AppLocalizations.of(context)!, trip);
        _tripRaw = trip;
        if (!_togglingMaintenance) {
          _optimisticMaintenance = null;
          _optimisticMaintenanceSince = null;
        }
        unawaited(_loadActiveIncident());
        final incomingStatus = _effectiveTripStatus(
          _normalizeTripStatus(
            _readString(trip, const ['status', 'rawStatus']),
          ),
          trip,
        );
        if (_mayApplyTripStatus(_tripStatus, incomingStatus)) {
          _tripStatus = incomingStatus;
        } else {
          developer.log(
            'Ignoring stale trip snapshot status=$incomingStatus current=$_tripStatus.',
            name: 'driver.deliveryDetails',
          );
        }
        final loadedCustomerName = _readString(trip, const [
          'clientName',
          'customerName',
          'customer_name',
        ]);
        if (loadedCustomerName.isNotEmpty) {
          _customerName = loadedCustomerName;
        }
        final loadedCustomerPhone = _readString(trip, const [
          'clientPhone',
          'customerPhone',
          'customer_phone',
        ]);
        if (loadedCustomerPhone.isNotEmpty) {
          _customerPhone = loadedCustomerPhone;
        }
        final loadedDrop = _readLocation(trip, const [
          'drop',
          'dropLocation',
          'dropoffLocation',
          'destination',
        ]);
        if (loadedDrop.isNotEmpty) {
          _dropLocation = loadedDrop;
        }
        _loadingTrip = false;
      });

      if (_tripStatus == 'completed' || _tripStatus == 'cancelled') {
        _clearTripSession();
        unawaited(DriverExternalNavigationService.hideBubble());
      }
      unawaited(_loadSiblingTrips());
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingTrip = false);
    } finally {
      _loadingTripInFlight = false;
      if (_reloadTripAfterInFlight && mounted) {
        _reloadTripAfterInFlight = false;
        unawaited(_loadTrip());
      }
    }
  }

  /// Sibling active trips for the dual-load pager. Best-effort: a second
  /// simultaneous trip (part-load accept) must be one swipe away on this
  /// screen — no tabs, no hunting. Failures stay silent.
  List<TrackingDemoShipment> _siblingTrips = const [];
  Set<String> _siblingPartKeys = <String>{};

  String _keyOf(TrackingDemoShipment s) {
    final tripId = (s.tripId ?? '').trim();
    if (tripId.isNotEmpty) return tripId;
    return (s.bookingId ?? '').trim();
  }

  /// A raw trip map is part-load when it (or its nested booking) carries
  /// truck_category 'part' / search_mode 'part_load'. Falls back to a
  /// deep exact-match scan (`part`/`part_load` as a whole value only, so
  /// addresses can never false-positive) because backend key names vary.
  bool _rawIsPartLoad(Map<String, dynamic> raw) {
    bool matches(Map<String, dynamic>? m) {
      if (m == null) return false;
      for (final key in const [
        'truck_category',
        'truckCategory',
        'truck_type',
        'truckType',
        'category',
        'loadType',
        'load_type',
        'bookingType',
        'booking_type',
        'search_mode',
        'searchMode',
      ]) {
        final value = m[key]?.toString().trim().toLowerCase() ?? '';
        if (value == 'part' || value == 'part_load' || value == 'partload') {
          return true;
        }
      }
      return false;
    }

    if (matches(raw)) return true;
    for (final key in const ['booking', 'trip', 'data']) {
      final nested = raw[key];
      if (nested is Map && matches(nested.cast<String, dynamic>())) {
        return true;
      }
    }
    var found = false;

    void scan(Map<String, dynamic> map, int depth) {
      if (found || depth > 2) return;
      for (final entry in map.entries) {
        final value = entry.value;
        if (value is String) {
          final normalized = value.trim().toLowerCase();
          if (normalized == 'part' || normalized == 'part_load') {
            found = true;
            return;
          }
        } else if (value is Map && depth < 2) {
          scan(value.cast<String, dynamic>(), depth + 1);
          if (found) return;
        }
      }
    }

    scan(raw, 0);
    return found;
  }

  Future<void> _loadSiblingTrips() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || !mounted) return;
    try {
      final response = await ref
          .read(apiClientProvider)
          .getActiveTrip(accessToken: session.tokens.accessToken);
      final trips = extractAllActiveTrips(response);
      if (!mounted) return;
      final parsed = <TrackingDemoShipment>[];
      final partKeys = <String>{};
      final l10n = AppLocalizations.of(context)!;
      for (final trip in trips) {
        try {
          final shipment = _shipmentFromTrip(l10n, trip);
          if (shipment != null) {
            parsed.add(shipment);
            if (_rawIsPartLoad(trip)) {
              final key = _keyOf(shipment);
              if (key.isNotEmpty) partKeys.add(key);
            }
          }
        } catch (_) {
          // Skip unparseable rows — one bad trip hides nothing.
        }
      }
      if (!mounted) return;
      // Drop rows with no usable id — a row that can't navigate must
      // never render (it would look tappable and do nothing).
      parsed.removeWhere(
        (s) =>
            (s.tripId ?? '').trim().isEmpty &&
            (s.bookingId ?? '').trim().isEmpty,
      );
      // Collapse duplicate rows for the SAME trip id: two pills driving one
      // trip id means one status PATCH visibly "advances both loads". Each
      // card must own an individual trip.
      final seenTripIds = <String>{};
      parsed.removeWhere((s) {
        final id = (s.tripId ?? '').trim();
        if (id.isEmpty) return false;
        if (seenTripIds.contains(id)) return true;
        seenTripIds.add(id);
        return false;
      });
      developer.log(
        'Sibling loads resolved: ${parsed.map(_keyOf).toList()}',
        name: 'driver.deliveryDetails',
      );
      // Part-load trip always comes first: the pager, dots and map all
      // follow this order (part page → full page).
      parsed.sort((a, b) {
        final aPart = partKeys.contains(_keyOf(a)) ? 0 : 1;
        final bPart = partKeys.contains(_keyOf(b)) ? 0 : 1;
        return aPart.compareTo(bPart);
      });
      setState(() {
        _siblingTrips = parsed;
        _siblingPartKeys = partKeys;
      });
      _syncTripPagerToCurrentTrip();
    } catch (_) {
      // Best-effort only.
    }
  }

  void _syncTripPagerToCurrentTrip() {
    if (_siblingTrips.length < 2) {
      _tripPagerIndex = 0;
      return;
    }
    _tripPagerIndex = _dualTripIndex().clamp(0, _siblingTrips.length - 1);
  }

  void _switchToShipment(TrackingDemoShipment shipment) {
    final tripId = (shipment.tripId ?? '').trim();
    final bookingId = (shipment.bookingId ?? '').trim();
    if (tripId.isEmpty && bookingId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open that load — please refresh.'),
        ),
      );
      return;
    }

    if (_isCurrentShipment(shipment)) {
      return;
    }

    setState(() {
      _resolvedTripId = tripId.isNotEmpty ? tripId : null;
      _resolvedBookingId = bookingId.isNotEmpty ? bookingId : null;
      _loadingTrip = true;
      _arrivalFlowActive = false;
      _showArrivalSwipe = false;
      _completingStopIndex = null;
      // Drop the old load's status immediately: _tripStatus is shared across
      // loads, and keeping it would show (and act on) the wrong load's
      // transition until the new trip finishes loading. Empty also makes the
      // fresh snapshot always accepted by _mayApplyTripStatus.
      _tripStatus = '';
    });
    unawaited(_loadTrip());
  }

  /// Publishes a fresh tracking point without ever blocking a trip action.
  /// The live 3s stream already covers tracking; this is best-effort with a
  /// deadline so a satellite hunt can never stall the driver's tap.
  void _publishLocationInBackground() {
    unawaited(
      ref
          .read(driverLocationTrackerProvider)
          .refreshCurrentLocation()
          .timeout(const Duration(seconds: 8))
          .then((String? error) {
            if (error != null) {
              developer.log(
                'Background location publish skipped: $error',
                name: 'driver.deliveryDetails',
              );
            }
          })
          .catchError((Object error) {
            developer.log(
              'Background location publish failed: $error',
              name: 'driver.deliveryDetails',
            );
          }),
    );
  }

  Future<void> _advanceTripStatus() async {
    final l10n = AppLocalizations.of(context)!;
    // Never act on mixed state: right after switching loads the shared
    // _tripStatus still describes the previous load until reload finishes.
    if (_loadingTrip) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.tripStillSyncing)));
      return;
    }
    final nextStatus = _nextStatusForCurrentTrip();
    if (nextStatus == null) return;
    if (nextStatus == 'picked_up') {
      await _showPickupOtpPrompt();
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final stopwatch = Stopwatch()..start();
    developer.log(
      'Primary trip action started. tripId=$_tripId nextStatus=$nextStatus loadingTrip=$_loadingTrip confirmingArrival=$_confirmingArrival',
      name: 'driver.deliveryDetails',
    );
    if (_tripId.isEmpty) {
      developer.log(
        'Trip id missing before status update, reloading trip first.',
        name: 'driver.deliveryDetails',
      );
      await _loadTrip();
      if (!mounted || _tripId.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.tripStillSyncing)));
        return;
      }
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.signInAgainToContinue)));
      return;
    }

    if (!mounted) return;
    // Pin the action to this load — a pill switch mid-flight must not let
    // the response land on the newly viewed trip.
    final actionTripId = _tripId;
    setState(() => _loadingTrip = true);

    // Fire-and-forget: the status update must not wait on a satellite fix.
    _publishLocationInBackground();

    try {
      developer.log(
        'Sending trip status update to backend. tripId=$actionTripId status=$nextStatus',
        name: 'driver.deliveryDetails',
      );
      final apiStopwatch = Stopwatch()..start();
      final response = await ref
          .read(apiClientProvider)
          .updateTripStatus(
            accessToken: session.tokens.accessToken,
            tripId: actionTripId,
            status: nextStatus,
          );
      apiStopwatch.stop();
      developer.log(
        'Backend returned trip status update in ${apiStopwatch.elapsedMilliseconds}ms for tripId=$actionTripId status=$nextStatus',
        name: 'driver.deliveryDetails',
      );
      if (!mounted || _tripId != actionTripId) return;
      final data = response['data'];
      final trip = data is Map<String, dynamic>
          ? (data['trip'] is Map<String, dynamic>
                ? data['trip'] as Map<String, dynamic>
                : data)
          : response;
      if (!mounted) return;

      final updatedStatus = _effectiveTripStatus(
        _normalizeTripStatus(_readString(trip, const ['status', 'rawStatus'])),
        trip,
      );
      final resolvedStatus = updatedStatus.isNotEmpty
          ? updatedStatus
          : nextStatus;

      _resolvedTripId = _readString(trip, const ['id', 'tripId', 'trip_id']);
      if (_resolvedTripId?.trim().isNotEmpty == true) {
        _setTripSession(
          tripId: _resolvedTripId!,
          bookingId: _bookingId,
          bookingNumber: _readString(trip, const [
            'bookingNumber',
            'booking_number',
          ]),
          status: resolvedStatus,
          paymentStatus: _readString(trip, const [
            'paymentStatus',
            'payment_status',
          ]),
        );
      }

      setState(() {
        _tripRaw = trip;
        _shipment = _shipmentFromTrip(AppLocalizations.of(context)!, trip);
        _tripStatus = resolvedStatus;
        _loadingTrip = false;
        if (resolvedStatus == 'en_route_pickup') {
          _arrivalFlowActive = false;
          _showArrivalSwipe = false;
          _detailsPanelExpanded = true;
        }
      });
      ref.invalidate(driverDashboardProvider);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _statusChangeMessageFor(
              AppLocalizations.of(context)!,
              resolvedStatus,
            ),
          ),
          backgroundColor: AppColors.brand,
          duration: const Duration(seconds: 2),
        ),
      );
      developer.log(
        'Primary trip action completed. tripId=$_tripId resolvedStatus=$resolvedStatus totalElapsedMs=${stopwatch.elapsedMilliseconds}',
        name: 'driver.deliveryDetails',
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _loadingTrip = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
      developer.log(
        'Primary trip action failed with ApiException after ${stopwatch.elapsedMilliseconds}ms: ${userFacingError(error)}',
        name: 'driver.deliveryDetails',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingTrip = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
      developer.log(
        'Primary trip action failed after ${stopwatch.elapsedMilliseconds}ms: $error',
        name: 'driver.deliveryDetails',
      );
    }
  }

  Future<void> _completeStop(int index) async {
    final l10n = AppLocalizations.of(context)!;
    if (_completingStopIndex != null) {
      return;
    }
    // Stops shown belong to the loaded trip — refuse while a load switch is
    // still resolving, else the index lands on the wrong trip.
    if (_loadingTrip) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.tripStillSyncing)));
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.signInAgainToContinue)),
      );
      return;
    }
    if (_tripId.isEmpty) {
      await _loadTrip();
      if (!mounted || _tripId.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.tripStillSyncing)));
        return;
      }
    }
    final stopTripId = _tripId;

    setState(() => _completingStopIndex = index);
    // Fire-and-forget: completing a stop must not wait on a satellite fix.
    _publishLocationInBackground();
    try {
      final response = await ref
          .read(apiClientProvider)
          .completeTripStop(
            accessToken: session.tokens.accessToken,
            tripId: stopTripId,
            index: index,
          );
      // Driver switched loads mid-flight — drop the stale snapshot.
      if (!mounted || _tripId != stopTripId) return;
      final data = response['data'];
      final trip = data is Map<String, dynamic>
          ? (data['trip'] is Map<String, dynamic>
                ? data['trip'] as Map<String, dynamic>
                : data)
          : response;
      if (!mounted) return;
      setState(() {
        _tripRaw = trip;
        _shipment = _shipmentFromTrip(AppLocalizations.of(context)!, trip);
        final updatedStatus = _effectiveTripStatus(
          _normalizeTripStatus(
            _readString(trip, const ['status', 'rawStatus']),
          ),
          trip,
        );
        if (updatedStatus.isNotEmpty) {
          _tripStatus = updatedStatus;
        }
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.stopMarkedComplete),
          backgroundColor: AppColors.brand,
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _completingStopIndex = null);
      }
    }
  }

  Future<void> _showPickupOtpPrompt() async {
    // Pin the OTP to this load: the dialog can outlive a load switch, and
    // submitting against the newly viewed trip would advance the wrong load.
    final otpTripId = _tripId;
    // The client may not have had an E-Way Bill number at booking time; if the
    // trip still has none, the driver must supply it with the pickup code.
    final needsEwayBill = _readString(_tripRaw, const [
      'ewayBillNumber',
      'eway_bill_number',
    ]).trim().isEmpty;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PickupOtpDialog(
        requireEwayBill: needsEwayBill,
        onSubmit: (pickupOtp, ewayBillNumber) => _submitPickupOtp(
          pickupOtp,
          tripId: otpTripId,
          ewayBillNumber: ewayBillNumber,
        ),
      ),
    );
  }

  Future<_PickupSubmitResult> _submitPickupOtp(
    String pickupOtp, {
    String tripId = '',
    String? ewayBillNumber,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final stopwatch = Stopwatch()..start();
    var resolvedTripId = tripId.trim().isNotEmpty ? tripId.trim() : _tripId;
    developer.log(
      'Pickup OTP confirmation started. tripId=$resolvedTripId',
      name: 'driver.deliveryDetails',
    );
    if (resolvedTripId.isEmpty) {
      await _loadTrip();
      if (_tripId.isEmpty) {
        return _PickupSubmitResult.error(l10n.tripStillSyncing);
      }
      resolvedTripId = _tripId;
    }
    // Driver swiped to another load while the dialog was open — refuse
    // rather than advancing the wrong trip.
    if (resolvedTripId != _tripId) {
      return _PickupSubmitResult.error(l10n.tripStillSyncing);
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      return _PickupSubmitResult.error(l10n.deliveryDetailsSignInToContinue);
    }

    setState(() => _loadingTrip = true);

    // Fire-and-forget: OTP verification must not wait on a satellite fix.
    _publishLocationInBackground();

    try {
      developer.log(
        'Sending pickup OTP status update to backend. tripId=$resolvedTripId',
        name: 'driver.deliveryDetails',
      );
      final apiStopwatch = Stopwatch()..start();
      final response = await ref
          .read(apiClientProvider)
          .updateTripStatus(
            accessToken: session.tokens.accessToken,
            tripId: resolvedTripId,
            status: 'picked_up',
            pickupOtp: pickupOtp,
            ewayBillNumber: ewayBillNumber,
          );
      apiStopwatch.stop();
      developer.log(
        'Backend returned pickup OTP status update in ${apiStopwatch.elapsedMilliseconds}ms for tripId=$resolvedTripId',
        name: 'driver.deliveryDetails',
      );
      // Driver switched loads mid-flight — drop the stale snapshot.
      if (!mounted || _tripId != resolvedTripId) {
        return const _PickupSubmitResult.success();
      }
      final data = response['data'];
      final trip = data is Map<String, dynamic>
          ? (data['trip'] is Map<String, dynamic>
                ? data['trip'] as Map<String, dynamic>
                : data)
          : response;
      if (!mounted) return const _PickupSubmitResult.success();

      final updatedStatus = _effectiveTripStatus(
        _normalizeTripStatus(_readString(trip, const ['status', 'rawStatus'])),
        trip,
      );
      final resolvedStatus = updatedStatus.isNotEmpty
          ? updatedStatus
          : 'picked_up';

      _resolvedTripId = _readString(trip, const ['id', 'tripId', 'trip_id']);
      if (_resolvedTripId?.trim().isNotEmpty == true) {
        _setTripSession(
          tripId: _resolvedTripId!,
          bookingId: _bookingId,
          bookingNumber: _readString(trip, const [
            'bookingNumber',
            'booking_number',
          ]),
          status: resolvedStatus,
          paymentStatus: _readString(trip, const [
            'paymentStatus',
            'payment_status',
          ]),
        );
      }

      setState(() {
        _tripRaw = trip;
        _shipment = _shipmentFromTrip(AppLocalizations.of(context)!, trip);
        _tripStatus = resolvedStatus;
        _loadingTrip = false;
        _detailsPanelExpanded = true;
      });
      ref.invalidate(driverDashboardProvider);

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _statusChangeMessageFor(
              AppLocalizations.of(context)!,
              resolvedStatus,
            ),
          ),
          backgroundColor: AppColors.brand,
          duration: const Duration(seconds: 2),
        ),
      );
      developer.log(
        'Pickup OTP confirmation completed. tripId=$_tripId resolvedStatus=$resolvedStatus totalElapsedMs=${stopwatch.elapsedMilliseconds}',
        name: 'driver.deliveryDetails',
      );
      return const _PickupSubmitResult.success();
    } on ApiException catch (error) {
      if (mounted) {
        setState(() => _loadingTrip = false);
      }
      developer.log(
        'Pickup OTP confirmation failed with ApiException after ${stopwatch.elapsedMilliseconds}ms: ${userFacingError(error)}',
        name: 'driver.deliveryDetails',
      );
      // Our cached trip said an E-Way Bill was on file but the server says
      // it's still missing (409) — have the dialog reveal the field.
      if (error.code == 'EWAY_BILL_REQUIRED') {
        return _PickupSubmitResult.error(
          l10n.deliveryDetailsEwayBillRequiredError,
          ewayBillRequired: true,
        );
      }
      return _PickupSubmitResult.error(userFacingError(error));
    } catch (error) {
      if (mounted) {
        setState(() => _loadingTrip = false);
      }
      developer.log(
        'Pickup OTP confirmation failed after ${stopwatch.elapsedMilliseconds}ms: $error',
        name: 'driver.deliveryDetails',
      );
      return _PickupSubmitResult.error(userFacingError(error));
    }
  }

  String? _nextStatusForCurrentTrip() {
    switch (_tripStatus) {
      case 'confirmed':
      case 'assigned':
      case 'accepted':
      case 'active':
      case 'live':
      case 'ongoing':
      case 'started':
      case 'on_route':
      case 'en_route':
      case 'route_to_pickup':
      case 'to_pickup':
        return 'en_route_pickup';
      case 'en_route_pickup':
        return 'picked_up';
      case 'picked_up':
        return 'in_transit';
      case 'in_transit':
        return 'delivered';
      case 'delivered':
      case 'completed':
      case 'paid':
      case 'settled':
      case 'cancelled':
      case 'canceled':
      case 'rejected':
      case 'declined':
        return null;
      default:
        return 'en_route_pickup';
    }
  }

  String _actionLabelForCurrentTrip(AppLocalizations l10n) {
    switch (_tripStatus) {
      case 'confirmed':
      case 'assigned':
      case 'accepted':
      case 'active':
      case 'live':
      case 'ongoing':
      case 'started':
      case 'on_route':
      case 'en_route':
      case 'route_to_pickup':
      case 'to_pickup':
        return l10n.deliveryDetailsStartTripToPickup;
      case 'en_route_pickup':
        return l10n.deliveryDetailsReachedPickup;
      case 'picked_up':
        return l10n.deliveryDetailsStartDelivery;
      case 'in_transit':
        return l10n.deliveryDetailsMarkAsDelivered;
      default:
        return l10n.deliveryDetailsStartTripToPickup;
    }
  }

  String _statusChangeMessageFor(AppLocalizations l10n, String status) {
    switch (status) {
      case 'en_route_pickup':
        return l10n.deliveryDetailsTripStartedHeadingToPickup;
      case 'picked_up':
        return l10n.deliveryDetailsPickupMarkedStartDelivery;
      case 'in_transit':
        return l10n.deliveryDetailsNowInTransit;
      case 'delivered':
        return l10n.deliveryDetailsMarkedAsDelivered;
      default:
        return l10n.tripStatusUpdated;
    }
  }

  List<_TripStop> get _extraStops {
    final rawStops = _tripRaw['stops'];
    if (rawStops is! List) {
      return const [];
    }
    return [
          for (var index = 0; index < rawStops.length; index++)
            if (rawStops[index] is Map)
              _TripStop.fromJson(
                index: index,
                json: (rawStops[index] as Map).cast<String, dynamic>(),
              ),
        ]
        .where((stop) => stop.type == 'loading' || stop.type == 'unloading')
        .toList(growable: false);
  }

  int _pendingStopCount(String type) =>
      _extraStops.where((stop) => stop.type == type && !stop.done).length;

  int _nextActionableStopIndex(String type) {
    final rawStops = _tripRaw['stops'];
    if (rawStops is! List) {
      return -1;
    }
    for (var index = 0; index < rawStops.length; index++) {
      final item = rawStops[index];
      if (item is! Map) continue;
      final stop = _TripStop.fromJson(
        index: index,
        json: item.cast<String, dynamic>(),
      );
      if (stop.type == type && !stop.done) {
        return index;
      }
    }
    return -1;
  }

  String? _statusBlockedByStopsReason(AppLocalizations l10n) {
    if (_tripStatus == 'picked_up') {
      final count = _pendingStopCount('loading');
      if (count > 0) {
        return l10n.deliveryDetailsCompleteLoadingStopsFirst(count);
      }
    }
    if (_tripStatus == 'in_transit') {
      final count = _pendingStopCount('unloading');
      if (count > 0) {
        return l10n.deliveryDetailsCompleteUnloadingStopsFirst(count);
      }
    }
    return null;
  }

  Widget _buildStopsChecklist(BuildContext context) {
    final stops = _extraStops;
    if (stops.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        const Divider(height: 1, thickness: 1, color: AppColors.divider),
        const SizedBox(height: 14),
        Text(
          AppLocalizations.of(context)!.loadingUnloadingStopsTitle,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        for (final stop in stops) ...[
          _TripStopTile(
            stop: stop,
            actionableIndex: _nextActionableStopIndex(stop.type),
            completing: _completingStopIndex == stop.index,
            onComplete: () => unawaited(_completeStop(stop.index)),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  bool get _navHeadingToPickup {
    // Before pickup -> navigate to pickup; after pickup -> navigate to drop.
    return const {
      'confirmed',
      'assigned',
      'accepted',
      'active',
      'live',
      'ongoing',
      'started',
      'on_route',
      'en_route',
      'route_to_pickup',
      'to_pickup',
      'en_route_pickup',
    }.contains(_tripStatus);
  }

  String get _navPickupAddress {
    final fromShipment = _shipment?.fromLocation.trim() ?? '';
    if (fromShipment.isNotEmpty &&
        fromShipment.toLowerCase() != 'pickup location not provided') {
      return fromShipment;
    }
    return _readLocation(_tripRaw, const ['pickup', 'pickupLocation']);
  }

  Widget _buildTripPanel(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isArrivalFlow = _arrivalFlowActive || _showArrivalSwipe;
    final panelTitle = isArrivalFlow
        ? l10n.arrivedTitle
        : l10n.deliveryDetailsOnRoute;
    // Load type instead of a hardcoded "Active" pill — PART for shared
    // loads, FULL otherwise.
    final isPartLoad = _rawIsPartLoad(_tripRaw);
    final panelBadge = isArrivalFlow
        ? l10n.arrivedStatusReady
        : (isPartLoad ? 'PART' : 'FULL');
    final stopBlockReason = _statusBlockedByStopsReason(l10n);
    final panelSubtitle = isArrivalFlow
        ? l10n.deliveryDetailsConfirmDropReached
        : stopBlockReason ?? l10n.deliveryDetailsUseActionToAdvance;

    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOutCubicEmphasized,
      alignment: Alignment.topCenter,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: AppShadows.float,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_siblingTrips.length >= 2)
              _DualTripPager(
                trips: _siblingTrips,
                partKeys: _siblingPartKeys,
                currentIndex: _tripPagerIndex,
                onPageChanged: (index) {
                  if (index < 0 || index >= _siblingTrips.length) return;
                  setState(() => _tripPagerIndex = index);
                  _switchToShipment(_siblingTrips[index]);
                },
              ),
            if (_siblingTrips.length >= 2) const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.deliveryDetailsCurrentStatus,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        panelTitle,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (_shipment?.isExpress == true ||
                          _underMaintenance ||
                          _activeIncident != null) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (_shipment?.isExpress == true)
                              const ExpressBadge(),
                            if (_activeIncident != null)
                              _IncidentReportedPill(
                                breakdown: _activeIncidentIsBreakdown,
                              ),
                            if (_underMaintenance)
                              const _UnderMaintenancePill(),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.brandTint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    panelBadge,
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () {
                    setState(() {
                      _detailsPanelExpanded = !_detailsPanelExpanded;
                    });
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.fillSubtle,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: AnimatedRotation(
                      turns: _detailsPanelExpanded ? 0.0 : 0.5,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeInOutCubicEmphasized,
                      child: const Icon(
                        AppIcons.keyboard_arrow_down_rounded,
                        color: AppColors.textPrimary,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_activeIncident != null &&
                _activeIncidentIsBreakdown &&
                !isArrivalFlow) ...[
              const SizedBox(height: 12),
              _BreakdownStatusBanner(
                incident: _activeIncident!,
                onFindMechanic: () => _openNearbyMechanics(roadside: true),
              ),
            ],
            if (_canToggleMaintenance && !isArrivalFlow) ...[
              const SizedBox(height: 12),
              _MaintenanceRow(
                underMaintenance: _underMaintenance,
                since: _maintenanceSince,
                busy: _togglingMaintenance,
                onChanged: (value) => unawaited(_onMaintenanceToggle(value)),
                onFindTechnician: () => showFindTechnicianSheet(context),
              ),
            ],
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              reverseDuration: const Duration(milliseconds: 220),
              curve: Curves.easeInOutCubicEmphasized,
              alignment: Alignment.topCenter,
              child: _detailsPanelExpanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 14),
                        const Divider(
                          height: 1,
                          thickness: 1,
                          color: AppColors.divider,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          panelSubtitle,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: AppColors.textSecondary,
                                height: 1.4,
                              ),
                        ),
                        if (isArrivalFlow) ...[
                          const SizedBox(height: 16),
                          SlideToConfirm(
                            enabled: !_loadingTrip && !_confirmingArrival,
                            label: _confirmingArrival
                                ? AppLocalizations.of(context)!.confirming
                                : AppLocalizations.of(context)!.slideToDeliver,
                            onConfirmed: () => unawaited(_confirmArrival()),
                          ),
                        ] else ...[
                          const SizedBox(height: 12),
                          _DetailRow(
                            label: AppLocalizations.of(context)!.customer,
                            value: _customerName,
                          ),
                          const SizedBox(height: 10),
                          _DetailRow(
                            label: AppLocalizations.of(context)!.phone,
                            value: _customerPhone.isNotEmpty
                                ? _customerPhone
                                : '—',
                          ),
                          const SizedBox(height: 10),
                          _DetailRow(
                            label: AppLocalizations.of(context)!.address,
                            value: _dropLocation,
                          ),
                          if (_readDouble(_tripRaw, const [
                                'haltingGraceHours',
                                'halting_grace_hours',
                              ]) !=
                              null) ...[
                            const SizedBox(height: 14),
                            _buildHaltingTimer(),
                          ],
                          if (_readDouble(_tripRaw, const [
                                    'expectedDeliveryHours',
                                    'expected_delivery_hours',
                                  ]) !=
                                  null ||
                              (_readDouble(_tripRaw, const [
                                        'slaOverageCharge',
                                        'sla_overage_charge',
                                      ]) ??
                                      0) >
                                  0) ...[
                            const SizedBox(height: 10),
                            _DeliverySlaCard(
                              expectedHours: _readDouble(_tripRaw, const [
                                'expectedDeliveryHours',
                                'expected_delivery_hours',
                              ]),
                              overageHours:
                                  _readDouble(_tripRaw, const [
                                    'slaOverageHours',
                                    'sla_overage_hours',
                                  ]) ??
                                  0,
                              overageCharge:
                                  _readDouble(_tripRaw, const [
                                    'slaOverageCharge',
                                    'sla_overage_charge',
                                  ]) ??
                                  0,
                            ),
                          ],
                          _buildStopsChecklist(context),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton(
                              onPressed:
                                  _loadingTrip ||
                                      _confirmingArrival ||
                                      _tripId.isEmpty ||
                                      stopBlockReason != null
                                  ? null
                                  : () {
                                      developer.log(
                                        'Primary trip button pressed. tripId=$_tripId tripStatus=$_tripStatus',
                                        name: 'driver.deliveryDetails',
                                      );
                                      if (_tripStatus == 'in_transit') {
                                        setState(() {
                                          _arrivalFlowActive = true;
                                          _showArrivalSwipe = true;
                                          _detailsPanelExpanded = true;
                                        });
                                        return;
                                      }
                                      unawaited(_advanceTripStatus());
                                    },
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.brand,
                                disabledBackgroundColor: AppColors.fillSubtle,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                _loadingTrip
                                    ? l10n.deliveryDetailsLoadingEllipsis
                                    : _tripId.isEmpty
                                    ? l10n.deliveryDetailsSyncingTrip
                                    : _actionLabelForCurrentTrip(l10n),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          // Web `MyTrip.jsx` parity: back out before starting
                          // (only while still `confirmed`). Frees the trip
                          // for broker reassignment.
                          if (_tripStatus == 'confirmed' &&
                              !_loadingTrip &&
                              _tripId.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: TextButton(
                                onPressed: _decliningTrip
                                    ? null
                                    : _confirmDeclineTrip,
                                child: Text(
                                  _decliningTrip
                                      ? l10n.deliveryDetailsDecliningEllipsis
                                      : l10n.declineTrip,
                                  style: const TextStyle(
                                    color: AppColors.dangerText,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeclineTrip() async {
    if (_decliningTrip || _tripId.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(AppLocalizations.of(context)!.declineThisTrip),
        content: Text(AppLocalizations.of(context)!.declineTripDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppLocalizations.of(context)!.keepTrip),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerText,
            ),
            child: Text(AppLocalizations.of(context)!.declineTrip),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.signInAgainToContinue),
        ),
      );
      return;
    }
    setState(() => _decliningTrip = true);
    try {
      developer.log(
        'Declining trip. tripId=$_tripId status=$_tripStatus',
        name: 'driver.deliveryDetails',
      );
      await ref
          .read(apiClientProvider)
          .declineTrip(
            accessToken: session.tokens.accessToken,
            tripId: _tripId,
          );
      if (!mounted) return;
      ref.invalidate(driverDashboardProvider);
      // Part-truck: another load may still be active — stay on tracking and
      // switch to it instead of dropping to home. Home redirect only when
      // no active trips remain (full-truck case / last load declined).
      final declinedTripId = _tripId;
      final declinedBookingId = _bookingId;
      try {
        final activeResponse = await ref
            .read(apiClientProvider)
            .getActiveTrip(accessToken: session.tokens.accessToken);
        // Match on trip + booking refs (not raw trip-id equality): the
        // server can echo the just-declined trip with a different id shape,
        // which previously looked like a "remaining" load and stranded a
        // single part-truck decline on tracking instead of home.
        final remaining = extractAllActiveTrips(activeResponse)
            .where(
              (trip) => !tripMatchesContext(
                trip,
                bookingId: declinedBookingId,
                tripId: declinedTripId,
              ),
            )
            .toList();
        final nextTripId = remaining.isNotEmpty
            ? extractTripId(remaining.first)
            : '';
        if (remaining.isNotEmpty && nextTripId.isNotEmpty && mounted) {
          ref.read(driverActiveTripIdProvider.notifier).state = nextTripId;
          setState(() {
            _resolvedTripId = nextTripId;
            _resolvedBookingId = null;
            _loadingTrip = true;
            _arrivalFlowActive = false;
            _showArrivalSwipe = false;
            _completingStopIndex = null;
          });
          _setTripSession(tripId: nextTripId);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.tripDeclined)),
          );
          unawaited(_loadTrip());
          unawaited(_loadSiblingTrips());
          return;
        }
      } catch (_) {
        // Best-effort — fall through to the home redirect.
      }
      if (!mounted) return;
      ref.read(driverActiveTripIdProvider.notifier).state = null;
      ref.read(driverTripSessionProvider.notifier).state = null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.tripDeclined)),
      );
      context.go('/driver/home');
    } on ApiException catch (error) {
      if (!mounted) return;
      developer.log(
        'Decline trip failed. tripId=$_tripId message=${userFacingError(error)}',
        name: 'driver.deliveryDetails',
      );
      // The button only shows while locally `confirmed` — a 409 means the
      // local snapshot was stale (trip already started). Reload so the UI
      // reflects the real status instead of a dead button.
      if ((error.statusCode == 409 ||
              error.message.toLowerCase().contains('already')) &&
          mounted) {
        unawaited(_loadTrip());
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } finally {
      if (mounted) setState(() => _decliningTrip = false);
    }
  }

  Future<void> _confirmArrival() async {
    final l10n = AppLocalizations.of(context)!;
    if (_confirmingArrival) return;
    final messenger = ScaffoldMessenger.of(context);
    final stopwatch = Stopwatch()..start();
    developer.log(
      'Confirm arrival started. tripId=$_tripId loadingTrip=$_loadingTrip',
      name: 'driver.deliveryDetails',
    );
    if (_tripId.isEmpty) {
      developer.log(
        'Trip id missing before confirm arrival, reloading trip first.',
        name: 'driver.deliveryDetails',
      );
      await _loadTrip();
      if (!mounted || _tripId.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.tripStillSyncing)));
        return;
      }
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.signInAgainToContinue)));
      return;
    }

    if (!mounted) return;
    setState(() => _confirmingArrival = true);

    // Fire-and-forget: confirming arrival must not wait on a satellite fix.
    _publishLocationInBackground();

    // Single arrival only: the completion wizard owns the one
    // delivered-status confirmation (its arrived step). Marking it here too
    // forced drivers to confirm arrival twice, and any backend lag between
    // the two calls made the second tap mandatory instead of redundant.
    developer.log(
      'Opening delivery completion flow (arrival is confirmed once, inside the wizard). tripId=$_tripId',
      name: 'driver.deliveryDetails',
    );
    if (!mounted) return;
    ref.invalidate(driverDashboardProvider);
    developer.log(
      'Navigating to delivery completion flow. tripId=$_tripId totalElapsedMs=${stopwatch.elapsedMilliseconds}',
      name: 'driver.deliveryDetails',
    );
    // Single-screen wizard (web `DeliveryCompletionFlow` parity): arrival,
    // POD upload, payment and client-approval waiting all stay on one
    // screen derived from server state — no route-hopping.
    context.go('/driver/complete/$_tripId');
    if (mounted) setState(() => _confirmingArrival = false);
  }

  String _readString(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return '';
    for (final key in keys) {
      final value = json[key];
      if (value == null) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty && text.toLowerCase() != 'null') {
        return text;
      }
    }
    return '';
  }

  String _readLocation(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return '';
    for (final key in keys) {
      final value = json[key];
      if (value is Map<String, dynamic>) {
        final nested = _readString(value, const [
          'location',
          'address',
          'name',
        ]);
        if (nested.isNotEmpty) return nested;
      }
      final text = value?.toString().trim();
      if (text != null && text.isNotEmpty && text.toLowerCase() != 'null') {
        return text;
      }
    }
    return '';
  }

  double? _readDouble(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return null;
    for (final key in keys) {
      final value = json[key];
      if (value is num) {
        return value.toDouble();
      }
      final parsed = double.tryParse(value?.toString().trim() ?? '');
      if (parsed != null) {
        return parsed;
      }
    }
    return null;
  }

  int? _readInt(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return null;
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

  bool _readBool(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return false;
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

  DateTime? _readDateTime(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return null;
    for (final key in keys) {
      final value = json[key];
      if (value is DateTime) {
        return value.toLocal();
      }
      final text = value?.toString().trim();
      if (text == null || text.isEmpty || text.toLowerCase() == 'null') {
        continue;
      }
      final parsed = DateTime.tryParse(text);
      if (parsed != null) {
        return parsed.toLocal();
      }
    }
    return null;
  }

  Map<String, dynamic> _readMap(Map<String, dynamic>? json, List<String> keys) {
    if (json == null) return const <String, dynamic>{};
    for (final key in keys) {
      final value = json[key];
      if (value is Map<String, dynamic>) {
        return value;
      }
      if (value is Map) {
        return value.cast<String, dynamic>();
      }
    }
    return const <String, dynamic>{};
  }

  TrackingDemoShipment? _shipmentFromTrip(
    AppLocalizations l10n,
    Map<String, dynamic> trip,
  ) {
    final pickup = _readMap(trip, const ['pickup', 'pickupLocation']);
    final drop = _readMap(trip, const ['drop', 'dropoffLocation']);
    final currentLocation = _readMap(trip, const [
      'currentLocation',
      'liveLocation',
      'truckLocation',
    ]);
    final bookingNumber = _readString(trip, const [
      'bookingNumber',
      'booking_number',
    ]);
    final id = _readString(trip, const ['id', 'tripId', 'trip_id']);
    final booking = _readMap(trip, const ['booking']);
    final bookingId =
        _readString(trip, const ['bookingId', 'booking_id']).isNotEmpty
        ? _readString(trip, const ['bookingId', 'booking_id'])
        : _readString(booking, const ['id', 'bookingId', 'booking_id']);
    final status = _readString(trip, const [
      'status',
      'rawStatus',
    ]).trim().toLowerCase();
    final pickupLocation = _readLocation(trip, const [
      'pickup',
      'pickupLocation',
    ]);
    final dropLocation = _readLocation(trip, const ['drop', 'dropoffLocation']);

    if (pickup.isEmpty &&
        drop.isEmpty &&
        currentLocation.isEmpty &&
        bookingNumber.isEmpty &&
        id.isEmpty) {
      return null;
    }

    return TrackingDemoShipment(
      packageName: bookingNumber.isNotEmpty
          ? bookingNumber
          : l10n.deliveryDetailsTripFallbackLabel,
      trackingId: bookingNumber.isNotEmpty ? bookingNumber : id,
      fromLocation: pickupLocation.isNotEmpty
          ? pickupLocation
          : 'Pickup location not provided',
      toLocation: dropLocation.isNotEmpty
          ? dropLocation
          : 'Drop location not provided',
      status: status.isEmpty ? 'Confirmed' : _titleCase(status),
      customerName: _readString(trip, const ['clientName', 'customerName']),
      weight:
          _readString(trip, const [
            'weight',
            'cargoWeight',
            'cargo_weight',
          ]).isNotEmpty
          ? _readString(trip, const ['weight', 'cargoWeight', 'cargo_weight'])
          : 'N/A',
      timeline: const [],
      amount: _readDouble(trip, const ['earnings', 'amount', 'price']) ?? 0,
      paymentStatus:
          _readString(trip, const [
            'paymentStatus',
            'payment_status',
          ]).isNotEmpty
          ? _readString(trip, const ['paymentStatus', 'payment_status'])
          : 'pending',
      pickupLat:
          _readDouble(pickup, const ['lat', 'latitude']) ??
          _readDouble(trip, const ['pickupLat', 'pickup_lat']),
      pickupLng:
          _readDouble(pickup, const ['lng', 'longitude']) ??
          _readDouble(trip, const ['pickupLng', 'pickup_lng']),
      dropLat:
          _readDouble(drop, const ['lat', 'latitude']) ??
          _readDouble(trip, const ['dropLat', 'drop_lat']),
      dropLng:
          _readDouble(drop, const ['lng', 'longitude']) ??
          _readDouble(trip, const ['dropLng', 'drop_lng']),
      liveLat:
          _readDouble(currentLocation, const ['lat', 'latitude']) ??
          _readDouble(trip, const ['currentLat', 'current_lat']),
      liveLng:
          _readDouble(currentLocation, const ['lng', 'longitude']) ??
          _readDouble(trip, const ['currentLng', 'current_lng']),
      isExpress: _readBool(trip, const ['isExpress', 'is_express']),
      expectedDeliveryHours: _readDouble(trip, const [
        'expectedDeliveryHours',
        'expected_delivery_hours',
      ]),
      estimatedDeliveryDate: _readDateTime(trip, const [
        'estimatedDeliveryDate',
        'estimated_delivery_date',
      ]),
      estimatedDeliveryDays: _readInt(trip, const [
        'estimatedDeliveryDays',
        'estimated_delivery_days',
      ]),
      slaOverageHours:
          _readDouble(trip, const ['slaOverageHours', 'sla_overage_hours']) ??
          0,
      slaOverageCharge:
          _readDouble(trip, const ['slaOverageCharge', 'sla_overage_charge']) ??
          0,
      tripId: id.isNotEmpty ? id : null,
      bookingId: bookingId.isNotEmpty ? bookingId : null,
      bookingStatus: status,
      stops: tripRouteStopsFromSource(trip),
    );
  }

  String _normalizeTripStatus(String status) {
    final normalized = status.trim().toLowerCase();
    if (normalized.isEmpty) {
      return '';
    }
    final underscored = normalized.replaceAll(RegExp(r'[\s-]+'), '_');
    // Truck-level alias: a trip row can sit at `on_trip` while delivery
    // state lives on the booking. Without this alias the action switches
    // below fall into `default:` and show stale pickup actions ("Start
    // trip to pickup") on an already-delivered trip.
    if (underscored == 'on_trip' || underscored == 'ontrip') {
      return 'in_transit';
    }
    return underscored;
  }

  static bool _isDeliveredFamily(String status) {
    return const {
      'delivered',
      'completed',
      'paid',
      'settled',
    }.contains(status.trim().toLowerCase());
  }

  /// Booking status is authoritative for delivery: if the booking says
  /// delivered (or beyond) the effective trip status is at least
  /// `delivered`, no matter what the trip row itself carries. Fixes the
  /// delivered-pill-but-pickup-buttons mismatch after relogin.
  String _effectiveTripStatus(String tripStatus, Map<String, dynamic> trip) {
    final booking = _readMap(trip, const ['booking']);
    final bookingStatus = _normalizeTripStatus(
      _readString(trip, const ['bookingStatus', 'booking_status']).isNotEmpty
          ? _readString(trip, const ['bookingStatus', 'booking_status'])
          : _readString(booking, const ['status', 'rawStatus']),
    );
    if (_isDeliveredFamily(bookingStatus) &&
        _tripStatusRank(tripStatus) < _tripStatusRank('delivered')) {
      return 'delivered';
    }
    return tripStatus;
  }

  /// Forward-only rank of the trip lifecycle. Used to ignore stale snapshots
  /// (socket echo / lagging refetch) that would otherwise drag a confirmed
  /// status backwards — e.g. back to pre-pickup, re-popping the OTP dialog
  /// after a successful verify.
  static int _tripStatusRank(String status) {
    switch (status) {
      case 'confirmed':
      case 'assigned':
        return 0;
      case 'en_route_pickup':
      case 'en_route':
        return 1;
      case 'picked_up':
        return 2;
      case 'in_transit':
        return 3;
      case 'delivered':
        return 4;
      case 'completed':
      case 'paid':
      case 'settled':
        return 5;
      default:
        return 0;
    }
  }

  static bool _isDeadEndTripStatus(String status) {
    return const {
      'cancelled',
      'canceled',
      'rejected',
      'declined',
    }.contains(status);
  }

  /// Whether an incoming status snapshot may overwrite the current one.
  /// Empty snapshots never win; cancel/reject always applies; a dead-end
  /// state is never left; everything else must move forward (or stay).
  static bool _mayApplyTripStatus(String current, String incoming) {
    if (incoming.isEmpty) return false;
    if (current.isEmpty || incoming == current) return true;
    if (_isDeadEndTripStatus(incoming)) return true;
    if (_isDeadEndTripStatus(current)) return false;
    return _tripStatusRank(incoming) >= _tripStatusRank(current);
  }

  Widget _buildHaltingTimer() {
    return HaltingTimerCard(
      status: _tripStatus,
      startedAt: _readDateTime(_tripRaw, const [
        'startedAt',
        'started_at',
        'tripStartedAt',
        'trip_started_at',
      ]),
      haltingGraceHours: _readDouble(_tripRaw, const [
        'haltingGraceHours',
        'halting_grace_hours',
      ]),
      haltingRatePerHour: _readDouble(_tripRaw, const [
        'haltingRatePerHour',
        'halting_rate_per_hour',
      ]),
      haltingHours:
          _readDouble(_tripRaw, const ['haltingHours', 'halting_hours']) ?? 0,
      haltingCharge:
          _readDouble(_tripRaw, const ['haltingCharge', 'halting_charge']) ?? 0,
      showNotStarted: true,
      showLiveChargeEstimate: true,
    );
  }

  String _titleCase(String value) {
    return value
        .split(RegExp(r'[_\s-]+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1).toLowerCase())
        .join(' ');
  }

  Future<void> _openMapsFromMenu() async {
    final messenger = ScaffoldMessenger.of(context);
    final granted = await DriverExternalNavigationService.hasBubblePermission();
    if (!mounted) return;

    if (granted) {
      await _openMapsDirect();
      return;
    }

    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(AppLocalizations.of(context)!.allowDisplayOverApps),
        content: Text(AppLocalizations.of(context)!.allowDisplayOverAppsText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppLocalizations.of(context)!.skip),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(AppLocalizations.of(context)!.openSettings),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (proceed != true) {
      // Skip -> open Maps without the bubble.
      await _openMapsDirect();
      return;
    }
    _awaitingOverlayPermission = true;
    final opened =
        await DriverExternalNavigationService.requestBubblePermission();
    if (!mounted) return;
    if (!opened) {
      _awaitingOverlayPermission = false;
      messenger.showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.couldNotOpenSettings),
          duration: const Duration(seconds: 4),
        ),
      );
    }
    // Return from Settings -> didChangeAppLifecycleState continues.
  }

  /// Shows the bubble (when permitted) and launches Google Maps. The bubble
  /// is shown BEFORE leaving the app because some devices block overlays
  /// that are added while the app is already in the background.
  Future<void> _openMapsDirect() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    var bubbleShown = false;
    if (await DriverExternalNavigationService.hasBubblePermission()) {
      bubbleShown = await DriverExternalNavigationService.showBubble();
      if (!mounted) return;
      if (!bubbleShown) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.couldNotShowFloatingButton,
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
    final error = await DriverExternalNavigationService.openDriverNavigation(
      pickupLat: _shipment?.pickupLat,
      pickupLng: _shipment?.pickupLng,
      pickupAddress: _navPickupAddress,
      dropLat: _shipment?.dropLat,
      dropLng: _shipment?.dropLng,
      dropAddress: _dropLocation,
      liveLat: _shipment?.liveLat,
      liveLng: _shipment?.liveLng,
      headingToPickup: _navHeadingToPickup,
      l10n: l10n,
    );
    if (!mounted) return;
    if (error != null) {
      await DriverExternalNavigationService.hideBubble();
      messenger.showSnackBar(SnackBar(content: Text(error)));
    } else if (bubbleShown) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.tapBubbleToReturn),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _showEmergencyAssistance(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 460),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.dangerFill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          AppIcons.shield_outlined,
                          color: AppColors.dangerIcon,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          AppLocalizations.of(
                            sheetContext,
                          )!.deliveryDetailsEmergencyAssistance,
                          style: Theme.of(sheetContext).textTheme.titleLarge
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(AppIcons.close_rounded),
                        color: AppColors.textTertiary,
                        tooltip: AppLocalizations.of(sheetContext)!.close,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _EmergencyAssistanceTile(
                    backgroundColor: AppColors.brandTint,
                    iconColor: AppColors.brand,
                    icon: AppIcons.navigation_rounded,
                    title: _navHeadingToPickup
                        ? AppLocalizations.of(
                            sheetContext,
                          )!.deliveryDetailsOpenPickupInMaps
                        : AppLocalizations.of(
                            sheetContext,
                          )!.deliveryDetailsOpenDropInMaps,
                    subtitle: _navHeadingToPickup
                        ? (_navPickupAddress.isEmpty
                              ? AppLocalizations.of(
                                  sheetContext,
                                )!.deliveryDetailsNavigateToPickup
                              : _navPickupAddress)
                        : (_dropLocation.isEmpty
                              ? AppLocalizations.of(context)!.navigateToDrop
                              : _dropLocation),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(_openMapsFromMenu());
                    },
                  ),
                  const SizedBox(height: 10),
                  _EmergencyAssistanceTile(
                    backgroundColor: AppColors.dangerFill,
                    iconColor: AppColors.dangerIcon,
                    icon: AppIcons.local_police_rounded,
                    title: AppLocalizations.of(context)!.callPolice,
                    subtitle: AppLocalizations.of(context)!.emergency112,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            AppLocalizations.of(context)!.callingPoliceSoon,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _EmergencyAssistanceTile(
                    backgroundColor: AppColors.dangerFill,
                    iconColor: AppColors.dangerIcon,
                    icon: AppIcons.local_hospital_rounded,
                    title: AppLocalizations.of(context)!.callAmbulance,
                    subtitle: AppLocalizations.of(context)!.emergency108,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            AppLocalizations.of(context)!.callingAmbulanceSoon,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _EmergencyAssistanceTile(
                    backgroundColor: AppColors.brandTint,
                    iconColor: AppColors.brand,
                    icon: AppIcons.call_rounded,
                    title: AppLocalizations.of(context)!.callBroker,
                    subtitle: '9000000003',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            AppLocalizations.of(context)!.callingBrokerSoon,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _EmergencyAssistanceTile(
                    backgroundColor: AppColors.warningFill,
                    iconColor: AppColors.warningText,
                    icon: AppIcons.report_outlined,
                    title: AppLocalizations.of(
                      context,
                    )!.reportIncidentToSupport,
                    subtitle: AppLocalizations.of(
                      context,
                    )!.notifySupportImmediately,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _showIncidentReport(context, _tripId);
                    },
                  ),
                  const SizedBox(height: 10),
                  _EmergencyAssistanceTile(
                    backgroundColor: AppColors.brandTint,
                    iconColor: AppColors.brand,
                    icon: AppIcons.build_circle_outlined,
                    title: AppLocalizations.of(context)!.viewMechanicStatus,
                    subtitle: AppLocalizations.of(context)!.seeRepairProgress,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _showMechanicStatus(context, _tripId);
                    },
                  ),
                  const SizedBox(height: 10),
                  _EmergencyAssistanceTile(
                    backgroundColor: AppColors.warningFill,
                    iconColor: AppColors.warningText,
                    icon: AppIcons.build_rounded,
                    title: 'Find a Mechanic Nearby',
                    subtitle: 'Repair workshops around your location',
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _openNearbyMechanics();
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showIncidentReport(BuildContext context, String tripId) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return _IncidentReportDialog(parentContext: context, tripId: tripId);
      },
    );
    if (mounted) unawaited(_loadActiveIncident(force: true));
  }

  Future<void> _showMechanicStatus(BuildContext context, String tripId) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.signInAgainToViewMechanicStatus,
          ),
        ),
      );
      return;
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return _MechanicStatusDialog(
          tripId: tripId,
          accessToken: session.tokens.accessToken,
        );
      },
    );
  }

  Future<void> _openChat() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final bookingId = _bookingId.isNotEmpty
        ? _bookingId
        : (_shipment?.bookingId ?? '').trim();
    if (session == null || bookingId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.chatUnavailableForTrip),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _DriverBookingChatSheet(
        bookingId: bookingId,
        accessToken: session.tokens.accessToken,
        currentUserId: session.user.id,
      ),
    );
  }

  Future<void> _callCustomer() async {
    final number = _customerPhone.trim();
    if (number.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.customerPhoneUnavailable),
        ),
      );
      return;
    }
    final launched = await launchUrl(
      Uri.parse('tel:$number'),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.couldNotOpenPhoneApp),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(partLoadActiveTripsRefreshSignalProvider, (previous, next) {
      if (previous == next) return;
      ref.invalidate(driverDashboardProvider);
      unawaited(_loadSiblingTrips());
    });
    final requestsAsync = ref.watch(driverRequestFeedProvider);
    _maybeShowIncomingRequestSheet(requestsAsync.valueOrNull);
    ref.listen<AsyncValue<List<DriverRequestItem>>>(driverRequestFeedProvider, (
      previous,
      next,
    ) {
      _maybeShowIncomingRequestSheet(next.valueOrNull);
    });
    final assignedTruck = ref
        .watch(driverDashboardProvider)
        .valueOrNull
        ?.assignedTruck;
    final partTruckMode = _readTruckBool(assignedTruck, const [
      'partTruckMode',
      'part_truck_mode',
    ]);
    final serverAcceptingLoads = _readTruckBool(assignedTruck, const [
      'acceptingLoads',
      'accepting_loads',
    ]);
    if (_optimisticAcceptingLoads != null &&
        _optimisticAcceptingLoads == serverAcceptingLoads) {
      _optimisticAcceptingLoads = null;
    }
    final acceptingLoads = _optimisticAcceptingLoads ?? serverAcceptingLoads;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _shipment == null
              ? const _DriverDeliveryMapBackdrop()
              : TrackingRouteMapView(shipment: _shipment!, liveMode: true),
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.20),
                    Colors.transparent,
                    Colors.white.withValues(alpha: 0.66),
                  ],
                  stops: const [0.0, 0.40, 1.0],
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _FloatingRoundButton(
                    icon: AppIcons.arrow_back_rounded,
                    onTap: () {
                      if (context.canPop()) {
                        context.pop();
                        return;
                      }
                      context.go('/driver/active');
                    },
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(top: 2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            AppIcons.receipt_long_rounded,
                            size: 14,
                            color: AppColors.brand,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _tripId.isNotEmpty ? _tripId : _bookingId,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _FloatingRoundButton(
                    icon: AppIcons.call_rounded,
                    onTap: _callCustomer,
                    highlight: true,
                  ),
                  const SizedBox(width: 8),
                  _FloatingRoundButton(
                    icon: AppIcons.chat_bubble_outline_rounded,
                    onTap: _openChat,
                    highlight: true,
                  ),
                  const SizedBox(width: 8),
                  _FloatingRoundButton(
                    icon: AppIcons.more_vert_rounded,
                    onTap: () => _showEmergencyAssistance(context),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 60, left: 14),
                child: Tooltip(
                  message: 'Find a Mechanic Nearby',
                  child: _FloatingRoundButton(
                    icon: AppIcons.build_rounded,
                    onTap: _openNearbyMechanics,
                    highlight: true,
                  ),
                ),
              ),
            ),
          ),
          if (partTruckMode)
            SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 60, right: 14),
                  child: _TruckFullActionButton(
                    acceptingLoads: acceptingLoads,
                    busy: _togglingAcceptingLoads,
                    onPressed: () => _toggleAcceptingLoads(assignedTruck),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 14 + bottomInset,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _buildTripPanel(context),
            ),
          ),
        ],
      ),
    );
  }

  bool _isCurrentShipment(TrackingDemoShipment shipment) {
    final currentTripId = _resolvedTripId?.trim().isNotEmpty == true
        ? _resolvedTripId!.trim()
        : _tripId.trim();
    final currentBookingId = _bookingId.trim();
    final tripId = (shipment.tripId ?? '').trim();
    final bookingId = (shipment.bookingId ?? '').trim();
    if (currentTripId.isNotEmpty &&
        (tripId == currentTripId || bookingId == currentTripId)) {
      return true;
    }
    return currentBookingId.isNotEmpty &&
        (tripId == currentBookingId || bookingId == currentBookingId);
  }

  /// Index of the viewed load inside [_siblingTrips] (part first).
  int _dualTripIndex() {
    for (var i = 0; i < _siblingTrips.length; i++) {
      if (_isCurrentShipment(_siblingTrips[i])) return i;
    }
    return 0;
  }
}

class _TruckFullActionButton extends StatelessWidget {
  const _TruckFullActionButton({
    required this.acceptingLoads,
    required this.busy,
    required this.onPressed,
  });

  final bool acceptingLoads;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: OutlinedButton.icon(
        // Never block on sync — optimistic state already flipped.
        onPressed: onPressed,
        icon: busy
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                acceptingLoads
                    ? AppIcons.inventory_2_rounded
                    : AppIcons.package_plus_rounded,
                size: 16,
              ),
        label: Text(
          acceptingLoads ? 'Mark Truck as Full' : 'Accept More Loads',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: acceptingLoads
              ? AppColors.textPrimary
              : Colors.white,
          backgroundColor: acceptingLoads
              ? Colors.white.withValues(alpha: 0.96)
              : AppColors.dangerIcon,
          side: BorderSide(
            color: acceptingLoads ? AppColors.divider : AppColors.dangerIcon,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _IncomingDriverRequestSheet extends StatelessWidget {
  const _IncomingDriverRequestSheet({
    required this.request,
    required this.onOpen,
  });

  final DriverRequestItem request;
  final VoidCallback onOpen;

  String _tons(double value) =>
      '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}t';

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final amount = request.amount > 0
        ? 'Rs ${request.amount.toStringAsFixed(request.amount % 1 == 0 ? 0 : 2)}'
        : 'New request';
    final metrics = <String>[
      if (request.weight.isNotEmpty) 'Load ${request.weight}',
      if (request.truckCapacityTons != null)
        'Capacity ${_tons(request.truckCapacityTons!)}',
      if (request.truckSpareTons != null)
        'Spare ${_tons(request.truckSpareTons!)}',
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, 14 + bottomInset),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: AppShadows.float,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      request.isPartLoad
                          ? 'New Part Truck Request'
                          : 'New Delivery Request',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brandTint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      amount,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.brand,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (request.isPartLoad) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFFDF6),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFB9E8D0)),
                    ),
                    child: Text(
                      'Part Truck',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF167247),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _IncomingRouteLine(
                icon: AppIcons.radio_button_checked_rounded,
                color: AppColors.brand,
                label: 'Pickup',
                value: request.pickup.isEmpty ? 'Pickup' : request.pickup,
              ),
              const SizedBox(height: 10),
              _IncomingRouteLine(
                icon: AppIcons.location_on_rounded,
                color: AppColors.dangerIcon,
                label: 'Drop',
                value: request.drop.isEmpty ? 'Drop' : request.drop,
              ),
              if (metrics.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  metrics.join(' / '),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Later'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: onOpen,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Open Request'),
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
}

class _IncomingRouteLine extends StatelessWidget {
  const _IncomingRouteLine({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textTertiary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Slim load switcher fused into the single bottom dialog — one segmented
/// strip, no card-in-card. Tap a load to switch; a horizontal swipe on the
/// strip does the same. Labels come from the real part-load flag per trip,
/// so a second full load never mislabels as "Part".
/// Scales to 6–7+ loads: fixed-width pills in a horizontal scroll view that
/// auto-scrolls to the selected load, instead of squeezing N pills into one
/// row.
class _DualTripPager extends StatefulWidget {
  const _DualTripPager({
    required this.trips,
    required this.partKeys,
    required this.currentIndex,
    required this.onPageChanged,
  });

  final List<TrackingDemoShipment> trips;
  final Set<String> partKeys;
  final int currentIndex;
  final ValueChanged<int> onPageChanged;

  @override
  State<_DualTripPager> createState() => _DualTripPagerState();
}

class _DualTripPagerState extends State<_DualTripPager> {
  static const double _pillWidth = 158;
  static const double _pillGap = 4;
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
  }

  @override
  void didUpdateWidget(covariant _DualTripPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex ||
        oldWidget.trips.length != widget.trips.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCurrent());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String _pagerKey(TrackingDemoShipment trip) {
    final tripId = (trip.tripId ?? '').trim();
    if (tripId.isNotEmpty) return tripId;
    return (trip.bookingId ?? '').trim();
  }

  void _step(int delta) {
    final next = (widget.currentIndex + delta).clamp(
      0,
      widget.trips.length - 1,
    );
    if (next != widget.currentIndex) widget.onPageChanged(next);
  }

  void _scrollToCurrent() {
    if (!_scrollController.hasClients || widget.trips.isEmpty) return;
    final maxOffset = _scrollController.position.maxScrollExtent;
    final target = (widget.currentIndex * (_pillWidth + _pillGap) - 40).clamp(
      0.0,
      maxOffset,
    );
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.trips.length} loads • swipe or tap to switch',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.textTertiary,
            fontWeight: FontWeight.w700,
            fontSize: 10.5,
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity < -200) {
              _step(1);
            } else if (velocity > 200) {
              _step(-1);
            }
          },
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.fillSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.divider),
            ),
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < widget.trips.length; i++) ...[
                    if (i > 0) const SizedBox(width: _pillGap),
                    SizedBox(
                      width: _pillWidth,
                      child: _LoadPill(
                        label: 'Load ${i + 1}',
                        typeLabel:
                            widget.partKeys.contains(_pagerKey(widget.trips[i]))
                            ? 'Part'
                            : 'Full',
                        route:
                            '${widget.trips[i].fromLocation} → ${widget.trips[i].toLocation}',
                        selected: i == widget.currentIndex,
                        onTap: i == widget.currentIndex
                            ? null
                            : () => widget.onPageChanged(i),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LoadPill extends StatelessWidget {
  const _LoadPill({
    required this.label,
    required this.typeLabel,
    required this.route,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String typeLabel;
  final String route;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPart = typeLabel == 'Part';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.brand : Colors.transparent,
            width: 1.2,
          ),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isPart ? AppColors.brand : AppColors.textTertiary,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$label • $typeLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      height: 1.15,
                    ),
                  ),
                  Text(
                    route,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                      fontWeight: FontWeight.w600,
                      fontSize: 10.5,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                AppIcons.check_circle_rounded,
                size: 14,
                color: AppColors.brand,
              ),
          ],
        ),
      ),
    );
  }
}

/// "Breakdown Reported" / "Issue Reported" pill for an unresolved incident.
class _IncidentReportedPill extends StatelessWidget {
  const _IncidentReportedPill({required this.breakdown});

  final bool breakdown;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.dangerFill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.dangerBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            AppIcons.report_outlined,
            size: 12,
            color: AppColors.dangerText,
          ),
          const SizedBox(width: 4),
          Text(
            breakdown ? l10n.breakdownReported : l10n.issueReported,
            style: const TextStyle(
              color: AppColors.dangerText,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown once a breakdown incident is reported (until it's resolved):
/// mechanic-request progress plus a "Find a mechanic near me" link.
class _BreakdownStatusBanner extends StatelessWidget {
  const _BreakdownStatusBanner({
    required this.incident,
    required this.onFindMechanic,
  });

  final Map<String, dynamic> incident;
  final VoidCallback onFindMechanic;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mechanic = incident['mechanicRequest'];
    final mechanicMap = mechanic is Map ? mechanic : const {};
    final status = (mechanicMap['status'] ?? '').toString().toLowerCase();
    final mechanicName = (mechanicMap['mechanicName'] ?? '').toString().trim();
    final statusText = switch (status) {
      'mechanic_assigned' =>
        mechanicName.isEmpty
            ? l10n.breakdownMechanicAssigned
            : l10n.breakdownMechanicAssignedNamed(mechanicName),
      'in_progress' => l10n.breakdownRepairInProgress,
      _ => l10n.breakdownBrokerArranging,
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: AppColors.dangerFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.dangerBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                AppIcons.report_outlined,
                size: 18,
                color: AppColors.dangerText,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.breakdownReported,
                      style: const TextStyle(
                        color: AppColors.dangerText,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusText,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onFindMechanic,
              icon: const Icon(AppIcons.build_rounded, size: 16),
              label: Text(l10n.findMechanicNearMeLink),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.dangerText,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Under Maintenance" pill shown in the trip panel's badge row while the
/// driver's maintenance flag is on. Separate from incident/breakdown state.
class _UnderMaintenancePill extends StatelessWidget {
  const _UnderMaintenancePill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.warningFill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.build_rounded, size: 12, color: AppColors.warningText),
          SizedBox(width: 4),
          Text(
            'Under Maintenance',
            style: TextStyle(
              color: AppColors.warningText,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

/// Always-visible row on an active trip: wrench + label, status line,
/// "Find Technician" (only while on) and the toggle itself.
class _MaintenanceRow extends StatelessWidget {
  const _MaintenanceRow({
    required this.underMaintenance,
    required this.since,
    required this.busy,
    required this.onChanged,
    required this.onFindTechnician,
  });

  final bool underMaintenance;
  final DateTime? since;
  final bool busy;
  final ValueChanged<bool> onChanged;
  final VoidCallback onFindTechnician;

  @override
  Widget build(BuildContext context) {
    final accent = underMaintenance
        ? AppColors.warningText
        : AppColors.textSecondary;
    final local = since?.toLocal();
    final status = underMaintenance
        ? (local == null
              ? 'On · client & admin notified'
              : 'On since ${local.hour.toString().padLeft(2, '0')}:'
                    '${local.minute.toString().padLeft(2, '0')} · '
                    'client & admin notified')
        : 'Let the client and admin know your truck needs attention';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: underMaintenance ? AppColors.warningFill : AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: underMaintenance ? AppColors.warningBorder : AppColors.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(AppIcons.build_rounded, size: 18, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Under Maintenance',
                      style: TextStyle(
                        color: underMaintenance
                            ? AppColors.warningText
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (busy)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.warningText,
                    ),
                  ),
                )
              else
                Switch(
                  value: underMaintenance,
                  onChanged: onChanged,
                  activeThumbColor: AppColors.warningText,
                  activeTrackColor: AppColors.warningBorder,
                ),
            ],
          ),
          if (underMaintenance) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: OutlinedButton.icon(
                onPressed: onFindTechnician,
                icon: const Icon(AppIcons.search_rounded, size: 16),
                label: const Text('Find Technician'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.warningText,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: AppColors.warningBorder),
                  minimumSize: const Size.fromHeight(38),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FloatingRoundButton extends StatelessWidget {
  const _FloatingRoundButton({
    required this.icon,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Icon(
          icon,
          size: 20,
          color: highlight ? AppColors.brand : AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _PickupSubmitResult {
  const _PickupSubmitResult.success()
    : errorText = null,
      ewayBillRequired = false;
  const _PickupSubmitResult.error(
    String this.errorText, {
    this.ewayBillRequired = false,
  });

  final String? errorText;

  /// Server rejected the pickup with `EWAY_BILL_REQUIRED`.
  final bool ewayBillRequired;
}

class _PickupOtpDialog extends StatefulWidget {
  const _PickupOtpDialog({
    required this.onSubmit,
    this.requireEwayBill = false,
  });

  final Future<_PickupSubmitResult> Function(
    String pickupOtp,
    String? ewayBillNumber,
  )
  onSubmit;

  /// Shown/required only when the trip has no `ewayBillNumber` yet (client
  /// didn't supply one at booking).
  final bool requireEwayBill;

  @override
  State<_PickupOtpDialog> createState() => _PickupOtpDialogState();
}

class _PickupOtpDialogState extends State<_PickupOtpDialog> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;
  final TextEditingController _ewayBillController = TextEditingController();
  final FocusNode _ewayBillFocusNode = FocusNode();
  late bool _requireEwayBill;
  bool _submitting = false;
  String _errorText = '';

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(4, (_) => TextEditingController());
    _focusNodes = List.generate(4, (_) => FocusNode());
    _requireEwayBill = widget.requireEwayBill;
  }

  @override
  void dispose() {
    _ewayBillController.dispose();
    _ewayBillFocusNode.dispose();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  String get _code => _controllers.map((c) => c.text).join();

  String get _ewayBill => _ewayBillController.text.trim();

  bool get _isComplete =>
      _code.length == 4 && (!_requireEwayBill || _ewayBill.isNotEmpty);

  void _onDigitChanged(int index, String value) {
    if (_errorText.isNotEmpty) {
      setState(() => _errorText = '');
    }
    if (value.isEmpty) {
      return;
    }
    if (index < 3) {
      _focusNodes[index + 1].requestFocus();
    } else if (_requireEwayBill && _ewayBill.isEmpty) {
      // Code done but the E-Way Bill is still needed — move there instead
      // of auto-submitting.
      _ewayBillFocusNode.requestFocus();
    } else {
      _focusNodes[index].unfocus();
      unawaited(_submit());
    }
  }

  void _onBackspaceEmpty(int index) {
    final prev = index - 1;
    _controllers[prev].clear();
    _focusNodes[prev].requestFocus();
  }

  Future<void> _submit() async {
    final code = _code;
    if (code.length != 4 || _submitting) return;
    if (_requireEwayBill && _ewayBill.isEmpty) {
      setState(() {
        _errorText = AppLocalizations.of(
          context,
        )!.deliveryDetailsEwayBillRequiredError;
      });
      _ewayBillFocusNode.requestFocus();
      return;
    }
    setState(() => _submitting = true);
    final result = await widget.onSubmit(
      code,
      _requireEwayBill ? _ewayBill : null,
    );
    if (!mounted) return;
    final error = result.errorText;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    final revealEwayBill = result.ewayBillRequired && !_requireEwayBill;
    setState(() {
      _submitting = false;
      _errorText = error;
      if (result.ewayBillRequired) _requireEwayBill = true;
    });
    if (revealEwayBill) _ewayBillFocusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 344),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 4,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.brandBright, AppColors.brand],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.brandBright, AppColors.brand],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.brand.withValues(alpha: 0.30),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(
                          AppIcons.lock_outline_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocalizations.of(
                                context,
                              )!.deliveryDetailsEnterPickupCode,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              AppLocalizations.of(
                                context,
                              )!.deliveryDetailsAskCustomerForCode,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      InkWell(
                        onTap: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: AppColors.fillSubtle,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            AppIcons.close_rounded,
                            size: 16,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var index = 0; index < 4; index++) ...[
                        if (index > 0) const SizedBox(width: 12),
                        Expanded(
                          child: _OtpField(
                            controller: _controllers[index],
                            focusNode: _focusNodes[index],
                            autoFocus: index == 0,
                            error: _errorText.isNotEmpty,
                            onChanged: (value) => _onDigitChanged(index, value),
                            onBackspaceEmpty: () => _onBackspaceEmpty(index),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_requireEwayBill) ...[
                    const SizedBox(height: 18),
                    Text.rich(
                      TextSpan(
                        text: AppLocalizations.of(
                          context,
                        )!.deliveryDetailsEwayBillLabel,
                        children: [
                          TextSpan(
                            text:
                                ' ${AppLocalizations.of(context)!.deliveryDetailsEwayBillRequiredHint}',
                            style: const TextStyle(
                              color: AppColors.dangerText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _ewayBillController,
                      focusNode: _ewayBillFocusNode,
                      enabled: !_submitting,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {
                        _errorText = '';
                      }),
                      onSubmitted: (_) {
                        if (_isComplete) unawaited(_submit());
                      },
                      decoration: InputDecoration(
                        hintText: 'e.g. 123456789012',
                        isDense: true,
                        prefixIcon: const Icon(
                          AppIcons.receipt_long_rounded,
                          size: 18,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: _errorText.isEmpty
                        ? const SizedBox(height: 10)
                        : Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  AppIcons.error_outline_rounded,
                                  size: 16,
                                  color: AppColors.dangerText,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _errorText,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppColors.dangerText,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _isComplete && !_submitting ? _submit : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        disabledBackgroundColor: AppColors.brand.withValues(
                          alpha: 0.35,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        shadowColor: AppColors.brand,
                        elevation: 3,
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              AppLocalizations.of(
                                context,
                              )!.deliveryDetailsConfirmPickup,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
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

class _OtpField extends StatefulWidget {
  const _OtpField({
    required this.controller,
    required this.focusNode,
    required this.autoFocus,
    required this.error,
    required this.onChanged,
    required this.onBackspaceEmpty,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autoFocus;
  final bool error;
  final ValueChanged<String> onChanged;
  final VoidCallback onBackspaceEmpty;

  @override
  State<_OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<_OtpField> {
  @override
  void initState() {
    super.initState();
    widget.focusNode.onKeyEvent = _handleKeyEvent;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        widget.controller.text.isEmpty) {
      widget.onBackspaceEmpty();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final hasText = widget.controller.text.isNotEmpty;
    final fill = widget.error
        ? const Color(0xFFFFF4F4)
        : hasText
        ? AppColors.brandTint
        : Colors.white;
    final borderColor = widget.error
        ? AppColors.dangerBorder
        : widget.focusNode.hasFocus
        ? AppColors.brand
        : AppColors.line;
    final borderWidth = widget.focusNode.hasFocus ? 2.0 : 1.2;

    return SizedBox(
      height: 62,
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        autofocus: widget.autoFocus,
        autofillHints: widget.autoFocus
            ? const [AutofillHints.oneTimeCode]
            : null,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        textAlignVertical: TextAlignVertical.center,
        showCursor: true,
        maxLength: 1,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(1),
        ],
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          color: AppColors.brandDark,
          height: 1,
        ),
        cursorColor: AppColors.brand,
        cursorWidth: 2,
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: fill,
          contentPadding: EdgeInsets.zero,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor, width: borderWidth),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.brand, width: 2),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor, width: borderWidth),
          ),
        ),
        onChanged: widget.onChanged,
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 76,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _DeliverySlaCard extends StatelessWidget {
  const _DeliverySlaCard({
    required this.expectedHours,
    required this.overageHours,
    required this.overageCharge,
  });

  final double? expectedHours;
  final double overageHours;
  final double overageCharge;

  @override
  Widget build(BuildContext context) {
    final hasCharge = overageCharge > 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasCharge ? AppColors.warningFill : AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasCharge ? AppColors.warningBorder : AppColors.line,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            hasCharge
                ? AppIcons.warning_amber_rounded
                : AppIcons.schedule_rounded,
            color: hasCharge ? AppColors.warningText : AppColors.textSecondary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasCharge
                      ? AppLocalizations.of(context)!.deliveryDetailsDelayCharge
                      : AppLocalizations.of(context)!.deliveryDetailsSla,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasCharge
                      ? AppLocalizations.of(
                          context,
                        )!.deliveryDetailsDelayChargeBody(
                          '₹${overageCharge.toStringAsFixed(overageCharge % 1 == 0 ? 0 : 2)}',
                          overageHours.toStringAsFixed(
                            overageHours % 1 == 0 ? 0 : 1,
                          ),
                        )
                      : AppLocalizations.of(
                          context,
                        )!.deliveryDetailsExpectedWithin(
                          expectedHours!.toStringAsFixed(
                            expectedHours! % 1 == 0 ? 0 : 1,
                          ),
                        ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: hasCharge
                        ? AppColors.warningText
                        : AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IncidentReportDialog extends ConsumerStatefulWidget {
  const _IncidentReportDialog({
    required this.parentContext,
    required this.tripId,
  });

  final BuildContext parentContext;
  final String tripId;

  @override
  ConsumerState<_IncidentReportDialog> createState() =>
      _IncidentReportDialogState();
}

class _IncidentReportDialogState extends ConsumerState<_IncidentReportDialog> {
  static const _incidentTypes = <_IncidentTypeOption>[
    _IncidentTypeOption(
      label: 'accident',
      icon: AppIcons.warning_amber_rounded,
      accent: AppColors.warningText,
      background: AppColors.warningFill,
    ),
    _IncidentTypeOption(
      label: 'breakdown',
      icon: AppIcons.build_rounded,
      accent: AppColors.textTertiary,
      background: AppColors.fillSubtle,
    ),
    _IncidentTypeOption(
      label: 'traffic_block',
      icon: AppIcons.traffic_rounded,
      accent: AppColors.brand,
      background: AppColors.brandTint,
    ),
    _IncidentTypeOption(
      label: 'medical',
      icon: AppIcons.favorite_border_rounded,
      accent: AppColors.dangerIcon,
      background: AppColors.dangerFill,
    ),
    _IncidentTypeOption(
      label: 'other',
      icon: AppIcons.chat_bubble_outline_rounded,
      accent: AppColors.textTertiary,
      background: AppColors.fillSubtle,
    ),
  ];

  late String _selectedType;
  late final TextEditingController _detailsController;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedType = _incidentTypes.first.label;
    _detailsController = TextEditingController();
  }

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submitReport() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(widget.parentContext).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.signInAgainToReportIssue),
        ),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(widget.parentContext);
    final router = GoRouter.of(widget.parentContext);
    setState(() => _isSubmitting = true);
    try {
      await ref
          .read(apiClientProvider)
          .reportTripIssue(
            accessToken: session.tokens.accessToken,
            tripId: widget.tripId,
            reason: _incidentReasonFor(_selectedType),
            notes: _detailsController.text.trim(),
          );

      if (!mounted) return;
      final isBreakdown = _incidentReasonFor(_selectedType) == 'breakdown';
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.incidentReportSubmitted(
              _incidentDisplayLabel(context, _selectedType),
            ),
          ),
          backgroundColor: AppColors.brand,
          action: isBreakdown
              ? SnackBarAction(
                  label: 'Find mechanic',
                  textColor: Colors.white,
                  onPressed: () => router.push(
                    '/driver/mechanics?category=roadside_assistance',
                  ),
                )
              : null,
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.fromLTRB(18, 24, 18, 24),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 30,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.warningFill,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        AppIcons.report_gmailerrorred_outlined,
                        color: AppColors.warningText,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        AppLocalizations.of(context)!.reportIncident,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(AppIcons.close_rounded),
                      color: AppColors.textTertiary,
                      tooltip: AppLocalizations.of(context)!.close,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)!.incidentDialogSubtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  runAlignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: _incidentTypes.map((option) {
                    return _IncidentTypeChip(
                      option: option,
                      selected: _selectedType == option.label,
                      onTap: () => setState(() => _selectedType = option.label),
                    );
                  }).toList(),
                ),
                if (_incidentReasonFor(_selectedType) == 'breakdown') ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      final router = GoRouter.of(widget.parentContext);
                      Navigator.of(context).pop();
                      router.push(
                        '/driver/mechanics?category=roadside_assistance',
                      );
                    },
                    icon: const Icon(AppIcons.build_rounded, size: 18),
                    label: const Text('Find a Mechanic Near Me Now'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.warningText,
                      side: const BorderSide(color: AppColors.warningBorder),
                      minimumSize: const Size.fromHeight(44),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                TextField(
                  controller: _detailsController,
                  maxLines: 4,
                  minLines: 4,
                  cursorColor: AppColors.brand,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.addDetailsOptional,
                    hintStyle: const TextStyle(
                      color: AppColors.textTertiary,
                      fontWeight: FontWeight.w600,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.warningText,
                        width: 1.4,
                      ),
                    ),
                    contentPadding: const EdgeInsets.all(16),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _submitReport,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.warningText,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: _isSubmitting
                          ? const SizedBox(
                              key: ValueKey('submit-loading'),
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              AppLocalizations.of(context)!.submitReport,
                              key: const ValueKey('submit-label'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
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

class _DriverBookingChatSheet extends StatelessWidget {
  const _DriverBookingChatSheet({
    required this.bookingId,
    required this.accessToken,
    required this.currentUserId,
  });

  final String bookingId;
  final String accessToken;
  final String currentUserId;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return FractionallySizedBox(
      heightFactor: 0.88,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Container(
          padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + bottomInset),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Container(
                width: 54,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.fillSubtle,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.deliveryDetailsBookingChat,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(AppIcons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: BookingChatView(
                  bookingId: bookingId,
                  accessToken: accessToken,
                  currentUserId: currentUserId,
                  allowBotActions: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MechanicStatusDialog extends ConsumerStatefulWidget {
  const _MechanicStatusDialog({
    required this.tripId,
    required this.accessToken,
  });

  final String tripId;
  final String accessToken;

  @override
  ConsumerState<_MechanicStatusDialog> createState() =>
      _MechanicStatusDialogState();
}

class _MechanicStatusDialogState extends ConsumerState<_MechanicStatusDialog> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _incidents = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadIncidents());
    });
  }

  Future<void> _loadIncidents() async {
    try {
      final response = await ref
          .read(apiClientProvider)
          .getTripIncidents(
            accessToken: widget.accessToken,
            tripId: widget.tripId,
          );
      final data = response['data'];
      final items = data is Map<String, dynamic>
          ? (data['incidents'] ??
                data['items'] ??
                data['results'] ??
                data['rows'])
          : response['incidents'] ?? response['items'] ?? response['results'];

      final list = items is List ? items : const <dynamic>[];

      if (!mounted) return;
      setState(() {
        _incidents = list.whereType<Map<String, dynamic>>().toList(
          growable: false,
        );
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = userFacingError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.fromLTRB(18, 24, 18, 24),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 30,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.brandTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      AppIcons.build_circle_outlined,
                      color: AppColors.brand,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(
                        context,
                      )!.deliveryDetailsMechanicStatus,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(AppIcons.close_rounded),
                    color: AppColors.textTertiary,
                    tooltip: AppLocalizations.of(context)!.close,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                AppLocalizations.of(
                  context,
                )!.deliveryDetailsLiveIncidentUpdates,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Text(
                  _error!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppColors.dangerText),
                )
              else if (_incidents.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    AppLocalizations.of(context)!.noIncidentsReported,
                  ),
                )
              else
                Column(
                  children: [
                    for (var index = 0; index < _incidents.length; index++) ...[
                      _MechanicIncidentCard(incident: _incidents[index]),
                      if (index != _incidents.length - 1)
                        const SizedBox(height: 10),
                    ],
                  ],
                ),
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: _loading ? null : _loadIncidents,
                  child: Text(AppLocalizations.of(context)!.refresh),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MechanicIncidentCard extends StatelessWidget {
  const _MechanicIncidentCard({required this.incident});

  final Map<String, dynamic> incident;

  @override
  Widget build(BuildContext context) {
    final reason = _readIncidentString(incident, const ['reason', 'type']);
    final notes = _readIncidentString(incident, const ['notes', 'description']);
    final mechanic = _asMap(incident['mechanicRequest']);
    final mechanicStatus = _readIncidentString(mechanic, const ['status']);
    final mechanicName = _readIncidentString(mechanic, const [
      'mechanicName',
      'mechanic_name',
    ]);
    final mechanicPhone = _readIncidentString(mechanic, const [
      'mechanicPhone',
      'mechanic_phone',
    ]);
    final mechanicNotes = _readIncidentString(mechanic, const ['notes']);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            reason.isEmpty
                ? AppLocalizations.of(context)!.deliveryDetailsIncident
                : reason,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              notes,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
          ],
          if (mechanic.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              AppLocalizations.of(context)!.deliveryDetailsMechanicLine(
                mechanicName.isEmpty
                    ? AppLocalizations.of(
                        context,
                      )!.deliveryDetailsPendingAssignment
                    : mechanicName,
              ),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (mechanicPhone.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                AppLocalizations.of(
                  context,
                )!.deliveryDetailsPhoneLine(mechanicPhone),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              AppLocalizations.of(context)!.deliveryDetailsStatusLine(
                mechanicStatus.isEmpty
                    ? AppLocalizations.of(
                        context,
                      )!.deliveryDetailsRequestedLabel
                    : mechanicStatus,
              ),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
            if (mechanicNotes.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                mechanicNotes,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _IncidentTypeOption {
  const _IncidentTypeOption({
    required this.label,
    required this.icon,
    required this.accent,
    required this.background,
  });

  final String label;
  final IconData icon;
  final Color accent;
  final Color background;
}

String _incidentReasonFor(String label) {
  return switch (label) {
    'accident' => 'accident',
    'breakdown' => 'breakdown',
    'traffic_block' => 'traffic_block',
    'medical' => 'medical',
    _ => 'other',
  };
}

String _incidentDisplayLabel(BuildContext context, String label) {
  final l10n = AppLocalizations.of(context)!;
  return switch (label) {
    'accident' => l10n.accident,
    'breakdown' => l10n.breakdown,
    'traffic_block' => l10n.trafficBlock,
    'medical' => l10n.medical,
    _ => l10n.other,
  };
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  return <String, dynamic>{};
}

String _readIncidentString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) continue;
    final text = value.toString().trim();
    if (text.isNotEmpty && text.toLowerCase() != 'null') {
      return text;
    }
  }
  return '';
}

class _IncidentTypeChip extends StatelessWidget {
  const _IncidentTypeChip({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _IncidentTypeOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? option.background : AppColors.fillSubtle,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 125,
          height: 80,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? option.accent : AppColors.line,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(option.icon, color: option.accent, size: 22),
              const SizedBox(height: 6),
              Text(
                _incidentDisplayLabel(context, option.label),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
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

class _EmergencyAssistanceTile extends StatelessWidget {
  const _EmergencyAssistanceTile({
    required this.backgroundColor,
    required this.iconColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Color backgroundColor;
  final Color iconColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DriverDeliveryMapBackdrop extends StatelessWidget {
  const _DriverDeliveryMapBackdrop();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DriverDeliveryMapPainter(),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.fillSubtle, AppColors.line],
          ),
        ),
      ),
    );
  }
}

class _DriverDeliveryMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final roadPaint = Paint()
      ..color = AppColors.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final accentPaint = Paint()
      ..color = AppColors.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    final nodePaint = Paint()..color = AppColors.surface;
    final nodeBorderPaint = Paint()
      ..color = AppColors.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = AppColors.fillSubtle,
    );

    final paths = [
      Path()
        ..moveTo(size.width * 0.08, size.height * 0.18)
        ..quadraticBezierTo(
          size.width * 0.38,
          size.height * 0.10,
          size.width * 0.63,
          size.height * 0.24,
        )
        ..quadraticBezierTo(
          size.width * 0.82,
          size.height * 0.34,
          size.width * 0.95,
          size.height * 0.21,
        ),
      Path()
        ..moveTo(size.width * 0.06, size.height * 0.44)
        ..quadraticBezierTo(
          size.width * 0.30,
          size.height * 0.38,
          size.width * 0.50,
          size.height * 0.50,
        )
        ..quadraticBezierTo(
          size.width * 0.74,
          size.height * 0.62,
          size.width * 0.98,
          size.height * 0.56,
        ),
      Path()
        ..moveTo(size.width * 0.14, size.height * 0.75)
        ..quadraticBezierTo(
          size.width * 0.38,
          size.height * 0.65,
          size.width * 0.59,
          size.height * 0.77,
        )
        ..quadraticBezierTo(
          size.width * 0.78,
          size.height * 0.86,
          size.width * 0.94,
          size.height * 0.79,
        ),
    ];

    for (final path in paths) {
      canvas.drawPath(path, roadPaint);
      canvas.drawPath(path, accentPaint);
    }

    final nodes = [
      Offset(size.width * 0.18, size.height * 0.24),
      Offset(size.width * 0.46, size.height * 0.33),
      Offset(size.width * 0.72, size.height * 0.27),
      Offset(size.width * 0.28, size.height * 0.58),
      Offset(size.width * 0.63, size.height * 0.66),
      Offset(size.width * 0.84, size.height * 0.82),
    ];

    for (final node in nodes) {
      canvas.drawCircle(node, 11, nodePaint);
      canvas.drawCircle(node, 11, nodeBorderPaint);
      canvas.drawCircle(node, 3.5, Paint()..color = AppColors.brand);
    }

    final gridPaint = Paint()
      ..color = AppColors.line
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = size.height * (0.12 + i * 0.18);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
