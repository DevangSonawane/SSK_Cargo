part of '../client_flow_widgets.dart';

class BookingLocationScreen extends ConsumerStatefulWidget {
  const BookingLocationScreen({
    super.key,
    required this.tripType,
    this.initialVehicleIndex = 0,
    this.initialBookingData,
    this.skipLocationStep = false,
    this.autoOpenLocationFlow = false,
  });

  final TripType tripType;
  final int initialVehicleIndex;
  final BookingData? initialBookingData;
  final bool skipLocationStep;
  final bool autoOpenLocationFlow;

  @override
  ConsumerState<BookingLocationScreen> createState() =>
      _BookingLocationScreenState();
}

enum _BookingFlowStep {
  location,
  itemDetails,
  brokerSelection,
  payment,
  waiting,
}

enum _TruckAction { continueBooking, negotiate }

enum BookingSearchMode { truck, broker, partLoad }

class _EligibleBroker {
  const _EligibleBroker({
    required this.id,
    required this.name,
    required this.phone,
    required this.serviceCity,
    required this.isOnline,
    required this.truckCount,
  });

  factory _EligibleBroker.fromJson(
    Map<String, dynamic> json, {
    String fallbackName = 'Broker',
  }) {
    return _EligibleBroker(
      id: _readString(json, const ['id', 'broker_id', 'uuid']),
      name: _readString(json, const [
        'name',
        'broker_name',
        'displayName',
      ]).ifEmpty(fallbackName),
      phone: _readString(json, const ['phone', 'mobile', 'phone_number']),
      serviceCity: _readString(json, const [
        'serviceCity',
        'service_city',
        'city',
      ]),
      isOnline: _readBool(json['isOnline'] ?? json['is_online']),
      truckCount: _readIntLoose(json['truckCount'] ?? json['truck_count']),
    );
  }

  final String id;
  final String name;
  final String phone;
  final String serviceCity;
  final bool isOnline;
  final int truckCount;
}

class _BillingParty {
  const _BillingParty({
    required this.id,
    required this.name,
    required this.gstin,
    this.createdAt,
  });

  factory _BillingParty.fromJson(Map<String, dynamic> json) => _BillingParty(
    id: (json['id'] ?? json['gstin'] ?? '').toString().trim(),
    name: (json['name'] ?? '').toString().trim(),
    gstin: (json['gstin'] ?? '').toString().trim().toUpperCase(),
    createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()),
  );

  final String name;
  final String gstin;
  final String id;
  final DateTime? createdAt;
}

extension _EmptyStringFallback on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

bool _readBool(Object? value) {
  if (value is bool) return value;
  final text = value?.toString().trim().toLowerCase();
  return text == 'true' || text == '1' || text == 'yes';
}

int _readIntLoose(Object? value) {
  if (value is num) return value.round();
  return int.tryParse(value?.toString().trim() ?? '') ?? 0;
}

double _readNumberLoose(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString().trim() ?? '') ?? 0;
}

double? _readOptionalNumberLoose(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString().trim() ?? '');
}

double? _extractAdvanceAmount(Map<String, dynamic> response) {
  final data = _payloadAsMapLoose(response['data']);
  return _readOptionalNumberLoose(data?['advanceAmount']) ??
      _readOptionalNumberLoose(data?['advance_amount']) ??
      _readOptionalNumberLoose(response['advanceAmount']) ??
      _readOptionalNumberLoose(response['advance_amount']);
}

class _BookingLocationScreenState extends ConsumerState<BookingLocationScreen> {
  static const LatLng _fallbackMapCenter = LatLng(19.0760, 72.8777);

  late final TextEditingController _fromController;
  late final TextEditingController _toController;
  late final TextEditingController _weightController;
  late final TextEditingController _amountController;
  late final TextEditingController _billingPartyNameController;
  late final TextEditingController _billingPartyGstinController;
  late final TextEditingController _ewayBillController;
  late VehicleOption _vehicle;
  GoogleMapController? _brokerMapController;
  CameraPosition? _brokerMapCameraPosition;
  late final StateController<bool> _bottomNavVisibleController;
  // Vehicle sheet opens just under the route card (Porter-style list view).
  static const double _truckSheetNormalExtent = 0.72;
  static const double _truckSheetMaxExtent = 0.9;
  BitmapDescriptor? _truckMarkerIcon;
  BitmapDescriptor? _pickupMarkerIcon;
  BitmapDescriptor? _dropMarkerIcon;
  List<LatLng> _brokerRoutePoints = const [];
  int _brokerRouteRequestToken = 0;
  String? _brokerRouteKey;

  _BookingFlowStep _step = _BookingFlowStep.location;
  NearbyTruck? _selectedTruck;
  PaymentMethod _selectedPaymentMethod = PaymentMethod.googlePay;
  bool _submitting = false;
  bool _resolvingDistance = false;
  bool _resolvingCurrentLocation = false;
  bool _bookingCreated = false;
  String? _bookingReference;
  ClientBookingOffer? _driverRequest;
  String? _activeBookingId;
  List<ClientBookingOffer> _findTruckRequests = const [];
  int _findTruckRequestCount = 0;
  int _findTruckDeclinedCount = 0;
  bool _cancellingFindTruckSearch = false;
  String? _findTruckActingId;
  bool _searchingFindTruckAgain = false;
  bool _findTruckOffersError = false;
  // Live feed for the cards-only offers bottom dialog — bumped on every
  // poll/socket refresh so the open sheet rebuilds with fresh rows.
  final ValueNotifier<List<ClientBookingOffer>> _findTruckRequestsLive =
      ValueNotifier(const []);
  // Mirrors [_findTruckActingId] so the open sheet's buttons disable mid-call.
  final ValueNotifier<String?> _findTruckActingLive = ValueNotifier(null);
  // Mirrors [_searchingFindTruckAgain] for the open sheet's Keep Searching.
  final ValueNotifier<bool> _searchingAgainLive = ValueNotifier(false);
  // Per-card action errors, shown inline on the card itself — the sheet
  // covers the screen so parent snackbars would be invisible behind it.
  final Map<String, String> _findTruckCardErrors = {};
  bool _findTruckOffersAutoShown = false;
  bool _findTruckOffersSheetOpen = false;

  /// Re-emits the live feed so the open offers sheet rebuilds (e.g. for
  /// inline card errors without waiting for the next poll).
  void _bumpLiveFeed() {
    _findTruckRequestsLive.value = List.of(_findTruckRequestsLive.value);
  }

  final DraggableScrollableController _truckSearchSheetController =
      DraggableScrollableController();
  double _truckSearchSheetExtent = 0.44;
  bool _postNegotiationPayment = false;
  bool _paymentCompletionVisible = false;
  bool _loadingAdvanceAmount = false;
  bool _loadingExpressQuote = false;
  double? _advanceAmount;
  bool _loadingEligibleBrokers = false;
  String? _eligibleBrokersError;
  List<_EligibleBroker> _eligibleBrokers = const [];
  String? _haltingNote;
  bool _weightUnknown = false;
  String? _weightError;
  // Goods type picked in the goods sheet; sent as `material`.
  String _material = '';
  // Review step: route rows under the truck card are folded by default.
  bool _reviewShowRoute = false;
  // Review Next is sending the booking out (quote + create).
  bool _startingSearch = false;
  // Bumped on every setState so open bottom sheets rebuild with this
  // screen's state (billing parties load while the GST sheet is open).
  final ValueNotifier<int> _sheetRefresh = ValueNotifier<int>(0);
  String? _billingPartyError;
  String? _ewayBillError;
  bool _loadingBillingParties = false;
  bool _billingPartiesLoaded = false;
  List<_BillingParty> _billingParties = const [];
  String? _selectedBillingPartyId;
  bool _addingNewBillingParty = false;
  late BookingData _draft;
  late int _vehicleIndex;
  bool _autoLocationFlowStarted = false;
  _MapPinTarget _mapPinTarget = _MapPinTarget.pickup;
  Position? _currentPosition;
  StreamSubscription<Position>? _positionSubscription;
  Timer? _findTruckPollTimer;
  Timer? _findTruckZoomTimer;
  StreamSubscription<Map<String, dynamic>>? _findTruckRequestSubscription;
  bool _locationStreamStarted = false;
  // Broker-mode negotiation (jobs/requests offers family, like the web
  // BrokerNegotiation flow). Separate from the driver-requests polling above
  // because broker counters live in offers, never in driver-requests.
  List<ClientBrokerOffer> _brokerOffers = const [];
  String? _brokerBookingStatus;
  String? _primaryBrokerOfferId;
  bool _brokerNegotiationOpen = false;
  bool _brokerDeclinedDialogOpen = false;
  Timer? _brokerOffersPollTimer;
  StreamSubscription<Map<String, dynamic>>? _brokerOfferSubscription;
  BookingData _freshBookingDraft() {
    return BookingData(
      from: '',
      to: '',
      tripType: widget.tripType,
      city: '',
      vehicle: _vehicle,
      scheduledDate: DateTime.now().add(const Duration(hours: 3)),
      amount: _priceValue(_vehicle.price),
      truckCategory: categoryForVehicleOption(_vehicle),
      searchMode: BookingSearchMode.truck,
    );
  }

  @override
  void initState() {
    super.initState();
    _bottomNavVisibleController = ref.read(bottomNavVisibleProvider.notifier);
    // Riverpod forbids modifying providers during build/initState, so defer.
    Future(() {
      if (mounted) _bottomNavVisibleController.state = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadTruckMarkerIcon();
      }
    });
    _vehicleIndex = widget.initialVehicleIndex;
    final initialTypesState = ref.read(vehicleTypesProvider);
    final vehicles = resolveVehicleOptions(
      tripType: widget.tripType,
      isLoading: initialTypesState.isLoading,
      vehicleTypes: initialTypesState.valueOrNull,
    );
    _vehicleIndex = _vehicleIndex.clamp(0, vehicles.length - 1).toInt();
    _vehicle = vehicles[_vehicleIndex];
    final initialDraft = widget.initialBookingData;
    _draft = (initialDraft ?? _freshBookingDraft()).copyWith(
      tripType: initialDraft?.tripType ?? widget.tripType,
      vehicle: initialDraft?.vehicle ?? _vehicle,
      truckCategory: initialDraft?.truckCategory.isNotEmpty == true
          ? initialDraft!.truckCategory
          : categoryForVehicleOption(_vehicle),
      truckBodyType: TruckBodyType.normalize(initialDraft?.truckBodyType),
      amount: initialDraft?.amount ?? _priceValue(_vehicle.price),
    );
    // Part-Load has no vehicle price — the fare comes from the chosen
    // candidate. Force zero so no bogus quote (e.g. ₹3.33) ever shows.
    if ((_draft.searchMode ?? BookingSearchMode.truck) ==
        BookingSearchMode.partLoad) {
      _draft = _draft.copyWith(amount: 0);
    }
    _fromController = TextEditingController(text: _draft.from);
    _toController = TextEditingController(text: _draft.to);
    _weightController = TextEditingController(
      text: _draft.weight > 0 ? _draft.weight.toString() : '',
    );
    _amountController = TextEditingController(
      text: _draft.amount > 0
          ? _priceInputText(_draft.amount.toString())
          : _priceInputText(_vehicle.price),
    );
    _billingPartyNameController = TextEditingController(
      text: _draft.billingPartyName,
    );
    _billingPartyGstinController = TextEditingController(
      text: _draft.billingPartyGstin,
    );
    _ewayBillController = TextEditingController(text: _draft.ewayBillNumber);
    unawaited(_loadBillingParties());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _step == _BookingFlowStep.location) {
        unawaited(_startLocationStream());
      }
    });
    if (widget.skipLocationStep) {
      // Porter order: pickup, drop, vehicle, review. Home already has the
      // route, so open on vehicle selection.
      _step = _BookingFlowStep.brokerSelection;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_validateSkippedLocations());
        }
      });
    }

    if (widget.autoOpenLocationFlow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _runAutoLocationFlow();
        }
      });
    }
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _sheetRefresh.value++;
  }

  @override
  void dispose() {
    _sheetRefresh.dispose();
    // Deferred: providers can't be modified while the tree is finalizing.
    final bottomNav = _bottomNavVisibleController;
    Future(() {
      if (bottomNav.mounted) bottomNav.state = true;
    });
    _positionSubscription?.cancel();
    _findTruckPollTimer?.cancel();
    _findTruckZoomTimer?.cancel();
    _findTruckRequestSubscription?.cancel();
    _brokerOffersPollTimer?.cancel();
    _brokerOfferSubscription?.cancel();
    _findTruckRequestsLive.dispose();
    _findTruckActingLive.dispose();
    _searchingAgainLive.dispose();
    _brokerMapController?.dispose();
    _truckSearchSheetController.dispose();
    _fromController.dispose();
    _toController.dispose();
    _weightController.dispose();
    _amountController.dispose();
    _billingPartyNameController.dispose();
    _billingPartyGstinController.dispose();
    _ewayBillController.dispose();
    super.dispose();
  }

  Future<void> _startLocationStream() async {
    if (_locationStreamStarted || !mounted) {
      return;
    }

    // Fast path: seed the map instantly from the login-prefetched fix so
    // the user never stares at a loading state.
    final cached = ref.read(userLocationProvider).valueOrNull;
    if (cached != null &&
        cached.isFresh &&
        mounted &&
        _step == _BookingFlowStep.location &&
        _currentPosition == null) {
      setState(() {
        _currentPosition = Position(
          latitude: cached.latitude,
          longitude: cached.longitude,
          timestamp: cached.fetchedAt,
          accuracy: cached.accuracy ?? 0,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        );
      });
    }

    if (!await Geolocator.isLocationServiceEnabled()) {
      return;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever ||
        !mounted) {
      return;
    }

    _locationStreamStarted = true;
    _positionSubscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 10,
          ),
        ).listen((position) {
          if (!mounted || _step != _BookingFlowStep.location) {
            return;
          }
          setState(() {
            _currentPosition = position;
          });
        });

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (mounted && _step == _BookingFlowStep.location) {
        setState(() {
          _currentPosition = position;
        });
      }
      final previousAddress =
          ref.read(userLocationProvider).valueOrNull?.address ?? '';
      ref
          .read(userLocationProvider.notifier)
          .cache(
            latitude: position.latitude,
            longitude: position.longitude,
            address: previousAddress,
            accuracy: position.accuracy,
          );
    } catch (_) {
      // The stream can still provide a position after the initial lookup fails.
    }
  }

  void _stopLocationStream() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _locationStreamStarted = false;
  }

  Future<void> _handleBookingMapTap(LatLng point) async {
    if (_resolvingCurrentLocation) {
      return;
    }

    setState(() {
      _resolvingCurrentLocation = true;
    });
    try {
      final resolved = await ref
          .read(googlePlacesServiceProvider)
          .reverseGeocodeSelection(
            latitude: point.latitude,
            longitude: point.longitude,
          );
      if (!mounted) return;
      if (resolved.formattedAddress.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.couldNotResolveMapPoint,
            ),
          ),
        );
        return;
      }
      final address = resolved.formattedAddress;

      setState(() {
        if (_mapPinTarget == _MapPinTarget.pickup) {
          _draft = _draft.copyWith(
            from: address,
            pickupLat: point.latitude,
            pickupLng: point.longitude,
            city: _deriveCityFromLocation(address, ''),
            // Tap-the-map points often reverse geocode to a Google Plus Code
            // without any postal_code component — an empty pincode and the
            // server's PINCODE_REQUIRED guidance is the honest outcome.
            // (_resolveMissingPincodes retries with later results at
            // continue-time, scanning past Plus-Code entries.)
            pickupPincode: resolved.pincode,
            clearPickupPincode: true,
          );
          _fromController.text = address;
          _mapPinTarget = _MapPinTarget.drop;
        } else {
          _draft = _draft.copyWith(
            to: address,
            dropLat: point.latitude,
            dropLng: point.longitude,
            dropPincode: resolved.pincode,
            clearDropPincode: true,
          );
          _toController.text = address;
        }
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } finally {
      if (mounted) {
        setState(() {
          _resolvingCurrentLocation = false;
        });
      }
    }
  }

  Set<Marker> _buildLocationMapMarkers() {
    final l10n = AppLocalizations.of(context)!;
    final markers = <Marker>{};
    final pickup = _pickupLatLng;
    final drop = _dropLatLng;
    final current = _currentPosition;
    if (pickup != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('booking-pickup'),
          position: pickup,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueGreen,
          ),
          infoWindow: InfoWindow(title: l10n.pickup),
        ),
      );
    }
    for (var index = 0; index < _draft.loadingStops.length; index++) {
      final stop = _draft.loadingStops[index];
      markers.add(
        Marker(
          markerId: MarkerId('booking-loading-$index'),
          position: stop.latLng,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueYellow,
          ),
          infoWindow: InfoWindow(title: l10n.loadingPointNumber(index + 1)),
        ),
      );
    }
    for (var index = 0; index < _draft.unloadingStops.length; index++) {
      final stop = _draft.unloadingStops[index];
      markers.add(
        Marker(
          markerId: MarkerId('booking-unloading-$index'),
          position: stop.latLng,
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
          infoWindow: InfoWindow(title: l10n.unloadingPointNumber(index + 1)),
        ),
      );
    }
    if (drop != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('booking-drop'),
          position: drop,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow(title: l10n.dropOff),
        ),
      );
    }
    if (current != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('booking-current-location'),
          position: LatLng(current.latitude, current.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueAzure,
          ),
          anchor: const Offset(0.5, 0.5),
          infoWindow: InfoWindow(title: l10n.youAreHere),
        ),
      );
    }
    return markers;
  }

  Widget _buildLocationMap(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pickup = _pickupLatLng;
    final drop = _dropLatLng;
    final current = _currentPosition;
    final target =
        pickup ??
        drop ??
        (current == null
            ? _fallbackMapCenter
            : LatLng(current.latitude, current.longitude));
    final distance = _routeDistanceKm(_bookingRoutePoints());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(l10n.tapMapToSet),
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(l10n.pickup),
              selected: _mapPinTarget == _MapPinTarget.pickup,
              onSelected: (_) => setState(() {
                _mapPinTarget = _MapPinTarget.pickup;
              }),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label: Text(l10n.dropOff),
              selected: _mapPinTarget == _MapPinTarget.drop,
              onSelected: (_) => setState(() {
                _mapPinTarget = _MapPinTarget.drop;
              }),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 220,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: GoogleMap(
              style: ClientMapTheme.styleFor(context),
              initialCameraPosition: CameraPosition(target: target, zoom: 10.5),
              markers: _buildLocationMapMarkers(),
              myLocationEnabled: _locationStreamStarted,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              compassEnabled: false,
              mapToolbarEnabled: false,
              onTap: _handleBookingMapTap,
            ),
          ),
        ),
        if (distance != null) ...[
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(context)!.clientBookingRouteDistance(
              distance.toStringAsFixed(distance < 10 ? 1 : 0),
            ),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.colors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _loadTruckMarkerIcon() async {
    try {
      final truck = await loadTruckMarkerIcon();
      final pickup = await _buildDotMarkerIcon(const Color(0xFF22C55E));
      final drop = await _buildDotMarkerIcon(const Color(0xFFEF4444));
      if (!mounted) return;
      setState(() {
        _truckMarkerIcon = truck;
        _pickupMarkerIcon = pickup;
        _dropMarkerIcon = drop;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _truckMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
          BitmapDescriptor.hueAzure,
        );
        _pickupMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
          BitmapDescriptor.hueGreen,
        );
        _dropMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(
          BitmapDescriptor.hueRed,
        );
      });
    }
  }

  Future<void> _refreshBrokerRoute() async {
    final pickup = _pickupLatLng;
    final drop = _dropLatLng;
    final token = ++_brokerRouteRequestToken;
    if (pickup == null || drop == null) {
      if (mounted) {
        setState(() {
          _brokerRoutePoints = const [];
        });
      }
      return;
    }
    try {
      final service = ref.read(googlePlacesServiceProvider);
      final route = await service.fetchDrivingRoute(
        originLatitude: pickup.latitude,
        originLongitude: pickup.longitude,
        destinationLatitude: drop.latitude,
        destinationLongitude: drop.longitude,
        waypoints: [
          ..._draft.loadingStops.map((stop) => stop.latLng),
          ..._draft.unloadingStops.map((stop) => stop.latLng),
        ],
      );
      if (!mounted || token != _brokerRouteRequestToken) {
        return;
      }
      setState(() {
        _brokerRoutePoints = route;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitBrokerCamera());
    } catch (_) {
      if (!mounted || token != _brokerRouteRequestToken) {
        return;
      }
      setState(() {
        _brokerRoutePoints = const [];
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitBrokerCamera());
    }
  }

  void _scheduleBrokerRouteRefresh() {
    final pickup = _pickupLatLng;
    final drop = _dropLatLng;
    if (pickup == null || drop == null) {
      return;
    }

    final routeKey = _bookingRoutePoints()
        .map((point) => '${point.latitude},${point.longitude}')
        .join('|');
    if (_brokerRouteKey == routeKey) {
      return;
    }

    _brokerRouteKey = routeKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _refreshBrokerRoute();
      }
    });
  }

  Future<GooglePlaceSelection?> _openLocationDetailsScreen(
    _LocationFieldKind kind,
  ) async {
    final initialValue = kind == _LocationFieldKind.pickup
        ? _fromController.text
        : _toController.text;

    return Navigator.of(context).push<GooglePlaceSelection>(
      MaterialPageRoute(
        builder: (context) => _LocationDetailsScreen(
          kind: kind,
          initialValue: initialValue,
          // Porter shows the chosen pickup above the drop input.
          pickupAddress: kind == _LocationFieldKind.drop
              ? _fromController.text.trim()
              : null,
        ),
      ),
    );
  }

  Future<void> _addIntermediateStop({required bool loading}) async {
    final selection = await Navigator.of(context).push<GooglePlaceSelection>(
      MaterialPageRoute(
        builder: (context) => _IntermediateStopDetailsScreen(loading: loading),
      ),
    );
    if (selection == null || !mounted) {
      return;
    }
    final lat = selection.latitude;
    final lng = selection.longitude;
    if (lat == null || lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            loading
                ? AppLocalizations.of(context)!.clientBookingLoadingPointHint
                : AppLocalizations.of(context)!.clientBookingUnloadingPointHint,
          ),
        ),
      );
      return;
    }

    final stop = BookingStop(
      location: selection.formattedAddress,
      lat: lat,
      lng: lng,
    );
    setState(() {
      _draft = loading
          ? _draft.copyWith(loadingStops: [..._draft.loadingStops, stop])
          : _draft.copyWith(unloadingStops: [..._draft.unloadingStops, stop]);
    });
    _scheduleBrokerRouteRefresh();
    unawaited(_refreshStopsPricing());
  }

  void _removeIntermediateStop({required bool loading, required int index}) {
    setState(() {
      final updated = [
        ...(loading ? _draft.loadingStops : _draft.unloadingStops),
      ]..removeAt(index);
      _draft = loading
          ? _draft.copyWith(loadingStops: updated)
          : _draft.copyWith(unloadingStops: updated);
    });
    _scheduleBrokerRouteRefresh();
    unawaited(_refreshStopsPricing());
  }

  /// Stops are added on the item-details step, *after* distance + price were
  /// quoted on the location step (web re-quotes on every form change via its
  /// quote effect). Recompute the chained pickup → stops → drop distance and
  /// re-quote so the amount the client confirms includes the extra legs.
  Future<void> _refreshStopsPricing() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final accessToken = session?.tokens.accessToken ?? '';
    if (accessToken.isEmpty || !mounted) return;
    final chainDistance = _routeDistanceKm(_bookingRoutePoints());
    if (chainDistance == null || chainDistance <= 0) return;
    try {
      final amount = await _estimateBookingAmount(
        accessToken: accessToken,
        distance: chainDistance,
        durationMin: _draft.durationMin,
        durationInTrafficMin: _draft.durationInTrafficMin,
      );
      if (!mounted) return;
      setState(() {
        _draft = _draft.copyWith(
          distance: chainDistance,
          amount: amount ?? _draft.amount,
        );
        if (amount != null) {
          _amountController.text = _priceInputText(amount.toString());
        }
      });
    } catch (_) {
      // Keep the previously quoted price rather than blocking the flow.
    }
  }

  Future<void> _runAutoLocationFlow() async {
    if (_autoLocationFlowStarted || !mounted) {
      return;
    }
    _autoLocationFlowStarted = true;

    final pickup = await _openLocationDetailsScreen(_LocationFieldKind.pickup);
    if (pickup == null || !mounted) {
      return;
    }
    _applyDraftPickup(pickup);

    final drop = await _openLocationDetailsScreen(_LocationFieldKind.drop);
    if (drop == null || !mounted) {
      return;
    }
    _applyDraftDrop(drop);

    if (mounted) {
      await _resolveDistanceAndContinue();
    }
  }

  Future<BitmapDescriptor> _buildDotMarkerIcon(Color color) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const size = 56.0;
    final center = const Offset(size / 2, size / 2);
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center.translate(0, 2), 13, shadowPaint);

    final outer = Paint()..color = Colors.white;
    final inner = Paint()..color = color;
    canvas.drawCircle(center, 13, outer);
    canvas.drawCircle(center, 8.5, inner);
    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Failed to build marker icon');
    }
    return BitmapDescriptor.bytes(byteData.buffer.asUint8List());
  }

  Future<void> _advanceFromWeightStep({required bool unknown}) async {
    if (!_validateBillingParty()) return;
    // E-Way Bill is optional at booking: the client often doesn't have one yet
    // this far ahead of pickup. If it's still missing at pickup, the driver is
    // asked for it then (PATCH /api/trips/{id}/status, EWAY_BILL_REQUIRED).
    final ewayBillNumber = _ewayBillController.text.trim();
    final rawWeight = _weightController.text.trim();
    final parsedWeight = double.tryParse(rawWeight);

    if (!unknown && (parsedWeight == null || parsedWeight <= 0)) {
      setState(() {
        _weightUnknown = false;
        _weightError = AppLocalizations.of(context)!.clientBookingWeightError;
      });
      return;
    }

    setState(() {
      _weightUnknown = unknown;
      _weightError = null;
      _draft = _draft.copyWith(
        weight: unknown ? 0 : parsedWeight ?? 0,
        quantity: 1,
        material: _material.trim(),
        additionalNotes: '',
        ewayBillNumber: ewayBillNumber,
      );
      _selectedTruck = null;
    });
    await _startSearchFromReview();
  }

  /// Review booking -> send it out: Find Truck / Part Truck broadcast, or the
  /// chosen broker. Each of these creates the booking and moves to the map.
  Future<void> _startSearchFromReview() async {
    if (_startingSearch) return;
    setState(() => _startingSearch = true);
    try {
      final mode = _draft.searchMode ?? BookingSearchMode.truck;
      if (mode == BookingSearchMode.broker) {
        _continueWithSearchMode();
      } else {
        await _startFindTruckSearch();
      }
    } finally {
      if (mounted) setState(() => _startingSearch = false);
    }
  }

  /// Vehicle selection -> review booking (Porter's "Proceed with ...").
  void _proceedToReview() {
    final mode = _draft.searchMode ?? BookingSearchMode.truck;
    if (mode == BookingSearchMode.broker &&
        _draft.selectedBrokerId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.chooseBrokerToContinue),
        ),
      );
      return;
    }
    setState(() {
      if (!_isPartLoadSearchMode && mode != BookingSearchMode.broker) {
        _draft = _draft.copyWith(
          vehicle: _vehicle,
          truckCategory: categoryForVehicleOption(_vehicle),
        );
      }
      _step = _BookingFlowStep.itemDetails;
    });
  }

  Future<void> _loadBillingParties() async {
    if (_billingPartiesLoaded || _loadingBillingParties) return;
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    setState(() => _loadingBillingParties = true);
    try {
      final response = await ref
          .read(apiClientProvider)
          .getBillingParties(accessToken: session.tokens.accessToken);
      final data = response['data'] is Map
          ? (response['data'] as Map).cast<String, dynamic>()
          : response;
      final rawParties = data['parties'];
      final parties = rawParties is List
          ? rawParties
                .whereType<Map>()
                .map(
                  (item) =>
                      _BillingParty.fromJson(item.cast<String, dynamic>()),
                )
                .where(
                  (party) => party.name.isNotEmpty && party.gstin.isNotEmpty,
                )
                .toList(growable: false)
          : const <_BillingParty>[];
      final newestFirst = [...parties]
        ..sort(
          (a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
              .compareTo(a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)),
        );
      if (mounted) {
        setState(() {
          _billingParties = newestFirst;
          _billingPartiesLoaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _billingPartiesLoaded = true);
    } finally {
      if (mounted) setState(() => _loadingBillingParties = false);
    }
  }

  bool _validateBillingParty() {
    if (_draft.billedTo != 'receiver') return true;
    final name = _billingPartyNameController.text.trim();
    final gstin = _billingPartyGstinController.text.trim().toUpperCase();
    if (name.isEmpty ||
        !RegExp(
          r'^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$',
        ).hasMatch(gstin)) {
      setState(() {
        _billingPartyError = name.isEmpty
            ? 'Supplier Name is required when the receiver pays GST.'
            : 'Enter a valid 15-character GSTIN.';
      });
      return false;
    }
    setState(() {
      _billingPartyError = null;
      _draft = _draft.copyWith(
        billingPartyName: name,
        billingPartyGstin: gstin,
      );
    });
    return true;
  }

  void _showBookingCreateError(Object error) {
    if (_isUnserviceableError(error)) {
      unawaited(_handleUnserviceableLocation(error as ApiException));
      return;
    }
    final message = switch (error) {
      ApiException(code: 'BILLING_PARTY_REQUIRED') =>
        'Supplier Name and GST Number are required when the receiver pays.',
      ApiException(code: 'EWAY_BILL_REQUIRED') =>
        'E-Way Bill number is required.',
      ApiException() => userFacingError(error),
      _ => userFacingError(error),
    };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickScheduledDateTime() async {
    final now = DateTime.now();
    final current =
        _draft.scheduledDate != null && _draft.scheduledDate!.isAfter(now)
        ? _draft.scheduledDate!
        : now.add(const Duration(hours: 3));
    final scheduled = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (context) => _SchedulePickerSheet(
        initialDateTime: current,
        // Web parity: earliest Book Later time is now + 5 minutes.
        firstDateTime: now.add(const Duration(minutes: 5)),
        lastDateTime: now.add(const Duration(days: 180)),
      ),
    );
    if (scheduled == null || !mounted) return;

    if (!scheduled.isAfter(now)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.chooseFuturePickupTime),
        ),
      );
      return;
    }
    setState(() {
      // Book Later is always a full truck, never part-load.
      final resetMode =
          (_draft.searchMode ?? BookingSearchMode.truck) ==
              BookingSearchMode.partLoad
          ? BookingSearchMode.truck
          : _draft.searchMode;
      _draft = _draft.copyWith(
        isScheduled: true,
        scheduledDate: scheduled,
        searchMode: resetMode,
        truckCategory: resetMode == BookingSearchMode.partLoad
            ? 'part'
            : categoryForVehicleOption(_vehicle),
        partTruckSizeCategory: resetMode == BookingSearchMode.partLoad
            ? _draft.partTruckSizeCategory
            : '',
      );
    });
  }

  Future<void> _loadEligibleBrokers() async {
    if (_loadingEligibleBrokers) return;
    final l10n = AppLocalizations.of(context)!;
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    setState(() {
      _loadingEligibleBrokers = true;
      _eligibleBrokersError = null;
    });
    try {
      final response = await ref
          .read(apiClientProvider)
          .getEligibleBrokers(
            accessToken: session.tokens.accessToken,
            city: _draft.city,
          );
      final brokers = _eligibleBrokersFromResponse(
        response,
        fallbackBrokerName: l10n.broker,
      );
      if (!mounted) return;
      setState(() {
        _eligibleBrokers = brokers;
        _loadingEligibleBrokers = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingEligibleBrokers = false;
        _eligibleBrokersError = userFacingError(error);
      });
    }
  }

  List<_EligibleBroker> _eligibleBrokersFromResponse(
    Map<String, dynamic> response, {
    String fallbackBrokerName = 'Broker',
  }) {
    Object? source = response['brokers'];
    final data = response['data'];
    if (data is Map<String, dynamic>) {
      source = data['brokers'] ?? data['items'] ?? data['data'] ?? source;
    }
    if (source is! List) return const [];
    return source
        .whereType<Map<String, dynamic>>()
        .map(
          (json) =>
              _EligibleBroker.fromJson(json, fallbackName: fallbackBrokerName),
        )
        .where((broker) => broker.id.isNotEmpty)
        .toList(growable: false);
  }

  void _selectVehicleForSearchStep(int index) {
    final vehicles = resolveVehicleOptions(
      tripType: widget.tripType,
      isLoading: ref.read(vehicleTypesProvider).isLoading,
      vehicleTypes: ref.read(vehicleTypesProvider).valueOrNull,
    );
    if (vehicles.isEmpty) return;
    final safeIndex = index.clamp(0, vehicles.length - 1).toInt();
    final vehicle = vehicles[safeIndex];
    if (_isPartLoadSearchMode) {
      final category = categoryForVehicleOption(vehicle);
      if (category == 'part') return;
      final active = _draft.partTruckSizeCategory == category;
      setState(() {
        _vehicleIndex = safeIndex;
        _vehicle = vehicle;
        _draft = _draft.copyWith(
          truckCategory: 'part',
          partTruckSizeCategory: active ? '' : category,
        );
      });
      return;
    }
    setState(() {
      _vehicleIndex = safeIndex;
      _vehicle = vehicle;
      _draft = _draft.copyWith(
        vehicle: vehicle,
        truckCategory: categoryForVehicleOption(vehicle),
        partTruckSizeCategory: '',
        amount: _priceValue(vehicle.price),
        expressSurcharge: 0,
        expressInsuranceIncluded: false,
      );
      _amountController.text = _priceInputText(vehicle.price);
      _selectedTruck = null;
    });
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session != null && _draft.distance > 0) {
      unawaited(
        _estimateBookingAmount(
          accessToken: session.tokens.accessToken,
          distance: _draft.distance,
          durationMin: _draft.durationMin,
          durationInTrafficMin: _draft.durationInTrafficMin,
        ).then((amount) {
          if (!mounted || amount == null || amount <= 0) return;
          _amountController.text = _priceInputText(amount.toString());
        }),
      );
    }
  }

  void _animateTruckSearchSheetTo(double extent) {
    if (!_truckSearchSheetController.isAttached) {
      return;
    }
    unawaited(
      _truckSearchSheetController.animateTo(
        extent,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _continueWithSearchMode() {
    final mode = _draft.searchMode ?? BookingSearchMode.truck;
    if (mode == BookingSearchMode.broker &&
        _draft.selectedBrokerId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.chooseBrokerToContinue),
        ),
      );
      return;
    }
    if (mode == BookingSearchMode.broker) {
      // Like the web app: choosing a broker only targets the negotiation.
      // Create the booking for that broker and negotiate first — payment
      // comes only after mutual confirmation, never straight from here.
      unawaited(_startBrokerSearch());
      return;
    }
    if (mode == BookingSearchMode.partLoad) {
      unawaited(_startFindTruckSearch());
      return;
    }
    setState(() {
      _draft = _draft.copyWith(searchMode: mode);
      _step = _BookingFlowStep.payment;
    });
  }

  bool get _isPartLoadSearchMode =>
      (_draft.searchMode ?? BookingSearchMode.truck) ==
          BookingSearchMode.partLoad &&
      !_draft.isScheduled;

  /// Broker-mode counterpart of [_startFindTruckSearch]: creates the booking
  /// targeted at the selected broker, then enters the same live-update /
  /// offer-poll / negotiation loop. Payment happens only when negotiation
  /// resolves with the payment outcome.
  Future<void> _startBrokerSearch() async {
    if (_submitting) {
      return;
    }
    if (_bookingCreated) {
      if (!_postNegotiationPayment) {
        return;
      }
      _resetUnpaidPaymentBookingForRetry(searchMode: BookingSearchMode.broker);
    }
    if (!_validateScheduledDate()) {
      return;
    }
    if (!await _ensureFreshQuote() || !mounted) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.signInAgainToCreateBooking,
          ),
        ),
      );
      return;
    }
    if (_draft.selectedBrokerId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.chooseBrokerToContinue),
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
      _driverRequest = null;
      _findTruckRequests = const [];
      _findTruckRequestCount = 0;
      _findTruckDeclinedCount = 0;
      _paymentCompletionVisible = false;
      _draft = _draft.copyWith(searchMode: BookingSearchMode.broker);
    });
    _startFindTruckZoomOutLoop();

    try {
      final hasCoordinates = await _ensureFindTruckCoordinates();
      if (!hasCoordinates) {
        if (!mounted) {
          return;
        }
        setState(() {
          _submitting = false;
        });
        return;
      }

      await _ensurePrecisePincodes();
      final bookingPayload = _bookingPayload();
      debugPrint(
        'SSK.ClientBooking BrokerSearch payload '
        'search_mode=${bookingPayload['search_mode']} '
        'broker_id=${bookingPayload['broker_id']} '
        'pickup_lat=${bookingPayload['pickup_lat']} '
        'pickup_lng=${bookingPayload['pickup_lng']} '
        'drop_lat=${bookingPayload['drop_lat']} '
        'drop_lng=${bookingPayload['drop_lng']}',
      );

      final response = await ref
          .read(apiClientProvider)
          .createBooking(
            accessToken: session.tokens.accessToken,
            booking: bookingPayload,
            idempotencyKey: _buildIdempotencyKey(),
          );
      final bookingNumber = _extractBookingNumber(response);
      final bookingId = _extractBookingId(response);
      final resolvedBookingNumber = bookingNumber.isNotEmpty
          ? bookingNumber
          : await _fetchLatestBookingNumber(session.tokens.accessToken);

      if (!mounted) {
        return;
      }

      setState(() {
        _submitting = false;
        _bookingCreated = true;
        _bookingReference = resolvedBookingNumber;
        _activeBookingId = bookingId.isNotEmpty ? bookingId : _activeBookingId;
        _postNegotiationPayment = false;
      });
      if (_draft.isScheduled) {
        _stopFindTruckZoomOutLoop();
        _showScheduledBookingDonePage();
        return;
      }

      setState(() {
        _brokerOffers = const [];
        _brokerBookingStatus = null;
        _primaryBrokerOfferId = null;
        _brokerNegotiationOpen = false;
        _step = _BookingFlowStep.brokerSelection;
      });
      _startFindTruckZoomOutLoop();

      // Broker counters live in offers, never in driver-requests — the
      // driver-request loop (and its "finding drivers" sheet) must stay out
      // of broker mode. Cancel any stale subscription defensively.
      await _findTruckRequestSubscription?.cancel();
      _findTruckRequestSubscription = null;
      _findTruckPollTimer?.cancel();
      _findTruckPollTimer = null;
      await _startBrokerOfferUpdates(session.tokens.accessToken);
      await _loadBrokerOffers(silent: false);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _stopFindTruckZoomOutLoop();
      setState(() {
        _submitting = false;
      });
      _showBookingCreateError(error);
    }
  }

  Future<void> _startFindTruckSearch() async {
    if (_submitting) {
      return;
    }
    if (_bookingCreated) {
      if (!_postNegotiationPayment) {
        return;
      }
      _resetUnpaidPaymentBookingForRetry(
        searchMode: _isPartLoadSearchMode
            ? BookingSearchMode.partLoad
            : BookingSearchMode.truck,
      );
    }
    if (!_validateScheduledDate()) {
      return;
    }
    if (!await _ensureFreshQuote() || !mounted) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.signInAgainToCreateBooking,
          ),
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
      _driverRequest = null;
      _findTruckRequests = const [];
      _findTruckRequestCount = 0;
      _findTruckDeclinedCount = 0;
      _paymentCompletionVisible = false;
      _draft = _draft.copyWith(
        searchMode: _isPartLoadSearchMode
            ? BookingSearchMode.partLoad
            : BookingSearchMode.truck,
        selectedBrokerId: '',
        truckCategory: _isPartLoadSearchMode
            ? 'part'
            : (_draft.truckCategory.isEmpty
                  ? categoryForVehicleOption(_vehicle)
                  : _draft.truckCategory),
      );
    });
    _startFindTruckZoomOutLoop();

    try {
      final hasCoordinates = await _ensureFindTruckCoordinates();
      if (!hasCoordinates) {
        if (!mounted) {
          return;
        }
        setState(() {
          _submitting = false;
        });
        return;
      }

      await _ensurePrecisePincodes();
      final bookingPayload = _bookingPayload();
      debugPrint(
        'SSK.ClientBooking FindTruck payload '
        'search_mode=${bookingPayload['search_mode']} '
        'broker_id=${bookingPayload['broker_id']} '
        'search_radius_km=${bookingPayload['search_radius_km']} '
        'pickup_lat=${bookingPayload['pickup_lat']} '
        'pickup_lng=${bookingPayload['pickup_lng']} '
        'drop_lat=${bookingPayload['drop_lat']} '
        'drop_lng=${bookingPayload['drop_lng']}',
      );

      final response = await ref
          .read(apiClientProvider)
          .createBooking(
            accessToken: session.tokens.accessToken,
            booking: bookingPayload,
            idempotencyKey: _buildIdempotencyKey(),
          );
      final bookingNumber = _extractBookingNumber(response);
      final bookingId = _extractBookingId(response);
      final resolvedBookingNumber = bookingNumber.isNotEmpty
          ? bookingNumber
          : await _fetchLatestBookingNumber(session.tokens.accessToken);

      if (!mounted) {
        return;
      }

      setState(() {
        _submitting = false;
        _bookingCreated = true;
        _bookingReference = resolvedBookingNumber;
        _activeBookingId = bookingId.isNotEmpty ? bookingId : _activeBookingId;
        _postNegotiationPayment = false;
      });
      if (_draft.isScheduled) {
        _stopFindTruckZoomOutLoop();
        _showScheduledBookingDonePage();
        return;
      }

      setState(() {
        _step = _BookingFlowStep.brokerSelection;
      });
      _startFindTruckZoomOutLoop();

      await _startFindTruckLiveUpdates(session.tokens.accessToken);
      await _loadFindTruckDriverRequests(silent: false);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _stopFindTruckZoomOutLoop();
      setState(() {
        _submitting = false;
      });
      _showBookingCreateError(error);
    }
  }

  bool get _isFindTruckSearchActive =>
      _bookingCreated && !_postNegotiationPayment;

  bool get _isBrokerSearchMode =>
      (_draft.searchMode ?? BookingSearchMode.truck) ==
      BookingSearchMode.broker;

  /// Every received broker offer is declined — the loader must not spin
  /// forever with no feedback; the client has to pick another broker.
  bool get _brokerOffersAllDeclined =>
      _isBrokerSearchMode &&
      _bookingCreated &&
      !_postNegotiationPayment &&
      _brokerOffers.isNotEmpty &&
      _brokerOffers.every((offer) => offer.isDeclined);

  void _resetUnpaidPaymentBookingForRetry({
    BookingSearchMode? searchMode,
    _BookingFlowStep? step,
  }) {
    _findTruckPollTimer?.cancel();
    _findTruckPollTimer = null;
    _stopFindTruckZoomOutLoop();
    unawaited(_findTruckRequestSubscription?.cancel() ?? Future<void>.value());
    _findTruckRequestSubscription = null;
    _stopBrokerOfferUpdates();

    setState(() {
      _bookingCreated = false;
      _bookingReference = null;
      _activeBookingId = null;
      _driverRequest = null;
      _findTruckRequests = const [];
      _findTruckRequestCount = 0;
      _findTruckDeclinedCount = 0;
      _brokerOffers = const [];
      _brokerBookingStatus = null;
      _primaryBrokerOfferId = null;
      _brokerNegotiationOpen = false;
      _postNegotiationPayment = false;
      _paymentCompletionVisible = false;
      _cancellingFindTruckSearch = false;
      _selectedTruck = null;
      _draft = _draft.copyWith(
        searchMode: searchMode ?? _draft.searchMode,
        selectedBrokerId: searchMode == BookingSearchMode.truck
            ? ''
            : _draft.selectedBrokerId,
      );
      if (step != null) {
        _step = step;
      }
    });
  }

  void _startFindTruckZoomOutLoop({bool initialFit = true}) {
    _findTruckZoomTimer?.cancel();
    unawaited(_zoomOutForFindTruckSearch(initialFit: initialFit));
    _findTruckZoomTimer = Timer.periodic(const Duration(milliseconds: 1800), (
      _,
    ) {
      if (mounted) {
        unawaited(_zoomOutForFindTruckSearch());
      }
    });
  }

  void _stopFindTruckZoomOutLoop() {
    _findTruckZoomTimer?.cancel();
    _findTruckZoomTimer = null;
  }

  Future<void> _zoomOutForFindTruckSearch({bool initialFit = false}) async {
    if (_step == _BookingFlowStep.payment) {
      return;
    }
    final controller = _brokerMapController;
    if (controller == null) {
      return;
    }

    final bounds = _brokerRouteBounds();
    try {
      if (initialFit && bounds != null) {
        await controller.animateCamera(
          CameraUpdate.newLatLngBounds(bounds, 90),
        );
        await Future<void>.delayed(const Duration(milliseconds: 220));
      }
      await controller.animateCamera(CameraUpdate.zoomBy(-0.28));
    } catch (_) {
      // GoogleMap can reject camera updates while the platform view settles.
    }
  }

  Future<bool> _ensureFindTruckCoordinates() async {
    final hasPickup = _draft.pickupLat != null && _draft.pickupLng != null;
    final hasDrop = _draft.dropLat != null && _draft.dropLng != null;
    if (hasPickup && hasDrop) {
      return true;
    }

    final pickup = _fromController.text.trim();
    final drop = _toController.text.trim();
    if (pickup.isEmpty || drop.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.selectPickupDropOnMap),
        ),
      );
      return false;
    }

    await _resolveTypedCoordinates(pickup: pickup, drop: drop);
    if (!mounted) {
      return false;
    }

    final resolvedPickup = _draft.pickupLat != null && _draft.pickupLng != null;
    final resolvedDrop = _draft.dropLat != null && _draft.dropLng != null;
    if (resolvedPickup && resolvedDrop) {
      return true;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocalizations.of(context)!.couldNotResolvePickupDropCoordinates,
        ),
      ),
    );
    return false;
  }

  Future<void> _startFindTruckLiveUpdates(String accessToken) async {
    final bookingId = _activeBookingId;
    if (bookingId == null || bookingId.isEmpty) {
      return;
    }

    final socketService = ref.read(appSocketServiceProvider);
    await socketService.ensureConnected(accessToken: accessToken);

    await _findTruckRequestSubscription?.cancel();
    _findTruckRequestSubscription = socketService.driverRequestStream.listen((
      payload,
    ) {
      final payloadMap = _payloadAsMapLoose(payload);
      if (payloadMap == null) {
        return;
      }
      final payloadBookingId = _readString(payloadMap, const [
        'bookingId',
        'booking_id',
      ]);
      if (payloadBookingId == bookingId || payloadBookingId.isEmpty) {
        unawaited(_loadFindTruckDriverRequests(silent: true));
      }
    });

    _findTruckPollTimer?.cancel();
    _findTruckPollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) {
        unawaited(_loadFindTruckDriverRequests(silent: true));
      }
    });
  }

  Future<void> _loadFindTruckDriverRequests({required bool silent}) async {
    // Driver-requests belong to truck mode only — broker mode negotiates
    // through offers, so never open the "finding drivers" sheet here.
    if (_isBrokerSearchMode) {
      return;
    }
    final session = ref.read(authSessionProvider).valueOrNull;
    final bookingId = _activeBookingId;
    if (session == null || bookingId == null || bookingId.isEmpty) {
      return;
    }

    try {
      final response = await ref
          .read(apiClientProvider)
          .getDriverRequestsForBooking(
            accessToken: session.tokens.accessToken,
            bookingId: bookingId,
          );
      final requests = _driverRequestsFromResponse(response);
      // Web parity: only a fully accepted row promotes to the single-target
      // sheet. Everything else stays in the inline fan-out list.
      ClientBookingOffer? accepted;
      for (final request in requests) {
        if (request.normalizedStatus == 'accepted') {
          accepted = request;
          break;
        }
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _findTruckRequestCount = requests.length;
        _findTruckRequests = requests;
        _findTruckRequestsLive.value = requests;
        _findTruckOffersError = false;
        // Drop errors for rows that are gone; live ones keep theirs until
        // the user retries that card.
        _findTruckCardErrors.removeWhere(
          (id, _) => requests.every((row) => row.id != id),
        );
        _findTruckDeclinedCount = requests
            .where((request) => request.normalizedStatus == 'declined')
            .length;
        if (accepted != null) {
          _driverRequest = accepted;
        }
      });

      if (accepted != null) {
        _stopFindTruckZoomOutLoop();
        // Web parity handoff: the offers dialog closes and payment opens —
        // no stacked sheets, no staying put on the dialog.
        if (_findTruckOffersSheetOpen && mounted) {
          _findTruckOffersSheetOpen = false;
          Navigator.of(context).pop();
        }
        _findTruckPollTimer?.cancel();
        await _findTruckRequestSubscription?.cancel();
        if (!mounted) return;
        setState(() {
          _postNegotiationPayment = true;
          _findTruckRequests = const [];
          _findTruckRequestCount = 0;
          _findTruckDeclinedCount = 0;
          _step = _BookingFlowStep.payment;
        });
        unawaited(_loadAdvanceAmount());
        return;
      } else {
        // The offers dialog opens once per search, right at the start — it
        // shows searching, then cards, then the oops state, all in place.
        if (_isFindTruckSearchActive &&
            !_findTruckOffersAutoShown &&
            !_findTruckOffersSheetOpen) {
          _findTruckOffersAutoShown = true;
          unawaited(_showFindTruckOffersSheet());
        }
        if (_isFindTruckSearchActive && _findTruckZoomTimer == null) {
          _startFindTruckZoomOutLoop(initialFit: false);
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() => _findTruckOffersError = true);
        _bumpLiveFeed();
      }
      if (!mounted || silent) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  /// Web parity (FindTruckSearch.jsx "Search Again"): re-notifies nearby
  /// drivers server-side, then refreshes so fresh 'pending' rows show up
  /// immediately instead of waiting for the next poll.
  Future<void> _rebroadcastFindTruckSearch() async {
    if (_searchingFindTruckAgain) return;
    final session = ref.read(authSessionProvider).valueOrNull;
    final bookingId = _activeBookingId;
    if (session == null || bookingId == null || bookingId.isEmpty) return;
    setState(() {
      _searchingFindTruckAgain = true;
      _findTruckOffersError = false;
    });
    _searchingAgainLive.value = true;
    try {
      await ref
          .read(apiClientProvider)
          .rebroadcastBooking(
            accessToken: session.tokens.accessToken,
            bookingId: bookingId,
          );
      await _loadFindTruckDriverRequests(silent: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } finally {
      _searchingAgainLive.value = false;
      if (mounted) setState(() => _searchingFindTruckAgain = false);
    }
  }

  /// Broker-mode offer loop — mirrors the web BrokerNegotiation flow step by
  /// step: poll `GET /api/bookings/{id}/offers` every 4s plus live
  /// `job-request-updated` pushes, keep one sticky primary offer by rank,
  /// and open negotiation as soon as it is actionable by the client.
  /// Broker counters live in offers, never in driver-requests, which is why
  /// the driver-requests polling above can never see them.
  Future<void> _startBrokerOfferUpdates(String accessToken) async {
    final bookingId = _activeBookingId;
    if (bookingId == null || bookingId.isEmpty) {
      return;
    }

    final socketService = ref.read(appSocketServiceProvider);
    await socketService.ensureConnected(accessToken: accessToken);

    await _brokerOfferSubscription?.cancel();
    _brokerOfferSubscription = socketService.jobRequestStream.listen((payload) {
      final payloadMap = _payloadAsMapLoose(payload);
      if (payloadMap == null) {
        return;
      }
      final payloadBookingId = _readString(payloadMap, const [
        'bookingId',
        'booking_id',
      ]);
      final payloadOfferId = _readString(payloadMap, const [
        'id',
        'request_id',
      ]);
      if (payloadBookingId == bookingId ||
          payloadBookingId.isEmpty ||
          _brokerOffers.any((offer) => offer.id == payloadOfferId)) {
        unawaited(_loadBrokerOffers(silent: true));
      }
    });

    _brokerOffersPollTimer?.cancel();
    _brokerOffersPollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) {
        unawaited(_loadBrokerOffers(silent: true));
      }
    });
  }

  void _stopBrokerOfferUpdates() {
    _brokerOffersPollTimer?.cancel();
    _brokerOffersPollTimer = null;
    unawaited(_brokerOfferSubscription?.cancel() ?? Future<void>.value());
    _brokerOfferSubscription = null;
  }

  List<ClientBrokerOffer> _brokerOffersFromResponse(
    Map<String, dynamic> response,
  ) {
    final data = response['data'];
    final payload = data is Map<String, dynamic> ? data : response;
    final items =
        payload['offers'] ??
        payload['items'] ??
        payload['results'] ??
        payload['data'];
    final list = items is List ? items : const <dynamic>[];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ClientBrokerOffer.fromJson)
        .where((offer) => offer.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> _loadBrokerOffers({required bool silent}) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final bookingId = _activeBookingId;
    if (session == null || bookingId == null || bookingId.isEmpty) {
      return;
    }

    try {
      final response = await ref
          .read(apiClientProvider)
          .getBookingOffers(
            accessToken: session.tokens.accessToken,
            bookingId: bookingId,
          );
      final data = response['data'];
      final payload = data is Map<String, dynamic> ? data : response;
      final offers = _brokerOffersFromResponse(response);
      final bookingStatus = _readString(payload, const [
        'bookingStatus',
        'booking_status',
        'status',
      ]).trim().toLowerCase();

      if (!mounted) {
        return;
      }

      final primary = pickPrimaryBrokerOffer(offers, _primaryBrokerOfferId);
      final hadLiveOffers = _brokerOffers.any((offer) => !offer.isDeclined);
      setState(() {
        _brokerOffers = offers;
        if (bookingStatus.isNotEmpty) {
          _brokerBookingStatus = bookingStatus;
        }
        if (primary != null) {
          _primaryBrokerOfferId = primary.id;
        }
      });

      // Broker declined everything we had — a centered dialog (SnackBars
      // render behind the map bottom sheet), then back to broker selection.
      final allDeclined =
          offers.isNotEmpty && offers.every((offer) => offer.isDeclined);
      if (hadLiveOffers && allDeclined && mounted) {
        String declinedName = '';
        for (final offer in offers) {
          if (offer.brokerName.trim().isNotEmpty) {
            declinedName = offer.brokerName.trim();
            break;
          }
        }
        if (declinedName.isEmpty) {
          final selectedId = _draft.selectedBrokerId.trim();
          for (final broker in _eligibleBrokers) {
            if (broker.id == selectedId && broker.name.trim().isNotEmpty) {
              declinedName = broker.name.trim();
              break;
            }
          }
        }
        unawaited(_showBrokerDeclinedDialog(declinedName));
      }

      // Web parity: booking confirmed means a broker locked in — stop
      // watching and move to payment.
      if (_brokerBookingStatus == 'confirmed') {
        _stopBrokerOfferUpdates();
        _stopFindTruckZoomOutLoop();
        if (mounted && !_postNegotiationPayment) {
          setState(() {
            _postNegotiationPayment = true;
            _brokerOffers = const [];
          });
          unawaited(_loadAdvanceAmount());
          _goToPaymentAfterBrokerConfirm();
        }
        return;
      }

      if (primary != null &&
          !_brokerNegotiationOpen &&
          (primary.isCountered || primary.isYourTurnToConfirm)) {
        // Web parity: the sheet opens on broker action (counter / awaiting
        // your confirm) or your own tap — never on a plain pending offer
        // the broker hasn't touched yet.
        unawaited(_openBrokerOfferNegotiation(primary));
      }
    } catch (_) {
      // Silent polls stay silent; the loader keeps waiting for offers.
      if (!mounted || silent) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.couldNotLoadBrokerOffers),
        ),
      );
    }
  }

  void _goToPaymentAfterBrokerConfirm() {
    if (!mounted || _step == _BookingFlowStep.payment) {
      return;
    }
    setState(() {
      _step = _BookingFlowStep.payment;
    });
  }

  /// Centered decline notice (a SnackBar would render behind the map bottom
  /// sheet). Choosing another broker cancels the dead search and returns to
  /// the choose-trucks/brokers popup; dismissing leaves the inline declined
  /// card with the same action.
  Future<void> _showBrokerDeclinedDialog(String brokerName) async {
    if (!mounted || _brokerDeclinedDialogOpen) {
      return;
    }
    _brokerDeclinedDialogOpen = true;
    try {
      final l10n = AppLocalizations.of(context)!;
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            l10n.clientBookingBrokerDeclinedTitle,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          content: Text(
            brokerName.isEmpty
                ? l10n.clientBookingBrokerDeclinedBody
                : l10n.clientBookingBrokerDeclinedToast(brokerName),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.close),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(_cancelFindTruckSearch());
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2FA56E),
              ),
              child: Text(l10n.clientBookingChooseAnotherBroker),
            ),
          ],
        ),
      );
    } finally {
      _brokerDeclinedDialogOpen = false;
    }
  }

  Future<void> _openBrokerOfferNegotiation(ClientBrokerOffer offer) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final bookingId = _activeBookingId;
    if (session == null || bookingId == null || bookingId.isEmpty) {
      return;
    }
    if (_brokerNegotiationOpen) {
      return;
    }
    _brokerNegotiationOpen = true;
    final outcome = await showModalBottomSheet<_FindTruckNegotiationResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.46),
      enableDrag: false,
      isDismissible: false,
      useSafeArea: false,
      builder: (context) => _BrokerOfferNegotiationSheet(
        bookingId: bookingId,
        bookingNumber: _bookingReference,
        accessToken: session.tokens.accessToken,
        initialOffer: offer,
        askingPrice: _draft.amount,
      ),
    );
    if (!mounted) {
      return;
    }
    _brokerNegotiationOpen = false;

    if (outcome == _FindTruckNegotiationResult.payment) {
      _stopBrokerOfferUpdates();
      _stopFindTruckZoomOutLoop();
      await _findTruckRequestSubscription?.cancel();
      setState(() {
        _postNegotiationPayment = true;
        _brokerOffers = const [];
        _step = _BookingFlowStep.payment;
      });
      unawaited(_loadAdvanceAmount());
      return;
    }

    // Dismissed: keep polling so a broker counter reopens negotiation.
    if (_bookingCreated && !_postNegotiationPayment) {
      unawaited(_loadBrokerOffers(silent: true));
    }
  }

  Future<void> _cancelFindTruckSearch() async {
    if (_cancellingFindTruckSearch) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    final bookingId = _activeBookingId;

    setState(() {
      _cancellingFindTruckSearch = true;
    });

    try {
      _findTruckPollTimer?.cancel();
      _stopFindTruckZoomOutLoop();
      await _findTruckRequestSubscription?.cancel();
      _findTruckRequestSubscription = null;
      _stopBrokerOfferUpdates();

      if (session != null && bookingId != null && bookingId.isNotEmpty) {
        final brokerMode =
            (_draft.searchMode ?? BookingSearchMode.truck) ==
            BookingSearchMode.broker;
        await ref
            .read(apiClientProvider)
            .cancelBooking(
              accessToken: session.tokens.accessToken,
              id: bookingId,
              reason: brokerMode
                  ? 'Broker search cancelled by client'
                  // Sent to the API, not shown in the UI — keep it identical
                  // to the web client's reason string.
                  : 'No driver found within the search window',
            );
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _bookingCreated = false;
        _bookingReference = null;
        _activeBookingId = null;
        _driverRequest = null;
        _findTruckRequests = const [];
        _findTruckRequestCount = 0;
        _findTruckDeclinedCount = 0;
        _findTruckOffersError = false;
        _searchingFindTruckAgain = false;
        _findTruckOffersAutoShown = false;
        _findTruckActingId = null;
        _findTruckRequestsLive.value = const [];
        _findTruckActingLive.value = null;
        _searchingAgainLive.value = false;
        _postNegotiationPayment = false;
        _cancellingFindTruckSearch = false;
        _selectedTruck = null;
        _step = _BookingFlowStep.brokerSelection;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _animateTruckSearchSheetTo(_truckSheetNormalExtent);
        }
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cancellingFindTruckSearch = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cancellingFindTruckSearch = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  /// Cards-only bottom dialog for the live driver offers — the swipe deck
  /// plus a cross button, nothing else. Stays live via [_findTruckRequestsLive]
  /// so polls and socket pushes refresh the open sheet in place.
  Future<void> _showFindTruckOffersSheet() async {
    if (!mounted || _findTruckOffersSheetOpen) return;
    _findTruckOffersSheetOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: false,
      backgroundColor: Colors.transparent,
      enableDrag: false,
      isDismissible: false,
      builder: (context) => ValueListenableBuilder<List<ClientBookingOffer>>(
        valueListenable: _findTruckRequestsLive,
        builder: (context, requests, _) => ValueListenableBuilder<String?>(
          valueListenable: _findTruckActingLive,
          builder: (context, actingId, _) => ValueListenableBuilder<bool>(
            valueListenable: _searchingAgainLive,
            builder: (context, searchingAgain, _) => _FindTruckOffersSheet(
              requests: requests,
              totalCount: _findTruckRequestCount,
              actingId: actingId,
              onAccept: _acceptFindTruckRequest,
              onReject: _rejectFindTruckRequest,
              onCounter: _counterFindTruckRequest,
              errorFor: (id) => _findTruckCardErrors[id],
              onClose: _exitOffersToTrucks,
              onKeepSearching: _rebroadcastFindTruckSearch,
              searchingAgain: searchingAgain,
              offersError: _findTruckOffersError,
              onRetryOffers: () => _loadFindTruckDriverRequests(silent: false),
              truckCategory: _isPartLoadSearchMode
                  ? 'part'
                  : (_vehicle.id.isNotEmpty ? _vehicle.id : _vehicle.label),
            ),
          ),
        ),
      ),
    );
    _findTruckOffersSheetOpen = false;
  }

  /// Cross button / Go Back from the offers dialog: leave the search and
  /// land back on the Choose Trucks card.
  Future<void> _exitOffersToTrucks() async {
    if (_findTruckOffersSheetOpen) {
      _findTruckOffersSheetOpen = false;
      if (mounted) Navigator.of(context).pop();
    }
    await _cancelFindTruckSearch();
  }

  /// Inline fan-out card actions (web parity with DriverOfferCard): each live
  /// driver_requests row negotiates independently from the search overlay.
  Future<void> _acceptFindTruckRequest(ClientBookingOffer request) async {
    if (_findTruckActingId != null || !request.isActionableByClient) return;
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    _findTruckCardErrors.remove(request.id);
    setState(() => _findTruckActingId = request.id);
    _findTruckActingLive.value = request.id;
    try {
      await ref
          .read(apiClientProvider)
          .acceptDriverRequest(
            accessToken: session.tokens.accessToken,
            id: request.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.acceptedWaitingForDriverConfirm,
          ),
        ),
      );
      await _loadFindTruckDriverRequests(silent: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      _findTruckCardErrors[request.id] = userFacingError(error);
      _bumpLiveFeed();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } catch (error) {
      if (!mounted) return;
      final message = userFacingError(error);
      _findTruckCardErrors[request.id] = message;
      _bumpLiveFeed();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      _findTruckActingLive.value = null;
      if (mounted) setState(() => _findTruckActingId = null);
    }
  }

  Future<void> _rejectFindTruckRequest(ClientBookingOffer request) async {
    // Web parity: Decline is valid on every card state — only gate on busy.
    if (_findTruckActingId != null) return;
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    _findTruckCardErrors.remove(request.id);
    setState(() => _findTruckActingId = request.id);
    _findTruckActingLive.value = request.id;
    // Optimistic removal: the card drops instantly; the reload confirms.
    _findTruckRequestsLive.value = _findTruckRequestsLive.value
        .where((row) => row.id != request.id)
        .toList();
    try {
      await ref
          .read(apiClientProvider)
          .rejectDriverRequest(
            accessToken: session.tokens.accessToken,
            id: request.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.declinedDriverStillWaiting(
              request.brokerName.isNotEmpty
                  ? request.brokerName
                  : AppLocalizations.of(context)!.driver,
            ),
          ),
        ),
      );
      await _loadFindTruckDriverRequests(silent: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      _findTruckCardErrors[request.id] = userFacingError(error);
      // Restore the card via reload so the failure is visible inline.
      await _loadFindTruckDriverRequests(silent: true);
      _bumpLiveFeed();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } catch (error) {
      if (!mounted) return;
      final message = userFacingError(error);
      _findTruckCardErrors[request.id] = message;
      await _loadFindTruckDriverRequests(silent: true);
      _bumpLiveFeed();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      _findTruckActingLive.value = null;
      if (mounted) setState(() => _findTruckActingId = null);
    }
  }

  /// Returns true when the counter reached the backend (the card shows its
  /// "sent" state only then); false keeps the card on its slider for an
  /// instant inline retry.
  Future<bool> _counterFindTruckRequest(
    ClientBookingOffer request,
    double amount,
  ) async {
    if (_findTruckActingId != null) return false;
    if (amount <= 0) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.enterValidAmount)),
      );
      return false;
    }
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return false;
    _findTruckCardErrors.remove(request.id);
    setState(() => _findTruckActingId = request.id);
    _findTruckActingLive.value = request.id;
    try {
      await ref
          .read(apiClientProvider)
          .counterDriverRequest(
            accessToken: session.tokens.accessToken,
            id: request.id,
            amount: amount,
          );
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.fareChangeSent)),
      );
      await _loadFindTruckDriverRequests(silent: true);
      return true;
    } on ApiException catch (error) {
      if (!mounted) return false;
      _findTruckCardErrors[request.id] = userFacingError(error);
      _bumpLiveFeed();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
      return false;
    } catch (error) {
      if (!mounted) return false;
      final message = userFacingError(error);
      _findTruckCardErrors[request.id] = message;
      _bumpLiveFeed();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return false;
    } finally {
      _findTruckActingLive.value = null;
      if (mounted) setState(() => _findTruckActingId = null);
    }
  }

  Future<void> _next() async {
    switch (_step) {
      case _BookingFlowStep.location:
        if (_toController.text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context)!.enterDropLocation),
            ),
          );
          return;
        }
        await _resolveDistanceAndContinue();
        return;
      case _BookingFlowStep.itemDetails:
        await _onDetailsNext();
        return;
      case _BookingFlowStep.brokerSelection:
        return;
      case _BookingFlowStep.payment:
        setState(() {
          _draft = _draft.copyWith(
            selectedPaymentLabel: _selectedPaymentMethod.label,
          );
        });
        if (_postNegotiationPayment) {
          await _payExistingBooking();
        } else {
          await _submitBooking();
        }
        return;
      case _BookingFlowStep.waiting:
        return;
    }
  }

  void _acceptSelectedBroker(NearbyTruck truck) {
    setState(() {
      _selectedTruck = truck;
      _draft = _draft.copyWith(
        brokerId: truck.id,
        amount: _draft.amount > 0 ? _draft.amount : _priceValue(_vehicle.price),
      );
    });
    unawaited(_openNegotiationSheet(truck));
  }

  Future<void> _openNegotiationSheet(NearbyTruck truck) async {
    final basePrice = _draft.amount > 0
        ? _draft.amount
        : _priceValue(_vehicle.price);
    final lower = basePrice * 0.84;
    final upper = basePrice * 1.08;
    final initial = _draft.amount > 0
        ? _draft.amount.clamp(lower, upper).toDouble()
        : basePrice.clamp(lower, upper).toDouble();

    final outcome = await showModalBottomSheet<_DirectNegotiationOutcome?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _BrokerNegotiationSheet(
        truck: truck,
        minPrice: lower,
        maxPrice: upper,
        initialPrice: initial,
        onTrack: () => _navigateAfterNegotiation('/client/tracking'),
        onHome: _navigateHomeAfterNegotiation,
        onCreateRequest: (amount) =>
            _createDirectTruckRequestSession(truckId: truck.id, amount: amount),
      ),
    );

    if (!mounted || outcome == null) {
      return;
    }

    if (!outcome.accepted) {
      _goToClientHome();
      return;
    }

    setState(() {
      _bookingReference = outcome.bookingNumber;
      _activeBookingId = outcome.bookingId.isNotEmpty
          ? outcome.bookingId
          : _activeBookingId;
      _bookingCreated = true;
      _postNegotiationPayment = true;
      if (outcome.amount != null && outcome.amount! > 0) {
        _draft = _draft.copyWith(amount: outcome.amount!);
      }
      _step = _BookingFlowStep.payment;
    });
  }

  void _navigateAfterNegotiation(String location) {
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        router.go(location);
      });
      return;
    }
    router.go(location);
  }

  void _navigateHomeAfterNegotiation() {
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    if (!navigator.canPop()) {
      router.go('/client/home');
      return;
    }

    // Negotiation is opened above the booking sheet, so close both layers.
    navigator.pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && navigator.canPop()) {
        navigator.pop();
      }
      router.go('/client/home');
    });
  }

  Future<void> _handleTruckTap(NearbyTruck truck) async {
    if (_submitting || _bookingCreated) {
      return;
    }
    setState(() {
      _selectedTruck = truck;
    });

    final action = await _showTruckActionDialog(truck);
    if (!mounted || action == null) {
      return;
    }

    if (action == _TruckAction.continueBooking) {
      _acceptSelectedBroker(truck);
      return;
    }

    await _openNegotiationSheet(truck);
  }

  Future<_TruckAction?> _showTruckActionDialog(NearbyTruck truck) {
    return showDialog<_TruckAction>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          contentPadding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  truck.displayTitleWith(AppLocalizations.of(context)!),
                  style: Theme.of(dialogContext).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: dialogContext.colors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: const Icon(AppIcons.close_rounded),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 34,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                truck.displaySubtitle,
                style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                  color: dialogContext.colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              _buildTruckCategoryPicker(context),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(
                    AppIcons.local_shipping_rounded,
                    color: Color(0xFF2FA56E),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      truck.capacity.isNotEmpty
                          ? truck.capacity
                          : AppLocalizations.of(
                              dialogContext,
                            )!.clientBookingAvailableTruck,
                      style: Theme.of(dialogContext).textTheme.titleMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: dialogContext.colors.textPrimary,
                          ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(
                      dialogContext,
                    ).pop(_TruckAction.continueBooking),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2FA56E),
                    ),
                    child: Text(AppLocalizations.of(context)!.continueAction),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        Navigator.of(dialogContext).pop(_TruckAction.negotiate),
                    child: Text(AppLocalizations.of(context)!.negotiate),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _resolveDistanceAndContinue() async {
    if (_resolvingDistance) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.signInAgainToContinue),
        ),
      );
      return;
    }

    final pickup = _fromController.text.trim();
    final drop = _toController.text.trim();
    if (pickup.isEmpty || drop.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.enterPickupAndDropLocations,
          ),
        ),
      );
      return;
    }

    setState(() {
      _resolvingDistance = true;
    });

    ApiException? unserviceable;
    try {
      await _resolveTypedCoordinates(pickup: pickup, drop: drop);
      // Best-effort pincode enrichment right before the earliest geofence
      // check (validate-location). The same two codes come back from both
      // this and the final /api/bookings call — identical helper server-side.
      await _resolveMissingPincodes();
      await _refreshBrokerRoute();
      final resolvedTripType = _resolveTripTypeFromLocations(pickup, drop);
      final city = resolvedTripType == TripType.intraCity
          ? (_draft.city.isNotEmpty
                ? _draft.city
                : _deriveCityFromLocation(pickup, drop))
          : '';
      if (city.isNotEmpty || _draft.city.isNotEmpty) {
        if (!mounted) {
          return;
        }
        setState(() {
          _draft = _draft.copyWith(city: city, tripType: resolvedTripType);
        });
      } else {
        setState(() {
          _draft = _draft.copyWith(tripType: resolvedTripType);
        });
      }

      // Geofence whitelisting rides on the same endpoint the intra-city
      // "both in the same city" check uses (web BookTruck.jsx
      // handleValidateLocation). Pincodes are sent only when resolved — a
      // whitelist without them answers PINCODE_REQUIRED, whose message
      // already names the offending end. A failure throws [ApiException]
      // straight to this method's caller for a verbatim-message snackbar;
      // PINCODE_REQUIRED / PINCODE_NOT_SERVICEABLE must never be swallowed
      // by generic validation text.
      await ref
          .read(apiClientProvider)
          .validateBookingLocation(
            accessToken: session.tokens.accessToken,
            pickupLocation: pickup,
            dropLocation: drop,
            transportType: resolvedTripType == TripType.intraCity
                ? 'intra'
                : 'inter',
            city: resolvedTripType == TripType.intraCity
                ? (city.isNotEmpty ? city : _draft.city)
                : null,
            pickupPincode: _draft.pickupPincode,
            dropPincode: _draft.dropPincode,
          );

      // Web BookTruck.jsx parity: prefer a client-side estimate from the
      // pickup/drop (+ stops) coordinates. POST /api/config/distance is only
      // a fallback for when coordinates aren't known — its fake location
      // provider recognises just a few hardcoded city pairs and otherwise
      // answers 404 or distance 0, which left _draft.distance at 0 and
      // blocked every booking with "Couldn't confirm your route".
      double distance;
      int? durationMin;
      int? durationInTrafficMin;
      final coordinateDistance = _pickupLatLng != null && _dropLatLng != null
          ? _routeDistanceKm(_bookingRoutePoints())
          : null;
      if (coordinateDistance != null && coordinateDistance > 0) {
        distance = coordinateDistance;
      } else {
        final response = await ref
            .read(apiClientProvider)
            .getDistanceEstimate(
              accessToken: session.tokens.accessToken,
              pickup: pickup,
              drop: drop,
            );
        final data = response['data'];
        distance = _readDistanceValue(data, response);
        durationMin = _readIntValue(data, response, const [
          'durationMin',
          'duration_min',
        ]);
        durationInTrafficMin = _readIntValue(data, response, const [
          'durationInTrafficMin',
          'duration_in_traffic_min',
        ]);
      }
      final estimatedAmount = await _estimateBookingAmount(
        accessToken: session.tokens.accessToken,
        distance: distance,
        durationMin: durationMin,
        durationInTrafficMin: durationInTrafficMin,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _draft = _draft.copyWith(
          to: drop,
          from: pickup,
          city: city,
          tripType: resolvedTripType,
          vehicle: _vehicle,
          truckCategory: categoryForVehicleOption(_vehicle),
          isExpress: resolvedTripType == TripType.intraCity
              ? _draft.isExpress
              : false,
          expressSurcharge: resolvedTripType == TripType.intraCity
              ? _draft.expressSurcharge
              : 0,
          expressInsuranceIncluded: resolvedTripType == TripType.intraCity
              ? _draft.expressInsuranceIncluded
              : false,
          distance: distance,
          durationMin: durationMin,
          durationInTrafficMin: durationInTrafficMin,
          amount: estimatedAmount ?? _draft.amount,
        );
        _amountController.text = estimatedAmount == null
            ? _amountController.text
            : _priceInputText(estimatedAmount.toString());
        _selectedTruck = null;
        _step = _BookingFlowStep.brokerSelection;
      });
      _stopLocationStream();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      if (_isUnserviceableError(error)) {
        unserviceable = error;
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } finally {
      if (mounted) {
        setState(() {
          _resolvingDistance = false;
        });
      }
    }

    if (unserviceable != null && mounted) {
      await _handleUnserviceableLocation(unserviceable);
    }
  }

  /// Home quick-booking picks both ends before this screen opens and jumps
  /// straight to the weight step, so run the backend geofence check
  /// (validate-location) here rather than first learning about it at booking
  /// create. Only serviceability problems are surfaced; the city-mismatch
  /// half of the same endpoint is resolved later as before.
  Future<void> _validateSkippedLocations() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final pickup = _fromController.text.trim();
    final drop = _toController.text.trim();
    if (session == null || pickup.isEmpty || drop.isEmpty) {
      return;
    }
    try {
      await _resolveMissingPincodes();
      final tripType = _resolveTripTypeFromLocations(pickup, drop);
      await ref
          .read(apiClientProvider)
          .validateBookingLocation(
            accessToken: session.tokens.accessToken,
            pickupLocation: pickup,
            dropLocation: drop,
            transportType: tripType == TripType.intraCity ? 'intra' : 'inter',
            city: tripType == TripType.intraCity && _draft.city.isNotEmpty
                ? _draft.city
                : null,
            pickupPincode: _draft.pickupPincode,
            dropPincode: _draft.dropPincode,
          );
    } on ApiException catch (error) {
      if (!mounted) return;
      if (_isUnserviceableError(error)) {
        await _handleUnserviceableLocation(error);
      } else if (error.code == 'PINCODE_REQUIRED') {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
      }
    } catch (_) {
      // Booking create re-checks; don't block the weight step on a blip.
    }
  }

  /// Names the end the server's geofence rejected and lets the client fix it
  /// in place instead of reading a raw server message.
  Future<void> _handleUnserviceableLocation(ApiException error) async {
    final pickupPincode = _draft.pickupPincode.trim();
    final dropPincode = _draft.dropPincode.trim();
    // The server message names the failing end ("...the drop pincode.").
    final kind = error.message.toLowerCase().contains('drop')
        ? _LocationFieldKind.drop
        : _LocationFieldKind.pickup;
    final action = await _showUnserviceableLocationSheet(
      context,
      kind: kind,
      pincode: kind == _LocationFieldKind.pickup ? pickupPincode : dropPincode,
    );
    if (action != _UnserviceableAction.changeLocation || !mounted) {
      return;
    }
    final selection = await _openLocationDetailsScreen(kind);
    if (selection == null || !mounted) {
      return;
    }
    if (kind == _LocationFieldKind.pickup) {
      _applyDraftPickup(selection);
    } else {
      _applyDraftDrop(selection);
    }
    await _resolveDistanceAndContinue();
  }

  /// Replaces a picked/typed selection's draft fields — AND keeps the
  /// captured pincode in lockstep, since the pincode came from the *old*
  /// selection and can never be trusted for new address text (web parity:
  /// editing either location resets that end's pincode; an empty
  /// [GooglePlaceSelection.pincode] therefore clears it).
  void _applyDraftPickup(GooglePlaceSelection selection) {
    setState(() {
      _draft = _draft.copyWith(
        from: selection.formattedAddress,
        pickupLat: selection.latitude,
        pickupLng: selection.longitude,
        city: selection.city.isNotEmpty ? selection.city : _draft.city,
        pickupPincode: selection.pincode,
      );
      if (selection.formattedAddress.isNotEmpty) {
        _fromController.text = selection.formattedAddress;
      }
    });
  }

  /// See [_applyDraftPickup].
  void _applyDraftDrop(GooglePlaceSelection selection) {
    setState(() {
      _draft = _draft.copyWith(
        to: selection.formattedAddress,
        dropLat: selection.latitude,
        dropLng: selection.longitude,
        dropPincode: selection.pincode,
      );
      if (selection.formattedAddress.isNotEmpty) {
        _toController.text = selection.formattedAddress;
      }
    });
  }

  /// The geofence whitelist reads a pincode off both ends before the
  /// validate-location call. For points we have coordinates for but whose
  /// selection never resolved a pincode (a map tap that landed on a Plus
  /// Code result, the cached current-location fix), best-effort reverse
  /// geocode just that end and scan past Plus-Code entries for one carrying
  /// a `postal_code`. Results without one stay empty — the server then
  /// answers `PINCODE_REQUIRED` with guidance the user can act on.
  Future<void> _resolveMissingPincodes() async {
    if (_draft.pickupPincode.trim().isEmpty && _draft.pickupLat != null) {
      try {
        final selection = await ref
            .read(googlePlacesServiceProvider)
            .reverseGeocodeSelection(
              latitude: _draft.pickupLat!,
              longitude: _draft.pickupLng!,
            );
        if (mounted && selection.pincode.trim().isNotEmpty) {
          setState(() {
            _draft = _draft.copyWith(pickupPincode: selection.pincode);
          });
        }
      } catch (_) {
        // No pincode is a fine outcome; the server reports it precisely.
      }
    }
    if (_draft.dropPincode.trim().isEmpty && _draft.dropLat != null) {
      try {
        final selection = await ref
            .read(googlePlacesServiceProvider)
            .reverseGeocodeSelection(
              latitude: _draft.dropLat!,
              longitude: _draft.dropLng!,
            );
        if (mounted && selection.pincode.trim().isNotEmpty) {
          setState(() {
            _draft = _draft.copyWith(dropPincode: selection.pincode);
          });
        }
      } catch (_) {
        // Same as above — optional enrichment only.
      }
    }
    if (!mounted) {
      return;
    }
  }

  Future<void> _ensurePrecisePincodes() async {
    await _resolveMissingPincodes();
    if (!mounted) return;
    final service = ref.read(googlePlacesServiceProvider);
    GooglePlaceSelection? pickup;
    GooglePlaceSelection? drop;
    try {
      if (_draft.pickupPincode.trim().isEmpty &&
          _draft.from.trim().isNotEmpty) {
        pickup = await service.geocodeAddress(address: _draft.from);
      }
      if (_draft.dropPincode.trim().isEmpty && _draft.to.trim().isNotEmpty) {
        drop = await service.geocodeAddress(address: _draft.to);
      }
    } catch (_) {
      return;
    }
    if (!mounted) return;
    if ((pickup?.pincode ?? '').isNotEmpty ||
        (drop?.pincode ?? '').isNotEmpty) {
      setState(() {
        _draft = _draft.copyWith(
          pickupPincode: pickup?.pincode ?? _draft.pickupPincode,
          dropPincode: drop?.pincode ?? _draft.dropPincode,
        );
      });
    }
  }

  Future<void> _resolveTypedCoordinates({
    required String pickup,
    required String drop,
  }) async {
    final service = ref.read(googlePlacesServiceProvider);
    final pickupNeedsResolution =
        _draft.pickupLat == null || _draft.pickupLng == null;
    final dropNeedsResolution =
        _draft.dropLat == null || _draft.dropLng == null;

    GooglePlaceSelection? pickupSelection;
    if (pickupNeedsResolution) {
      pickupSelection = await service.geocodeAddress(address: pickup);
    }

    GooglePlaceSelection? dropSelection;
    if (dropNeedsResolution) {
      dropSelection = await service.geocodeAddress(address: drop);
    }

    if (!mounted) {
      return;
    }

    setState(() {
      if (pickupSelection != null &&
          pickupSelection.latitude != null &&
          pickupSelection.longitude != null) {
        _draft = _draft.copyWith(
          from: pickupSelection.formattedAddress.isNotEmpty
              ? pickupSelection.formattedAddress
              : pickup,
          pickupLat: pickupSelection.latitude,
          pickupLng: pickupSelection.longitude,
          city: pickupSelection.city.isNotEmpty
              ? pickupSelection.city
              : _draft.city,
          // Typed/renamed text invalidates the previously captured pincode
          // — the fresh geocode result is the only trustworthy source.
          pickupPincode: pickupSelection.pincode,
          clearPickupPincode: true,
        );
        if (pickupSelection.formattedAddress.isNotEmpty) {
          _fromController.text = pickupSelection.formattedAddress;
        }
      }

      if (dropSelection != null &&
          dropSelection.latitude != null &&
          dropSelection.longitude != null) {
        _draft = _draft.copyWith(
          to: dropSelection.formattedAddress.isNotEmpty
              ? dropSelection.formattedAddress
              : drop,
          dropLat: dropSelection.latitude,
          dropLng: dropSelection.longitude,
          dropPincode: dropSelection.pincode,
          clearDropPincode: true,
        );
        if (dropSelection.formattedAddress.isNotEmpty) {
          _toController.text = dropSelection.formattedAddress;
        }
      }
    });
  }

  Future<void> _useCurrentLocationForPickup() async {
    if (_resolvingCurrentLocation) {
      return;
    }

    // Fast path: reuse the login-prefetched fix — no "Locating..." wait.
    final cached = ref.read(userLocationProvider).valueOrNull;
    if (cached != null && cached.isFresh && cached.address.isNotEmpty) {
      setState(() {
        final city = _deriveCityFromLocation(cached.address, '');
        _draft = _draft.copyWith(
          from: cached.address,
          pickupLat: cached.latitude,
          pickupLng: cached.longitude,
          city: city.isNotEmpty ? city : _draft.city,
          // The cached fix carries no pincode; clear any stale one and let
          // the continue-time _resolveMissingPincodes best-effort refill it.
          clearPickupPincode: true,
        );
        _fromController.text = cached.address;
      });
      ref.read(userLocationProvider.notifier).refreshInBackground();
      return;
    }

    setState(() {
      _resolvingCurrentLocation = true;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.turnOnLocationServices),
          ),
        );
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.locationPermissionNeeded,
            ),
          ),
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final service = ref.read(googlePlacesServiceProvider);
      final resolved = await service.reverseGeocodeSelection(
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted) return;

      final address = resolved.formattedAddress;
      if (address.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.couldNotResolveCurrentAddress,
            ),
          ),
        );
        return;
      }

      setState(() {
        final city = _deriveCityFromLocation(address, '');
        _draft = _draft.copyWith(
          from: address,
          pickupLat: position.latitude,
          pickupLng: position.longitude,
          city: city.isNotEmpty ? city : _draft.city,
          pickupPincode: resolved.pincode,
          clearPickupPincode: true,
        );
        _fromController.text = address;
      });
      ref
          .read(userLocationProvider.notifier)
          .cache(
            latitude: position.latitude,
            longitude: position.longitude,
            address: address,
            accuracy: position.accuracy,
          );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } finally {
      if (mounted) {
        setState(() {
          _resolvingCurrentLocation = false;
        });
      }
    }
  }

  /// What the current amount was quoted for (truck category incl. Part,
  /// transport type, express, pickup/drop/stops and distance). Web parity
  /// with BookTruck.jsx's stale-quote check: if any input changed since the
  /// quote, the amount must not be submitted as-is.
  String? _quotedSignature;

  bool get _isPartLoadQuote =>
      (_draft.searchMode ?? BookingSearchMode.truck) ==
      BookingSearchMode.partLoad;

  String _quoteCategory() =>
      _isPartLoadQuote ? 'part' : categoryForVehicleOption(_vehicle);

  String _quoteSignature(double distance) {
    String point(LatLng? p) => p == null
        ? '-'
        : '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}';
    return [
      _quoteCategory(),
      _draft.transportType,
      _draft.transportType == 'intra' && _draft.isExpress,
      point(_pickupLatLng),
      point(_dropLatLng),
      for (final stop in _draft.loadingStops) point(stop.latLng),
      for (final stop in _draft.unloadingStops) point(stop.latLng),
      distance.toStringAsFixed(1),
    ].join('|');
  }

  /// Distance the booking would be priced on right now: the chained
  /// pickup → stops → drop distance when stops exist, else the quoted
  /// pickup → drop distance (same choice the location step makes).
  double? _currentQuoteDistance() {
    final hasStops =
        _draft.loadingStops.isNotEmpty || _draft.unloadingStops.isNotEmpty;
    if (hasStops) return _routeDistanceKm(_bookingRoutePoints());
    if (_draft.distance > 0) return _draft.distance;
    // Web parity: derive it from coordinates rather than blocking.
    if (_pickupLatLng == null || _dropLatLng == null) return null;
    return _routeDistanceKm(_bookingRoutePoints());
  }

  /// Web parity (BookTruck.jsx handleConfirm): never create a booking on a
  /// missing or out-of-date price. Web blocks and asks the client to tap
  /// again once its quote effect catches up; this app re-quotes right here
  /// and only continues if a fresh, non-zero price comes back.
  Future<bool> _ensureFreshQuote() async {
    final l10n = AppLocalizations.of(context)!;
    void notice(String message) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }

    final distance = _currentQuoteDistance();
    if (distance == null || distance <= 0) {
      notice(l10n.quoteRouteUnconfirmed);
      return false;
    }
    if (_draft.amount > 0 && _quotedSignature == _quoteSignature(distance)) {
      return true;
    }
    final accessToken =
        ref.read(authSessionProvider).valueOrNull?.tokens.accessToken ?? '';
    if (accessToken.isEmpty) return false;
    final amount = await _estimateBookingAmount(
      accessToken: accessToken,
      distance: distance,
      durationMin: _draft.durationMin,
      durationInTrafficMin: _draft.durationInTrafficMin,
    );
    if (!mounted) return false;
    if (amount == null || amount <= 0) {
      notice(l10n.quoteNotReady);
      return false;
    }
    setState(() {
      _draft = _draft.copyWith(distance: distance, amount: amount);
      _amountController.text = _priceInputText(amount.toString());
    });
    return true;
  }

  Future<double?> _estimateBookingAmount({
    required String accessToken,
    required double distance,
    required int? durationMin,
    required int? durationInTrafficMin,
  }) async {
    // Web parity (BookTruck.jsx quote effect): Part Truck is quoted like any
    // other truck type, just with `truck_category: "part"`. Skipping it used
    // to create Part Truck bookings at ₹0 (the Part card zeroes the amount
    // and goes straight to booking creation).
    final isPart = _isPartLoadQuote;
    try {
      final payload = <String, dynamic>{
        'distance': distance,
        'truck_category': _quoteCategory(),
        'transport_type': _draft.transportType,
        if (!isPart) 'truck_type': _vehicle.label,
        'is_express': _draft.transportType == 'intra'
            ? _draft.isExpress
            : false,
        if (_draft.pickupLat != null) 'pickup_lat': _draft.pickupLat,
        if (_draft.pickupLng != null) 'pickup_lng': _draft.pickupLng,
      };
      if (durationMin != null) {
        payload['duration_min'] = durationMin;
      }
      if (durationInTrafficMin != null) {
        payload['duration_in_traffic_min'] = durationInTrafficMin;
      }
      final response = await ref
          .read(apiClientProvider)
          .estimatePricing(accessToken: accessToken, payload: payload);
      if (mounted) {
        final data = response['data'];
        final amount = _readMoneyValue(data, response);
        if (amount > 0) _quotedSignature = _quoteSignature(distance);
        setState(() {
          _haltingNote = _haltingNoteFromQuote(response);
          _draft = _draft.copyWith(
            amount: amount > 0 ? amount : _draft.amount,
            isExpress: _draft.transportType == 'intra' && _draft.isExpress,
            expressSurcharge:
                _readDoubleValue(data, response, const [
                  'expressSurcharge',
                  'express_surcharge',
                ]) ??
                0,
            expectedDeliveryHours: _readDoubleValue(data, response, const [
              'expectedDeliveryHours',
              'expected_delivery_hours',
            ]),
            estimatedDeliveryDate: _readDateTimeValue(data, response, const [
              'estimatedDeliveryDate',
              'estimated_delivery_date',
            ]),
            estimatedDeliveryDays: _readIntValue(data, response, const [
              'estimatedDeliveryDays',
              'estimated_delivery_days',
            ]),
            expressInsuranceIncluded: _readBool(
              data is Map<String, dynamic>
                  ? (data['expressInsuranceIncluded'] ??
                        data['express_insurance_included'])
                  : (response['expressInsuranceIncluded'] ??
                        response['express_insurance_included']),
            ),
          );
        });
      }
      return _readMoneyValue(response['data'], response);
    } catch (_) {
      if (mounted) {
        setState(() {
          _haltingNote = null;
        });
      }
      return null;
    }
  }

  String? _haltingNoteFromQuote(Map<String, dynamic> response) {
    final data = response['data'];
    final halting = data is Map<String, dynamic>
        ? data['halting']
        : response['halting'];
    if (halting is! Map<String, dynamic>) {
      return null;
    }
    final graceHours = _readNumberLoose(
      halting['graceHours'] ?? halting['grace_hours'],
    );
    final rate = _readNumberLoose(
      halting['ratePerHour'] ?? halting['rate_per_hour'],
    );
    if (graceHours <= 0 || rate <= 0) {
      return null;
    }
    return AppLocalizations.of(context)!.clientBookingFreeHaltingNote(
      graceHours.toStringAsFixed(graceHours % 1 == 0 ? 0 : 1),
      _formatRupees(rate),
    );
  }

  Future<void> _setExpressDelivery(bool enabled) async {
    if (!enabled) {
      setState(() {
        _draft = _draft.copyWith(
          isExpress: false,
          expressSurcharge: 0,
          expressInsuranceIncluded: false,
        );
      });
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.signInAgainToContinue),
        ),
      );
      return;
    }

    final canUseExpress = await _ensureExpressEligible(
      accessToken: session.tokens.accessToken,
    );
    if (!canUseExpress) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.expressAvailableForIntraCity,
          ),
        ),
      );
      return;
    }

    setState(() {
      _loadingExpressQuote = true;
      _draft = _draft.copyWith(
        isExpress: enabled,
        expressSurcharge: _draft.expressSurcharge,
        expressInsuranceIncluded: _draft.expressInsuranceIncluded,
      );
    });

    if (_draft.distance <= 0) {
      if (mounted) {
        setState(() {
          _loadingExpressQuote = false;
        });
      }
      return;
    }

    final estimatedAmount = await _estimateBookingAmount(
      accessToken: session.tokens.accessToken,
      distance: _draft.distance,
      durationMin: _draft.durationMin,
      durationInTrafficMin: _draft.durationInTrafficMin,
    );
    if (!mounted) return;
    setState(() {
      _loadingExpressQuote = false;
      if (estimatedAmount != null && estimatedAmount > 0) {
        _amountController.text = _priceInputText(estimatedAmount.toString());
      }
    });
  }

  Future<bool> _ensureExpressEligible({required String accessToken}) async {
    if (_draft.transportType == 'intra') {
      return true;
    }

    final pickup = _draft.from.isNotEmpty
        ? _draft.from
        : _fromController.text.trim();
    final drop = _draft.to.isNotEmpty ? _draft.to : _toController.text.trim();
    if (pickup.isEmpty || drop.isEmpty) {
      return false;
    }

    final city = _draft.city.isNotEmpty
        ? _draft.city
        : _deriveCityFromLocation(pickup, drop);
    try {
      final validation = await ref
          .read(apiClientProvider)
          .validateBookingLocation(
            accessToken: accessToken,
            pickupLocation: pickup,
            dropLocation: drop,
            transportType: 'intra',
            city: city.isNotEmpty ? city : null,
          );
      if (validation['success'] == false) {
        return false;
      }
      if (mounted) {
        setState(() {
          _draft = _draft.copyWith(
            tripType: TripType.intraCity,
            city: city.isNotEmpty ? city : _draft.city,
          );
        });
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _submitBooking() async {
    if (_submitting || _bookingCreated) {
      return;
    }
    if (!_validateScheduledDate()) {
      return;
    }
    if (!await _ensureFreshQuote() || !mounted) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.signInAgainToCreateBooking,
          ),
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
    });

    try {
      final response = await ref
          .read(apiClientProvider)
          .createBooking(
            accessToken: session.tokens.accessToken,
            booking: _bookingPayload(),
            idempotencyKey: _buildIdempotencyKey(),
          );
      final bookingNumber = _extractBookingNumber(response);
      final bookingId = _extractBookingId(response);
      final resolvedBookingNumber = bookingNumber.isNotEmpty
          ? bookingNumber
          : await _fetchLatestBookingNumber(session.tokens.accessToken);

      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
        _bookingCreated = true;
        _bookingReference = resolvedBookingNumber;
        _activeBookingId = bookingId.isNotEmpty ? bookingId : _activeBookingId;
      });
      await _showBookingCompleteAndRedirect();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
      });
      _showBookingCreateError(error);
    }
  }

  Future<void> _payExistingBooking() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final bookingId = _activeBookingId;
    if (session == null || bookingId == null || bookingId.isEmpty) {
      return;
    }

    // Web parity (RequestDriver.jsx): Pay Now always goes through the
    // gateway, whatever the account's billing type. Postpaid clients pick
    // "To Be Billed" themselves instead of being silently skipped past it.
    final selectedMethod = _selectedPaymentMethod;
    setState(() {
      _submitting = true;
    });
    if (selectedMethod == PaymentMethod.payLater) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _bookingCreated = true;
      });
      await _showBookingCompleteAndRedirect();
      return;
    }
    if (selectedMethod == PaymentMethod.toBeBilled) {
      try {
        await ref
            .read(apiClientProvider)
            .markBookingToBeBilled(
              accessToken: session.tokens.accessToken,
              id: bookingId,
            );
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _bookingCreated = true;
        });
        await _showBookingCompleteAndRedirect();
      } on ApiException catch (error) {
        if (!mounted) return;
        setState(() {
          _submitting = false;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
      }
      return;
    }
    if (selectedMethod == PaymentMethod.wallet) {
      try {
        await ref
            .read(apiClientProvider)
            .payBookingFromWallet(
              accessToken: session.tokens.accessToken,
              bookingId: bookingId,
              payType: 'full',
            );
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _bookingCreated = true;
        });
        await _showBookingCompleteAndRedirect();
      } on ApiException catch (error) {
        if (!mounted) return;
        setState(() => _submitting = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
      }
      return;
    }

    final payType = selectedMethod == PaymentMethod.advance
        ? 'advance'
        : 'full';

    try {
      final paymentGateway = BookingPaymentGateway(
        apiClient: ref.read(apiClientProvider),
      );
      await paymentGateway.payBooking(
        accessToken: session.tokens.accessToken,
        bookingId: bookingId,
        payType: payType,
        contact: session.user.phone,
        email: session.user.email,
        description: selectedMethod == PaymentMethod.advance
            ? 'Advance payment'
            : 'Booking payment',
        context: context,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
        _bookingCreated = true;
      });
      await _showBookingCompleteAndRedirect();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  Future<void> _showBookingCompleteAndRedirect() async {
    if (!mounted) {
      return;
    }
    setState(() {
      _submitting = false;
      _paymentCompletionVisible = true;
    });

    await Future<void>.delayed(const Duration(milliseconds: 1450));
    if (!mounted) {
      return;
    }

    _bottomNavVisibleController.state = true;
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        router.go('/client/delivery');
      });
      return;
    }
    router.go('/client/delivery');
  }

  void _showScheduledBookingDonePage() {
    if (!mounted) {
      return;
    }
    setState(() {
      _submitting = false;
      _paymentCompletionVisible = false;
      _step = _BookingFlowStep.payment;
    });
  }

  Future<_DirectRequestSession?> _createDirectTruckRequestSession({
    required String truckId,
    required double amount,
  }) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      throw StateError(
        AppLocalizations.of(context)!.signInAgainToCreateBooking,
      );
    }
    if (!_validateScheduledDate()) {
      throw StateError(AppLocalizations.of(context)!.chooseFuturePickupTime);
    }

    setState(() {
      _draft = _draft.copyWith(brokerId: truckId, amount: amount);
    });

    final Map<String, dynamic> response;
    try {
      response = await ref
          .read(apiClientProvider)
          .createBooking(
            accessToken: session.tokens.accessToken,
            booking: _bookingPayload(),
            idempotencyKey: _buildIdempotencyKey(),
          );
    } on ApiException catch (error) {
      if (mounted) {
        _showBookingCreateError(error);
      }
      rethrow;
    }
    final bookingNumber = _extractBookingNumber(response);
    final bookingId = _extractBookingId(response);
    final resolvedBookingNumber = bookingNumber.isNotEmpty
        ? bookingNumber
        : await _fetchLatestBookingNumber(session.tokens.accessToken);

    ClientBookingOffer? driverRequest;
    if (bookingId.isNotEmpty && truckId.trim().isNotEmpty) {
      try {
        final requestResponse = await ref
            .read(apiClientProvider)
            .requestTruckForBooking(
              accessToken: session.tokens.accessToken,
              bookingId: bookingId,
              truckId: truckId,
            );
        driverRequest = _extractDriverRequest(requestResponse);
      } catch (_) {
        driverRequest = null;
      }
    }

    if (mounted) {
      setState(() {
        _bookingReference = resolvedBookingNumber;
        _activeBookingId = bookingId.isNotEmpty ? bookingId : _activeBookingId;
      });
    }

    return _DirectRequestSession(
      bookingId: bookingId,
      bookingNumber: resolvedBookingNumber,
      request: driverRequest,
    );
  }

  Map<String, dynamic> _bookingPayload() {
    final scheduled = _draft.isScheduled
        ? (_draft.scheduledDate ?? DateTime.now().add(const Duration(hours: 3)))
        : DateTime.now();
    final mode = _draft.searchMode;
    return <String, dynamic>{
      'pickup_location': _draft.from,
      'pickup_lat': _draft.pickupLat ?? 0,
      'pickup_lng': _draft.pickupLng ?? 0,
      // Geofence pincode whitelist — omitted wholesale (web parity) when the
      // user only picked a city-level place or a map point that reverse
      // geocoded without a postal_code component. The final booking-create
      // check is the real lock; validate-location was just early UX.
      if (_draft.pickupPincode.trim().isNotEmpty)
        'pickup_pincode': _draft.pickupPincode.trim(),
      'drop_location': _draft.to,
      'drop_lat': _draft.dropLat ?? 0,
      'drop_lng': _draft.dropLng ?? 0,
      if (_draft.dropPincode.trim().isNotEmpty)
        'drop_pincode': _draft.dropPincode.trim(),
      if (_draft.loadingStops.isNotEmpty)
        'add_loading_location': _draft.loadingStops
            .map((stop) => stop.toPayload())
            .toList(growable: false),
      if (_draft.unloadingStops.isNotEmpty)
        'add_unloading_location': _draft.unloadingStops
            .map((stop) => stop.toPayload())
            .toList(growable: false),
      'truck_type': _draft.truckType,
      'truck_category': _draft.truckCategory.isEmpty
          ? categoryForVehicleOption(_vehicle)
          : _draft.truckCategory,
      if (TruckBodyType.normalize(_draft.truckBodyType).isNotEmpty)
        'truck_body_type': TruckBodyType.normalize(_draft.truckBodyType),
      'city': _draft.transportType == 'intra'
          ? _draft.city.isNotEmpty
                ? _draft.city
                : _deriveCityFromLocation(_draft.from, _draft.to)
          : _draft.city,
      'weight': _draft.weight,
      'weight_unit': _draft.weightUnit,
      'quantity': _draft.quantity,
      'material': _draft.material,
      'billed_to': _draft.billedTo,
      if (_draft.billedTo == 'receiver') ...{
        'billing_party_name': _draft.billingPartyName.trim(),
        'billing_party_gstin': _draft.billingPartyGstin.trim().toUpperCase(),
      },
      'eway_bill_number': _draft.ewayBillNumber.trim(),
      if (_draft.additionalNotes.trim().isNotEmpty)
        'notes': _draft.additionalNotes.trim(),
      'transport_type': _draft.transportType,
      'scheduled_date': scheduled.toUtc().toIso8601String(),
      if (_draft.isScheduled) 'is_scheduled': true,
      // Scheduled (Book Later) bookings are always full truck, never
      // part-load, but the audience choice remains independent like web:
      // truck fan-out or one selected broker, broadcast later by backend.
      if (_draft.isScheduled && mode == BookingSearchMode.broker) ...{
        'search_mode': 'broker',
        'broker_id': _draft.selectedBrokerId,
      } else if (_draft.isScheduled) ...{
        'search_mode': 'truck',
        'search_radius_km': _draft.searchRadiusKm.clamp(0.5, 200).toDouble(),
      } else if (mode == BookingSearchMode.partLoad) ...{
        'truck_category': 'part',
        'search_mode': 'part_load',
        if (_draft.partTruckSizeCategory.trim().isNotEmpty)
          'part_truck_size_category': _draft.partTruckSizeCategory.trim(),
      } else if (mode == BookingSearchMode.truck) ...{
        'search_mode': 'truck',
        'search_radius_km': _draft.searchRadiusKm.clamp(0.5, 200).toDouble(),
      } else if (mode == BookingSearchMode.broker) ...{
        'search_mode': 'broker',
        'broker_id': _draft.selectedBrokerId,
      },
      'distance': _draft.distance,
      if (_draft.durationMin != null) 'duration_min': _draft.durationMin,
      if (_draft.durationInTrafficMin != null)
        'duration_in_traffic_min': _draft.durationInTrafficMin,
      'is_express': _draft.transportType == 'intra' ? _draft.isExpress : false,
      'amount': _draft.amount,
      'payment_status': 'pending',
    };
  }

  bool _validateScheduledDate() {
    if (!_draft.isScheduled) {
      return true;
    }
    final scheduled = _draft.scheduledDate;
    if (scheduled == null || !scheduled.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.chooseFuturePickupTime),
        ),
      );
      return false;
    }
    return true;
  }

  String _buildIdempotencyKey() {
    final payload = <String, dynamic>{
      ..._bookingPayload(),
      'attempted_at': DateTime.now().microsecondsSinceEpoch,
    };
    final normalized = payload.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join('|');
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final hash = normalized.hashCode.abs().toRadixString(36);
    final random = Random().nextInt(1 << 32).toRadixString(36);
    return '$timestamp-$hash-$random';
  }

  String _deriveCityFromLocation(String pickup, String drop) {
    String cityFromAddress(String value) {
      final segments = value
          .split(',')
          .map((segment) => segment.trim())
          .where((segment) => segment.isNotEmpty)
          .toList(growable: false);
      if (segments.length >= 2) {
        return segments[1];
      }
      if (segments.isNotEmpty) {
        return segments.first;
      }
      return '';
    }

    final pickupCity = cityFromAddress(pickup);
    if (pickupCity.isNotEmpty) {
      return pickupCity;
    }
    return cityFromAddress(drop);
  }

  TripType _resolveTripTypeFromLocations(String pickup, String drop) {
    String cityFromAddress(String value) {
      final segments = value
          .split(',')
          .map((segment) => segment.trim())
          .where((segment) => segment.isNotEmpty)
          .toList(growable: false);
      if (segments.length >= 2) {
        return segments[1].toLowerCase();
      }
      if (segments.isNotEmpty) {
        return segments.first.toLowerCase();
      }
      return '';
    }

    final pickupCity = cityFromAddress(pickup);
    final dropCity = cityFromAddress(drop);
    if (pickupCity.isEmpty || dropCity.isEmpty) {
      return _draft.tripType;
    }
    return pickupCity == dropCity ? TripType.intraCity : TripType.interCity;
  }

  Future<String> _fetchLatestBookingNumber(String accessToken) async {
    final response = await ref
        .read(apiClientProvider)
        .getBookings(accessToken: accessToken, page: 1, limit: 20);
    final bookingsPage = ClientBookingPage.fromJson(response);
    if (bookingsPage.bookings.isEmpty) {
      return '';
    }

    final candidates = bookingsPage.bookings
        .where(_matchesDraftBooking)
        .toList();
    final booking = candidates.isNotEmpty
        ? candidates.first
        : bookingsPage.bookings.first;
    return booking.bookingNumber.isNotEmpty
        ? booking.bookingNumber
        : (booking.bookingRef.isNotEmpty ? booking.bookingRef : booking.id);
  }

  bool _matchesDraftBooking(ClientBooking booking) {
    final draftPickup = _draft.from.trim().toLowerCase();
    final draftDrop = _draft.to.trim().toLowerCase();
    final draftMaterial = _draft.material.trim().toLowerCase();
    final draftAmount = _draft.amount.toStringAsFixed(2);
    final bookingAmount = booking.amountText.replaceAll(RegExp(r'[^0-9.]'), '');
    return booking.pickupLocation.trim().toLowerCase() == draftPickup &&
        booking.dropoffLocation.trim().toLowerCase() == draftDrop &&
        (draftMaterial.isEmpty ||
            booking.packageName.trim().toLowerCase().contains(draftMaterial) ||
            booking.raw['material']?.toString().trim().toLowerCase() ==
                draftMaterial) &&
        (bookingAmount.isEmpty ||
            bookingAmount == draftAmount ||
            bookingAmount == _draft.amount.toStringAsFixed(0));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    void syncVehicleFromTypes(List<VehicleType>? types) {
      if (types == null || types.isEmpty || !mounted) return;
      final vehicles = resolveVehicleOptions(
        tripType: widget.tripType,
        isLoading: false,
        vehicleTypes: types,
      );
      if (vehicles.isEmpty) return;
      final safeIndex = _vehicleIndex.clamp(0, vehicles.length - 1).toInt();
      final updatedVehicle = vehicles[safeIndex];
      // Skip no-op syncs so the listener doesn't fight user selection.
      if (updatedVehicle.id == _vehicle.id &&
          updatedVehicle.price == _vehicle.price) {
        return;
      }
      setState(() {
        _vehicleIndex = safeIndex;
        _vehicle = updatedVehicle;
        _draft = _draft.copyWith(
          vehicle: updatedVehicle,
          truckCategory: categoryForVehicleOption(updatedVehicle),
          amount: _priceValue(updatedVehicle.price),
        );
        _amountController.text = _priceInputText(updatedVehicle.price);
      });
    }

    ref.listen(vehicleTypesProvider, (previous, next) {
      syncVehicleFromTypes(next.valueOrNull);
    });

    final hideInitialAutoLocationFrame =
        widget.autoOpenLocationFlow &&
        !_autoLocationFlowStarted &&
        _step == _BookingFlowStep.location;

    if (hideInitialAutoLocationFrame) {
      return Scaffold(
        backgroundColor: context.colors.canvas,
        body: SizedBox.shrink(),
      );
    }

    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showBottomButton = switch (_step) {
      _BookingFlowStep.location => true,
      _BookingFlowStep.payment => false,
      _BookingFlowStep.waiting => false,
      _BookingFlowStep.brokerSelection => false,
      _BookingFlowStep.itemDetails => false,
    };
    final showingDonePage =
        _step == _BookingFlowStep.payment &&
        _bookingCreated &&
        !_postNegotiationPayment &&
        !_paymentCompletionVisible;
    final bodyPadding = _step == _BookingFlowStep.brokerSelection
        ? EdgeInsets.zero
        : _step == _BookingFlowStep.itemDetails
        ? const EdgeInsets.fromLTRB(AppSpace.page, 4, AppSpace.page, 24)
        : const EdgeInsets.fromLTRB(18, 12, 18, 18);

    // System back walks the steps before anything is sent out:
    // review -> trucks -> locations.
    final backToTrucks = _step == _BookingFlowStep.itemDetails && !_submitting;
    final backToLocations =
        _step == _BookingFlowStep.brokerSelection &&
        !_bookingCreated &&
        !_submitting &&
        !widget.skipLocationStep;
    return PopScope(
      canPop: !backToTrucks && !backToLocations,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          _step = backToTrucks
              ? _BookingFlowStep.brokerSelection
              : _BookingFlowStep.location;
        });
      },
      child: Scaffold(
        backgroundColor: context.colors.canvas,
        bottomNavigationBar:
            (_bookingCreated && !_postNegotiationPayment) || !showBottomButton
            ? const SizedBox.shrink()
            : Padding(
                padding: EdgeInsets.fromLTRB(18, 10, 18, bottomInset + 44),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submitting ? null : _next,
                    child: (_submitting || _resolvingDistance)
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(switch (_step) {
                            _BookingFlowStep.location =>
                              l10n.clientBookingStepNext,
                            _BookingFlowStep.payment =>
                              l10n.clientBookingStepContinue,
                            _BookingFlowStep.brokerSelection =>
                              l10n.clientBookingStepContinue,
                            _BookingFlowStep.itemDetails =>
                              l10n.clientBookingStepNext,
                            _BookingFlowStep.waiting =>
                              l10n.clientBookingStepContinue,
                          }),
                  ),
                ),
              ),
        body: _step == _BookingFlowStep.brokerSelection
            ? _buildBrokerSelectionMapSheetStep(context)
            : _step == _BookingFlowStep.payment &&
                  (_paymentCompletionVisible ||
                      !(_bookingCreated && !_postNegotiationPayment))
            ? _buildPaymentMapSheetStep(context)
            : SafeArea(
                child: _step == _BookingFlowStep.itemDetails
                    ? Stack(
                        children: [
                          Column(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: bodyPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          InkWell(
                                            onTap: () {
                                              if (_step ==
                                                  _BookingFlowStep.location) {
                                                Navigator.of(context).pop();
                                                return;
                                              }
                                              setState(() {
                                                _step = switch (_step) {
                                                  _BookingFlowStep.location =>
                                                    _BookingFlowStep.location,
                                                  _BookingFlowStep
                                                      .itemDetails =>
                                                    _BookingFlowStep
                                                        .brokerSelection,
                                                  _BookingFlowStep
                                                      .brokerSelection =>
                                                    _BookingFlowStep.location,
                                                  _BookingFlowStep.payment =>
                                                    _BookingFlowStep
                                                        .brokerSelection,
                                                  _BookingFlowStep.waiting =>
                                                    _BookingFlowStep.payment,
                                                };
                                              });
                                            },
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            child: const SizedBox(
                                              width: 40,
                                              height: 40,
                                              child: Icon(
                                                AppIcons.arrow_back_rounded,
                                                size: 24,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Review booking',
                                              style: AppType.screenTitle(
                                                context,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      _buildCurrentStep(context),
                                    ],
                                  ),
                                ),
                              ),
                              // Laid out below the list (not overlaid) so the
                              // last review cards can always scroll into view.
                              if (!keyboardVisible)
                                _buildWeightBottomActions(context),
                            ],
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              padding: bodyPadding,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (_step !=
                                          _BookingFlowStep.brokerSelection &&
                                      !showingDonePage) ...[
                                    Row(
                                      children: [
                                        InkWell(
                                          onTap: () {
                                            if (_step ==
                                                _BookingFlowStep.location) {
                                              Navigator.of(context).pop();
                                              return;
                                            }
                                            setState(() {
                                              _step = switch (_step) {
                                                _BookingFlowStep.location =>
                                                  _BookingFlowStep.location,
                                                _BookingFlowStep.itemDetails =>
                                                  _BookingFlowStep
                                                      .brokerSelection,
                                                _BookingFlowStep
                                                    .brokerSelection =>
                                                  _BookingFlowStep.location,
                                                _BookingFlowStep.payment =>
                                                  _BookingFlowStep
                                                      .brokerSelection,
                                                _BookingFlowStep.waiting =>
                                                  _BookingFlowStep.payment,
                                              };
                                            });
                                          },
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          child: const SizedBox(
                                            width: 28,
                                            height: 28,
                                            child: Icon(
                                              AppIcons.arrow_back_rounded,
                                              size: 18,
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          switch (_step) {
                                            _BookingFlowStep.location =>
                                              l10n.clientBookingStepLocation,
                                            _BookingFlowStep.itemDetails =>
                                              l10n.clientBookingStepWeight,
                                            _BookingFlowStep.brokerSelection =>
                                              l10n.clientBookingChooseTrucks,
                                            _BookingFlowStep.payment =>
                                              l10n.clientBookingStepPayment,
                                            _BookingFlowStep.waiting =>
                                              l10n.clientBookingStepWaiting,
                                          },
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                color: context
                                                    .colors
                                                    .textSecondary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  _buildCurrentStep(context),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
      ),
    );
  }

  Widget _buildCurrentStep(BuildContext context) {
    return switch (_step) {
      _BookingFlowStep.location => _buildLocationStep(context),
      _BookingFlowStep.itemDetails => _buildItemDetailsStep(context),
      _BookingFlowStep.brokerSelection => _buildBrokerSelectionMapSheetStep(
        context,
      ),
      _BookingFlowStep.payment =>
        _bookingCreated && !_postNegotiationPayment
            ? _buildSuccessStep(context)
            : _buildPaymentStep(context),
      _BookingFlowStep.waiting => _buildWaitingStep(context),
    };
  }

  Widget _buildBrokerSelectionMapSheetStep(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mode = _draft.searchMode ?? BookingSearchMode.truck;
    final isFindTruckSearching = _bookingCreated && !_postNegotiationPayment;
    final hideSearchPanel = _submitting || isFindTruckSearching;
    final dimFindTruckMap = isFindTruckSearching && _findTruckRequestCount > 0;
    // Picking a vehicle is a plain Porter-style page; the map only appears
    // once a search is live and owners' trucks are plotted on it.
    if (!isFindTruckSearching) {
      return _buildVehicleSelectPage(context, mode: mode);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final brokerMode = mode == BookingSearchMode.broker;
        final mediaQuery = MediaQuery.of(context);
        final view = View.of(context);
        final viewBottomInset =
            max(view.padding.bottom, view.viewPadding.bottom) /
            view.devicePixelRatio;
        final bottomSystemInset = max(
          max(mediaQuery.viewPadding.bottom, mediaQuery.padding.bottom),
          viewBottomInset,
        );
        final isAndroid = Theme.of(context).platform == TargetPlatform.android;
        final contentBottomPadding = isAndroid
            ? max(bottomSystemInset, 56.0)
            : bottomSystemInset;
        final sheetBottomPadding = contentBottomPadding + 18;
        const collapsedSheetExtent = 0.16;
        const normalSheetExtent = _truckSheetNormalExtent;
        const maxSheetExtent = _truckSheetMaxExtent;
        const snapSizes = [collapsedSheetExtent, normalSheetExtent];

        return Stack(
          fit: StackFit.expand,
          children: [
            _buildBrokerMap(
              context,
              const <NearbyTruck>[],
              findTruckRequests: isFindTruckSearching
                  ? _findTruckRequests
                  : const <ClientBookingOffer>[],
              searchRadiusKm: isFindTruckSearching
                  ? _draft.searchRadiusKm
                  : null,
            ),
            if (dimFindTruckMap)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    color: const Color(0xFF111827).withValues(alpha: 0.34),
                  ),
                ),
              ),
            // Truck mode lives entirely in the offers bottom dialog now —
            // no overlay popup. Broker mode keeps a minimal card with its
            // manual Negotiate entry point and a way out.
            if (isFindTruckSearching && brokerMode)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                bottom: 0,
                child: Builder(
                  builder: (context) {
                    final negotiableOffer = pickPrimaryBrokerOffer(
                      _brokerOffers,
                      _primaryBrokerOfferId,
                    );
                    final showNegotiate =
                        negotiableOffer != null &&
                        !_brokerNegotiationOpen &&
                        !negotiableOffer.isCountered &&
                        !negotiableOffer.isYourTurnToConfirm;
                    // Name the broker you actually chose — the offer row
                    // itself often carries no name.
                    String chosenBrokerName =
                        negotiableOffer?.brokerName.trim() ?? '';
                    if (chosenBrokerName.isEmpty) {
                      final selectedId = _draft.selectedBrokerId.trim();
                      for (final broker in _eligibleBrokers) {
                        if (broker.id == selectedId &&
                            broker.name.trim().isNotEmpty) {
                          chosenBrokerName = broker.name.trim();
                          break;
                        }
                      }
                    }
                    return Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: context.colors.surfaceElevated.withValues(
                                alpha: 0.97,
                              ),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: context.colors.brandBorder,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    _brokerOffersAllDeclined
                                        ? l10n.clientBookingBrokerDeclinedTitle
                                        : l10n.clientBookingFindingBrokers,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: _brokerOffersAllDeclined
                                              ? const Color(0xFFB42318)
                                              : context.colors.textPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _brokerOffersAllDeclined
                                        ? l10n.clientBookingBrokerDeclinedBody
                                        : l10n.clientBookingScanningBrokerOffers,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: context.colors.textSecondary,
                                        ),
                                  ),
                                  if (_brokerOffersAllDeclined) ...[
                                    const SizedBox(height: 12),
                                    FilledButton(
                                      onPressed: _cancellingFindTruckSearch
                                          ? null
                                          : _cancelFindTruckSearch,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFF2FA56E,
                                        ),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 13,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        l10n.clientBookingChooseAnotherBroker,
                                      ),
                                    ),
                                  ] else ...[
                                    if (showNegotiate) ...[
                                      const SizedBox(height: 12),
                                      OutlinedButton.icon(
                                        onPressed: () =>
                                            _openBrokerOfferNegotiation(
                                              negotiableOffer,
                                            ),
                                        icon: const Icon(
                                          AppIcons.handshake_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          chosenBrokerName.isNotEmpty
                                              ? l10n.clientBookingNegotiateWith(
                                                  chosenBrokerName,
                                                )
                                              : l10n.negotiate,
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(
                                            0xFF167247,
                                          ),
                                          side: const BorderSide(
                                            color: Color(0xFF2FA56E),
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 13,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    TextButton(
                                      onPressed: _cancellingFindTruckSearch
                                          ? null
                                          : _cancelFindTruckSearch,
                                      child: Text(
                                        _cancellingFindTruckSearch
                                            ? l10n.clientBookingCancelling
                                            : l10n.clientBookingCancelSearch,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            // Porter-style header over the map: back, title and the route.
            // Drawn under the sheet so an expanded sheet covers it.
            if (!isFindTruckSearching)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        context.colors.canvas,
                        context.colors.canvas.withValues(alpha: 0.85),
                        context.colors.canvas.withValues(alpha: 0),
                      ],
                      stops: const [0, 0.7, 1],
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        4,
                        0,
                        AppSpace.page,
                        24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 56,
                            child: Row(
                              children: [
                                IconButton(
                                  onPressed: () {
                                    if (widget.skipLocationStep) {
                                      Navigator.of(context).maybePop();
                                      return;
                                    }
                                    setState(
                                      () => _step = _BookingFlowStep.location,
                                    );
                                  },
                                  icon: const Icon(
                                    AppIcons.arrow_back_rounded,
                                    size: 24,
                                  ),
                                ),
                                Text(
                                  'Select vehicle',
                                  style: AppType.screenTitle(context),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: _FlowCard(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      children: [
                                        _ReviewStopRow(
                                          color: const Color(0xFF16A34A),
                                          icon: AppIcons.arrow_upward_rounded,
                                          text: _draft.from,
                                          maxLines: 1,
                                        ),
                                        const SizedBox(height: 10),
                                        _ReviewStopRow(
                                          color: const Color(0xFFEF4444),
                                          icon: AppIcons.arrow_downward_rounded,
                                          text: _draft.to,
                                          maxLines: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (!widget.skipLocationStep)
                                    IconButton(
                                      tooltip: 'Edit locations',
                                      onPressed: () => setState(
                                        () => _step = _BookingFlowStep.location,
                                      ),
                                      icon: Icon(
                                        AppIcons.edit_outlined,
                                        size: 20,
                                        color: context.colors.textSecondary,
                                      ),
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
              ),
            if (!hideSearchPanel)
              Positioned.fill(
                child: NotificationListener<DraggableScrollableNotification>(
                  onNotification: (notification) {
                    final collapsedChanged =
                        (_truckSearchSheetExtent <= 0.20) !=
                        (notification.extent <= 0.20);
                    if (collapsedChanged && mounted) {
                      setState(() {
                        _truckSearchSheetExtent = notification.extent;
                      });
                    } else {
                      _truckSearchSheetExtent = notification.extent;
                    }
                    return false;
                  },
                  child: DraggableScrollableSheet(
                    controller: _truckSearchSheetController,
                    initialChildSize: normalSheetExtent,
                    minChildSize: collapsedSheetExtent,
                    maxChildSize: maxSheetExtent,
                    snap: true,
                    snapAnimationDuration: const Duration(milliseconds: 220),
                    snapSizes: snapSizes,
                    shouldCloseOnMinExtent: false,
                    builder: (context, scrollController) {
                      final isCollapsed = _truckSearchSheetExtent <= 0.20;
                      return _SearchMethodSheet(
                        child: AbsorbPointer(
                          absorbing: isFindTruckSearching,
                          child: Opacity(
                            opacity: isFindTruckSearching ? 0.58 : 1,
                            child: Column(
                              children: [
                                Expanded(
                                  child: SingleChildScrollView(
                                    controller: scrollController,
                                    physics: const ClampingScrollPhysics(),
                                    padding: EdgeInsets.fromLTRB(
                                      AppSpace.page,
                                      8,
                                      AppSpace.page,
                                      isCollapsed ? sheetBottomPadding : 16,
                                    ),
                                    child: _buildTruckSearchSheetContent(
                                      context,
                                      mode: mode,
                                      brokerMode: brokerMode,
                                      isCollapsed: isCollapsed,
                                    ),
                                  ),
                                ),
                                if (!isCollapsed)
                                  _buildTruckSheetCta(
                                    context,
                                    brokerMode: brokerMode,
                                    bottomPadding:
                                        (isAndroid
                                            ? max(bottomSystemInset, 16.0)
                                            : bottomSystemInset) +
                                        12,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildVehicleSelectPage(
    BuildContext context, {
    required BookingSearchMode mode,
  }) {
    final brokerMode = mode == BookingSearchMode.broker;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    void goBack() {
      if (widget.skipLocationStep) {
        Navigator.of(context).maybePop();
        return;
      }
      setState(() => _step = _BookingFlowStep.location);
    }

    final Widget listContent;
    if (_isPartLoadSearchMode) {
      listContent = Column(
        key: const ValueKey('vehicle-page-part'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTruckCategoryPicker(context),
          const SizedBox(height: 16),
          _buildPartLoadOptions(context),
        ],
      );
    } else if (brokerMode) {
      listContent = Column(
        key: const ValueKey('vehicle-page-brokers'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_buildBrokerListOptions(context)],
      );
    } else {
      listContent = Column(
        key: const ValueKey('vehicle-page-trucks'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTruckCategoryPicker(context),
          const SizedBox(height: 20),
          _buildTruckBodyTypeSection(context),
          const SizedBox(height: 20),
          _buildFindTruckOptions(context),
        ],
      );
    }

    return ColoredBox(
      color: context.colors.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SafeArea(
            bottom: false,
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: goBack,
                    icon: const Icon(AppIcons.arrow_back_rounded, size: 24),
                  ),
                  Text('Select vehicle', style: AppType.screenTitle(context)),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              4,
              AppSpace.page,
              0,
            ),
            child: _FlowCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      children: [
                        _ReviewStopRow(
                          color: const Color(0xFF16A34A),
                          icon: AppIcons.arrow_upward_rounded,
                          text: _draft.from,
                          maxLines: 1,
                        ),
                        const SizedBox(height: 12),
                        _ReviewStopRow(
                          color: const Color(0xFFEF4444),
                          icon: AppIcons.arrow_downward_rounded,
                          text: _draft.to,
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                  if (!widget.skipLocationStep) ...[
                    Divider(height: 1, color: context.colors.line),
                    TextButton.icon(
                      onPressed: goBack,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.brand,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      icon: const Icon(AppIcons.edit_outlined, size: 18),
                      label: const Text('Edit locations'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (!_isPartLoadSearchMode)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                16,
                AppSpace.page,
                4,
              ),
              child: _SearchModeSwitch(
                brokerMode: brokerMode,
                trucksLabel: 'Trucks',
                brokersLabel: AppLocalizations.of(context)!.brokers,
                onChanged: (wantBroker) {
                  if (wantBroker == brokerMode) return;
                  if (wantBroker) {
                    _switchToBrokerSearch();
                  } else {
                    _switchToTruckSearch();
                  }
                },
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                12,
                AppSpace.page,
                24,
              ),
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeOutCubic,
                  child: listContent,
                ),
              ],
            ),
          ),
          _buildTruckSheetCta(
            context,
            brokerMode: brokerMode,
            bottomPadding: bottomInset + 12,
          ),
        ],
      ),
    );
  }

  void _switchToBrokerSearch() {
    setState(() {
      _draft = _draft.copyWith(searchMode: BookingSearchMode.broker);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _animateTruckSearchSheetTo(_truckSheetMaxExtent);
    });
    unawaited(_loadEligibleBrokers());
  }

  void _switchToTruckSearch() {
    setState(() {
      _draft = _draft.copyWith(
        searchMode: BookingSearchMode.truck,
        selectedBrokerId: '',
      );
    });
  }

  Widget _buildTruckSearchSheetContent(
    BuildContext context, {
    required BookingSearchMode mode,
    required bool brokerMode,
    required bool isCollapsed,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SheetGrabber(),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeOutCubic,
          child: isCollapsed
              ? const _CollapsedTruckSearchBar(
                  key: ValueKey('truck-sheet-collapsed'),
                )
              : Column(
                  key: const ValueKey('truck-sheet-expanded'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    if (_isPartLoadSearchMode)
                      Text(
                        l10n.clientBookingChooseTrucksTitle,
                        style: AppType.screenTitle(context),
                      )
                    else
                      _SearchModeSwitch(
                        brokerMode: brokerMode,
                        trucksLabel: 'Trucks',
                        brokersLabel: l10n.brokers,
                        onChanged: (wantBroker) {
                          if (wantBroker == brokerMode) return;
                          if (wantBroker) {
                            _switchToBrokerSearch();
                          } else {
                            _switchToTruckSearch();
                          }
                        },
                      ),
                    const SizedBox(height: 14),
                    _buildTruckCategoryPicker(context),
                    const SizedBox(height: 20),
                    _buildTruckBodyTypeSection(context),
                    const SizedBox(height: 20),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeOutCubic,
                      child: _isPartLoadSearchMode
                          ? Column(
                              key: const ValueKey('part-load-find-truck'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [_buildPartLoadOptions(context)],
                            )
                          : brokerMode
                          ? Column(
                              key: const ValueKey('broker-mode-content'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [_buildBrokerListOptions(context)],
                            )
                          : Column(
                              key: const ValueKey('truck-mode-content'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [_buildFindTruckOptions(context)],
                            ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  /// Pinned primary button under the truck list ("Find Truck · 14 ft").
  Widget _buildTruckSheetCta(
    BuildContext context, {
    required bool brokerMode,
    required double bottomPadding,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final String label;
    final VoidCallback? onPressed;
    if (_isPartLoadSearchMode) {
      label = 'Proceed with ${l10n.tripTypePartTruck}';
      onPressed = _proceedToReview;
    } else if (brokerMode) {
      label = l10n.continueAction;
      onPressed = _draft.selectedBrokerId.trim().isEmpty
          ? null
          : _proceedToReview;
    } else {
      label = 'Proceed with ${localizedVehicleOptionLabel(l10n, _vehicle)}';
      onPressed = _proceedToReview;
    }
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpace.page,
        12,
        AppSpace.page,
        bottomPadding,
      ),
      decoration: BoxDecoration(
        color: context.colors.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        height: AppSpace.buttonHeight,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.brand,
            disabledBackgroundColor: context.colors.line,
            foregroundColor: Colors.white,
            disabledForegroundColor: context.colors.textSecondary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
            ),
            textStyle: AppType.button(context),
          ),
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _buildBrokerSelectionStep(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mode = _draft.searchMode ?? BookingSearchMode.truck;
    return LayoutBuilder(
      builder: (context, constraints) {
        final sheetWidth = min(constraints.maxWidth, 680.0);
        return Center(
          child: SizedBox(
            width: sheetWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 300,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(0),
                        child: _buildBrokerMap(context, const <NearbyTruck>[]),
                      ),
                      Container(
                        color: const Color(0xFF0B2545).withValues(alpha: 0.18),
                      ),
                    ],
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -22),
                  child: _SearchMethodSheet(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 54,
                            height: 5,
                            decoration: BoxDecoration(
                              color: context.colors.line,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          l10n.clientBookingChooseTrucksTitle,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: context.colors.textPrimary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0,
                              ),
                        ),
                        const SizedBox(height: 14),
                        _buildTruckCategoryPicker(context),
                        const SizedBox(height: 10),
                        _buildTruckBodyTypeSection(context),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _SearchModeCard(
                                selected:
                                    mode == BookingSearchMode.truck &&
                                    !_draft.isScheduled,
                                icon: AppIcons.local_shipping_rounded,
                                title: AppLocalizations.of(context)!.findTruck,
                                onTap: () {
                                  setState(() {
                                    _draft = _draft.copyWith(
                                      searchMode: BookingSearchMode.truck,
                                      selectedBrokerId: '',
                                      truckCategory: categoryForVehicleOption(
                                        _vehicle,
                                      ),
                                      partTruckSizeCategory: '',
                                    );
                                  });
                                  _continueWithSearchMode();
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _SearchModeCard(
                                selected:
                                    mode == BookingSearchMode.partLoad &&
                                    !_draft.isScheduled,
                                icon: AppIcons.inventory_2_rounded,
                                title: AppLocalizations.of(
                                  context,
                                )!.tripTypePartTruck,
                                onTap: () {
                                  // Web parity: picking Part Truck resets off
                                  // Book Later (shared bookings are immediate).
                                  setState(() {
                                    _draft = _draft.copyWith(
                                      searchMode: BookingSearchMode.partLoad,
                                      selectedBrokerId: '',
                                      isScheduled: false,
                                      truckCategory: 'part',
                                      amount: 0,
                                    );
                                  });
                                  _continueWithSearchMode();
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _SearchModeCard(
                                selected: mode == BookingSearchMode.broker,
                                icon: AppIcons.person_rounded,
                                title: AppLocalizations.of(context)!.brokers,
                                onTap: () {
                                  setState(() {
                                    _draft = _draft.copyWith(
                                      searchMode: BookingSearchMode.broker,
                                    );
                                  });
                                  unawaited(_loadEligibleBrokers());
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Divider(height: 1, color: context.colors.line),
                        const SizedBox(height: 14),
                        if (mode == BookingSearchMode.truck)
                          _buildFindTruckOptions(context)
                        else
                          _buildBrokerListOptions(context),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFindTruckOptions(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final radius = _draft.searchRadiusKm.clamp(0.5, 200).toDouble();
    final radiusText = radius.toStringAsFixed(radius % 1 == 0 ? 0 : 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              AppIcons.my_location_rounded,
              color: context.colors.textPrimary,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.searchRadius,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: context.colors.brandFill,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$radiusText km',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: const Color(0xFF2FA56E),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: const Color(0xFF2FA56E),
            inactiveTrackColor: context.colors.line,
            thumbColor: const Color(0xFF2FA56E),
            overlayColor: const Color(0xFF2FA56E).withValues(alpha: 0.12),
            trackHeight: 4,
          ),
          child: Slider(
            value: radius,
            min: 0.5,
            max: 200,
            divisions: 399,
            label: l10n.bookingRadiusKm(radiusText),
            onChanged: (value) {
              setState(() {
                _draft = _draft.copyWith(searchRadiusKm: value);
              });
            },
          ),
        ),
      ],
    );
  }

  /// Part-Load explainer shown instead of the radius slider.
  Widget _buildPartLoadOptions(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.brandFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.brandBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            AppIcons.inventory_2_rounded,
            color: Color(0xFF2FA56E),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Shared truck — we broadcast to lorry owners who have Part Truck mode on. You can accept, counter, or decline offers just like Find Truck.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.colors.textSecondary,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTruckCategoryPicker(BuildContext context) {
    final typesState = ref.watch(vehicleTypesProvider);
    final allVehicles = resolveVehicleOptions(
      tripType: widget.tripType,
      isLoading: typesState.isLoading,
      vehicleTypes: typesState.valueOrNull,
    );
    final partMode = _isPartLoadSearchMode;
    final vehicles = partMode
        ? allVehicles
              .where((vehicle) => categoryForVehicleOption(vehicle) != 'part')
              .toList(growable: false)
        : allVehicles;
    final selectedIndex = vehicles.isEmpty
        ? 0
        : _vehicleIndex.clamp(0, vehicles.length - 1).toInt();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (partMode) ...[
          Text(
            'Preferred truck size (optional)',
            style: AppType.label(
              context,
            ).copyWith(color: context.colors.textSecondary),
          ),
          const SizedBox(height: 8),
        ],
        for (var index = 0; index < vehicles.length; index++) ...[
          if (index > 0) const SizedBox(height: 4),
          Builder(
            builder: (context) {
              final vehicle = vehicles[index];
              final category = categoryForVehicleOption(vehicle);
              final selected = partMode
                  ? _draft.partTruckSizeCategory == category
                  : selectedIndex == index;
              return _TruckChoiceTile(
                vehicle: vehicle,
                selected: selected,
                onTap: () => _selectVehicleForSearchStep(
                  allVehicles.indexWhere((v) => v.id == vehicle.id),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildTruckBodyTypeSection(BuildContext context) {
    if (_isPartLoadSearchMode) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Truck structure', style: AppType.title(context)),
            ),
            Text('Optional', style: AppType.body(context)),
          ],
        ),
        const SizedBox(height: 8),
        TruckBodyTypePicker(
          selected: _draft.truckBodyType,
          onChanged: (value) {
            setState(() {
              _draft = _draft.copyWith(
                truckBodyType: TruckBodyType.normalize(value),
              );
            });
          },
        ),
      ],
    );
  }

  Widget _buildBrokerListOptions(BuildContext context) {
    if (_loadingEligibleBrokers) {
      return const _BrokerLoadingCard();
    }
    if (_eligibleBrokersError != null) {
      return _BrokerEmptyCard(
        icon: AppIcons.wifi_off_rounded,
        title: AppLocalizations.of(context)!.couldNotLoadBrokers,
        message: _eligibleBrokersError!,
        onRetry: _loadEligibleBrokers,
      );
    }
    if (_eligibleBrokers.isEmpty) {
      return _BrokerEmptyCard(
        icon: AppIcons.manage_search_rounded,
        title: AppLocalizations.of(context)!.noBrokerNearby,
        message: AppLocalizations.of(context)!.noEligibleBrokersForRoute,
        onRetry: _loadEligibleBrokers,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BrokerListHeader(count: _eligibleBrokers.length),
        const SizedBox(height: 10),
        ..._eligibleBrokers.map(
          (broker) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _EligibleBrokerTile(
              broker: broker,
              selected: _draft.selectedBrokerId == broker.id,
              onTap: () {
                setState(() {
                  _draft = _draft.copyWith(
                    searchMode: BookingSearchMode.broker,
                    selectedBrokerId: broker.id,
                  );
                });
              },
            ),
          ),
        ),
      ],
    );
  }

  // ignore: unused_element
  Widget _buildBrokerMap(
    BuildContext context,
    List<NearbyTruck> trucks, {
    List<ClientBookingOffer> findTruckRequests = const [],
    double? searchRadiusKm,
  }) {
    final cameraTarget = _brokerMapCenter();
    final markers = _buildBrokerMarkers(
      trucks,
      findTruckRequests: findTruckRequests,
    );
    final polylines = _buildBrokerPolylines();
    final circles = _buildFindTruckSearchCircles(searchRadiusKm);
    final pickup = _pickupLatLng;
    final drop = _dropLatLng;
    final shouldAutoFitCamera = _step != _BookingFlowStep.payment;

    _scheduleBrokerRouteRefresh();

    return GoogleMap(
      style: ClientMapTheme.styleFor(context),
      initialCameraPosition:
          _brokerMapCameraPosition ??
          CameraPosition(
            target: cameraTarget,
            zoom: pickup != null && drop != null ? 8.4 : 10.2,
          ),
      mapType: MapType.normal,
      markers: markers,
      circles: circles,
      polylines: polylines,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      compassEnabled: false,
      mapToolbarEnabled: false,
      rotateGesturesEnabled: true,
      scrollGesturesEnabled: true,
      tiltGesturesEnabled: false,
      trafficEnabled: true,
      onCameraMove: (position) {
        _brokerMapCameraPosition = position;
      },
      onMapCreated: (controller) {
        _brokerMapController = controller;
        _scheduleBrokerRouteRefresh();
        if (shouldAutoFitCamera) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _fitBrokerCamera(),
          );
        }
      },
    );
  }

  Set<Marker> _buildBrokerMarkers(
    List<NearbyTruck> trucks, {
    List<ClientBookingOffer> findTruckRequests = const [],
  }) {
    final icon =
        _truckMarkerIcon ??
        BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
    final markers = <Marker>{};

    for (final truck in trucks) {
      final latitude = truck.currentLat;
      final longitude = truck.currentLng;
      if (latitude == 0 && longitude == 0) {
        continue;
      }
      markers.add(
        Marker(
          markerId: MarkerId(truck.id),
          position: LatLng(latitude, longitude),
          icon: icon,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: _selectedTruck?.id == truck.id ? 2 : 1,
          infoWindow: InfoWindow(
            title: truck.displayTitleWith(AppLocalizations.of(context)!),
            snippet: truck.displaySubtitle,
          ),
          onTap: () => _handleTruckTap(truck),
        ),
      );
    }

    final pickup = _pickupLatLng;
    final drop = _dropLatLng;
    final pickupIcon =
        _pickupMarkerIcon ??
        BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
    final dropIcon =
        _dropMarkerIcon ??
        BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);

    if (pickup != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('pickup-point'),
          position: pickup,
          icon: pickupIcon,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 3,
          infoWindow: InfoWindow(title: AppLocalizations.of(context)!.pickup),
        ),
      );
    }

    for (final entry in findTruckRequests.asMap().entries) {
      final request = entry.value;
      if (request.normalizedStatus == 'declined') {
        continue;
      }
      final latitude = request.driverLat;
      final longitude = request.driverLng;
      if (latitude == null ||
          longitude == null ||
          !latitude.isFinite ||
          !longitude.isFinite) {
        continue;
      }
      final markerKey = request.id.isEmpty ? entry.key.toString() : request.id;
      markers.add(
        Marker(
          markerId: MarkerId('find-truck-driver-$markerKey'),
          position: LatLng(latitude, longitude),
          icon: icon,
          anchor: const Offset(0.5, 0.5),
          rotation: request.driverHeading?.isFinite == true
              ? request.driverHeading!
              : 0,
          flat: true,
          zIndexInt: 2,
          infoWindow: InfoWindow(
            title: request.brokerName.isEmpty
                ? AppLocalizations.of(context)!.driver
                : request.brokerName,
            snippet: bookingStatusDisplay(
              AppLocalizations.of(context)!,
              request.displayStatusLabel,
            ),
          ),
        ),
      );
    }

    if (drop != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('drop-point'),
          position: drop,
          icon: dropIcon,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 3,
          infoWindow: InfoWindow(title: AppLocalizations.of(context)!.drop),
        ),
      );
    }

    return markers;
  }

  Set<Circle> _buildFindTruckSearchCircles(double? searchRadiusKm) {
    final pickup = _pickupLatLng;
    if (pickup == null ||
        searchRadiusKm == null ||
        !searchRadiusKm.isFinite ||
        searchRadiusKm <= 0) {
      return const {};
    }
    return {
      Circle(
        circleId: const CircleId('find-truck-search-radius'),
        center: pickup,
        radius: searchRadiusKm * 1000,
        strokeWidth: 2,
        strokeColor: const Color(0xFF2FA56E).withValues(alpha: 0.55),
        fillColor: const Color(0xFF2FA56E).withValues(alpha: 0.10),
        zIndex: 1,
      ),
    };
  }

  Set<Polyline> _buildBrokerPolylines() {
    final path = _brokerRoutePath();
    if (path.length < 2) {
      return const {};
    }

    return {
      Polyline(
        polylineId: const PolylineId('booking-route'),
        points: path,
        color: const Color(0xFF1A73E8),
        width: 7,
        geodesic: false,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
  }

  Future<void> _fitBrokerCamera() async {
    if (_step == _BookingFlowStep.payment) {
      return;
    }
    final controller = _brokerMapController;
    final bounds = _brokerRouteBounds();
    if (controller == null || bounds == null) {
      return;
    }

    try {
      await controller.animateCamera(CameraUpdate.newLatLngBounds(bounds, 34));
    } catch (_) {
      // The map can briefly reject bounds updates while the surface is still
      // settling. The next rebuild or route refresh will retry automatically.
    }
  }

  LatLng? get _pickupLatLng {
    final lat = _draft.pickupLat;
    final lng = _draft.pickupLng;
    if (lat == null || lng == null) {
      return null;
    }
    return LatLng(lat, lng);
  }

  LatLng? get _dropLatLng {
    final lat = _draft.dropLat;
    final lng = _draft.dropLng;
    if (lat == null || lng == null) {
      return null;
    }
    return LatLng(lat, lng);
  }

  List<LatLng> _bookingRoutePoints() {
    final pickup = _pickupLatLng;
    final drop = _dropLatLng;
    return [
      ?pickup,
      ..._draft.loadingStops.map((stop) => stop.latLng),
      ..._draft.unloadingStops.map((stop) => stop.latLng),
      ?drop,
    ];
  }

  LatLng _brokerMapCenter() {
    final pickup = _pickupLatLng;
    final drop = _dropLatLng;
    if (pickup != null && drop != null) {
      return LatLng(
        (pickup.latitude + drop.latitude) / 2,
        (pickup.longitude + drop.longitude) / 2,
      );
    }
    return pickup ?? drop ?? _fallbackMapCenter;
  }

  List<LatLng> _brokerRoutePath() {
    if (_brokerRoutePoints.length >= 2) {
      return _brokerRoutePoints;
    }
    return _bookingRoutePoints();
  }

  LatLngBounds? _brokerRouteBounds() {
    final points = _brokerRoutePath();
    if (points.isEmpty) {
      return null;
    }
    if (points.length == 1) {
      final point = points.first;
      return LatLngBounds(southwest: point, northeast: point);
    }

    double? minLat;
    double? maxLat;
    double? minLng;
    double? maxLng;
    for (final point in points) {
      minLat = minLat == null ? point.latitude : min(minLat, point.latitude);
      maxLat = maxLat == null ? point.latitude : max(maxLat, point.latitude);
      minLng = minLng == null ? point.longitude : min(minLng, point.longitude);
      maxLng = maxLng == null ? point.longitude : max(maxLng, point.longitude);
    }

    return LatLngBounds(
      southwest: LatLng(minLat!, minLng!),
      northeast: LatLng(maxLat!, maxLng!),
    );
  }

  Widget _buildLocationStep(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              l10n.clientBookingStepLocation,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: context.colors.textPrimary,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _resolvingCurrentLocation
                  ? null
                  : _useCurrentLocationForPickup,
              icon: _resolvingCurrentLocation
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(AppIcons.gps_fixed_rounded, size: 14),
              label: Text(
                _resolvingCurrentLocation
                    ? l10n.clientBookingLocating
                    : l10n.locationFlowUseCurrent,
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: context.colors.infoEmphasis,
                textStyle: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _LocationLaunchCard(
          pickupValue: _fromController.text.isEmpty
              ? l10n.clientBookingEnterLoading
              : _fromController.text,
          dropValue: _toController.text.isEmpty
              ? l10n.clientBookingEnterUnloading
              : _toController.text,
          onPickupTap: () async {
            final selection = await _openLocationDetailsScreen(
              _LocationFieldKind.pickup,
            );
            if (selection == null || !mounted) {
              return;
            }
            _applyDraftPickup(selection);
          },
          onDropTap: () async {
            final selection = await _openLocationDetailsScreen(
              _LocationFieldKind.drop,
            );
            if (selection == null || !mounted) {
              return;
            }
            _applyDraftDrop(selection);
          },
        ),
        const SizedBox(height: 14),
        _buildLocationMap(context),
      ],
    );
  }

  /// "Who pays GST?" summary card. The choice itself is made in a bottom
  /// sheet ([_openGstSheet]); the fields are the same billing-party fields
  /// the API takes (`billed_to`, `billing_party_name`, `billing_party_gstin`).
  Widget _buildGstCard(BuildContext context) {
    final receiverPays = _draft.billedTo == 'receiver';
    final name = _billingPartyNameController.text.trim();
    final gstin = _billingPartyGstinController.text.trim();
    final hasParty = receiverPays && name.isNotEmpty && gstin.isNotEmpty;
    return _FlowCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpace.card),
            child: Row(
              children: [
                const _DetailsIcon(icon: AppIcons.receipt_long_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasParty ? 'Receiver pays GST' : 'Have a GST number?',
                        style: AppType.title(context),
                      ),
                      Text(
                        hasParty
                            ? '$name · $gstin'
                            : receiverPays
                            ? 'Add the receiver\'s GSTIN'
                            : 'You pay GST by default',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _OutlineSmallButton(
                  label: hasParty ? 'Change' : 'Add GSTIN',
                  onPressed: _openGstSheet,
                ),
              ],
            ),
          ),
          if (_billingPartyError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Text(
                _billingPartyError!,
                style: AppType.body(
                  context,
                ).copyWith(color: context.colors.dangerEmphasis),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: context.colors.fillSubtle,
              child: Text(
                'Invoice goes to whoever pays GST',
                textAlign: TextAlign.center,
                style: AppType.body(context),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openGstSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_draft.billedTo == 'receiver') unawaited(_loadBillingParties());
    final previous = (
      billedTo: _draft.billedTo,
      name: _billingPartyNameController.text,
      gstin: _billingPartyGstinController.text,
    );
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => ValueListenableBuilder<int>(
        valueListenable: _sheetRefresh,
        builder: (sheetContext, _, _) => _DetailsSheet(
          title: 'GST details',
          buttonLabel: 'Save',
          onConfirm: () {
            if (!_validateBillingParty()) return;
            Navigator.of(sheetContext).pop(true);
          },
          child: _buildGstSheetBody(sheetContext),
        ),
      ),
    );
    if (saved != true && mounted) {
      // Dismissed: put the previous choice back.
      setState(() {
        _draft = _draft.copyWith(billedTo: previous.billedTo);
        _billingPartyNameController.text = previous.name;
        _billingPartyGstinController.text = previous.gstin;
      });
    }
  }

  Widget _buildGstSheetBody(BuildContext context) {
    final receiverPays = _draft.billedTo == 'receiver';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Who pays GST?', style: AppType.label(context)),
        const SizedBox(height: 8),
        _ChoiceRow(
          title: 'I pay',
          subtitle: 'Invoice in your name',
          selected: !receiverPays,
          onTap: () => setState(() {
            _billingPartyError = null;
            _draft = _draft.copyWith(billedTo: 'self');
          }),
        ),
        const SizedBox(height: 8),
        _ChoiceRow(
          title: 'Receiver pays',
          subtitle: 'Invoice in the receiver\'s name and GSTIN',
          selected: receiverPays,
          onTap: () {
            setState(() {
              _billingPartyError = null;
              _draft = _draft.copyWith(billedTo: 'receiver');
            });
            unawaited(_loadBillingParties());
          },
        ),
        if (receiverPays) ...[
          const SizedBox(height: 20),
          if (_loadingBillingParties)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (_billingParties.isNotEmpty) ...[
              Text('Saved billing parties', style: AppType.label(context)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final party in _billingParties)
                    _WeightChip(
                      label: party.name,
                      selected:
                          !_addingNewBillingParty &&
                          _selectedBillingPartyId == party.id,
                      onTap: () => setState(() {
                        _addingNewBillingParty = false;
                        _selectedBillingPartyId = party.id;
                        _billingPartyNameController.text = party.name;
                        _billingPartyGstinController.text = party.gstin;
                        _billingPartyError = null;
                      }),
                    ),
                  _WeightChip(
                    label: '+ New',
                    selected: _addingNewBillingParty,
                    onTap: () => setState(() {
                      _addingNewBillingParty = true;
                      _selectedBillingPartyId = null;
                      _billingPartyNameController.clear();
                      _billingPartyGstinController.clear();
                      _billingPartyError = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _billingPartyNameController,
              textCapitalization: TextCapitalization.words,
              style: AppType.title(
                context,
              ).copyWith(fontWeight: FontWeight.w400),
              onChanged: (_) => setState(() {
                _addingNewBillingParty = true;
                _selectedBillingPartyId = null;
                _billingPartyError = null;
              }),
              decoration: _weightStepInputDecoration(
                context,
                label: 'Receiver / company name',
                hint: 'As on the GST certificate',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _billingPartyGstinController,
              textCapitalization: TextCapitalization.characters,
              style: AppType.title(
                context,
              ).copyWith(fontWeight: FontWeight.w400),
              inputFormatters: [
                LengthLimitingTextInputFormatter(15),
                TextInputFormatter.withFunction(
                  (oldValue, newValue) => newValue.copyWith(
                    text: newValue.text.toUpperCase(),
                    selection: newValue.selection,
                  ),
                ),
              ],
              onChanged: (_) => setState(() {
                _addingNewBillingParty = true;
                _selectedBillingPartyId = null;
                _billingPartyError = null;
              }),
              decoration: _weightStepInputDecoration(
                context,
                label: 'GSTIN',
                hint: '27ABCDE1234F1Z5',
              ),
            ),
          ],
        ],
        if (_billingPartyError != null) ...[
          const SizedBox(height: 8),
          Text(
            _billingPartyError!,
            style: AppType.body(
              context,
            ).copyWith(color: context.colors.dangerEmphasis),
          ),
        ],
      ],
    );
  }

  static const _materialOptions = [
    'Building material',
    'Steel & metal',
    'Food & FMCG',
    'Furniture',
    'Machinery',
    'Electronics',
    'Textiles',
    'Agriculture',
    'Chemicals',
    'Household goods',
  ];

  String _formatTons(double value) =>
      value.toStringAsFixed(value % 1 == 0 ? 0 : 1);

  /// "Goods details" card: material type and approximate weight, both set in
  /// [_openGoodsSheet].
  Widget _buildGoodsCard(BuildContext context) {
    final weight = double.tryParse(_weightController.text.trim());
    final parts = [
      if (_material.trim().isNotEmpty) _material.trim(),
      if (_weightUnknown)
        'Weight not sure'
      else if (weight != null && weight > 0)
        '${_formatTons(weight)} ton',
    ];
    return _FlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _DetailsIcon(icon: AppIcons.inventory_2_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Goods details', style: AppType.title(context)),
                    Text(
                      parts.isEmpty
                          ? 'Add material type and weight'
                          : parts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _OutlineSmallButton(
                label: parts.isEmpty ? 'Add' : 'Edit',
                onPressed: _openGoodsSheet,
              ),
            ],
          ),
          if (_weightError != null) ...[
            const SizedBox(height: 8),
            Text(
              _weightError!,
              style: AppType.body(
                context,
              ).copyWith(color: context.colors.dangerEmphasis),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openGoodsSheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final l10n = AppLocalizations.of(context)!;
    final previous = (
      material: _material,
      weight: _weightController.text,
      unknown: _weightUnknown,
    );
    final otherController = TextEditingController(
      text: _materialOptions.contains(_material) ? '' : _material,
    );
    var otherSelected =
        _material.trim().isNotEmpty && !_materialOptions.contains(_material);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => ValueListenableBuilder<int>(
        valueListenable: _sheetRefresh,
        builder: (sheetContext, _, _) {
          final weight = double.tryParse(_weightController.text.trim()) ?? 0;
          return _DetailsSheet(
            title: 'Goods details',
            buttonLabel: 'Confirm',
            onConfirm: () {
              final parsed = double.tryParse(_weightController.text.trim());
              if (!_weightUnknown && (parsed == null || parsed <= 0)) {
                setState(() => _weightError = l10n.clientBookingWeightError);
                return;
              }
              setState(() {
                _weightError = null;
                if (otherSelected) _material = otherController.text.trim();
              });
              Navigator.of(sheetContext).pop(true);
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('What are you sending?', style: AppType.label(context)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in _materialOptions)
                      _WeightChip(
                        label: option,
                        selected: !otherSelected && _material == option,
                        onTap: () => setState(() {
                          otherSelected = false;
                          _material = _material == option ? '' : option;
                        }),
                      ),
                    _WeightChip(
                      label: 'Other',
                      selected: otherSelected,
                      onTap: () => setState(() {
                        otherSelected = !otherSelected;
                        if (!otherSelected) _material = '';
                      }),
                    ),
                  ],
                ),
                if (otherSelected) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: otherController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    style: AppType.title(
                      context,
                    ).copyWith(fontWeight: FontWeight.w400),
                    decoration: _weightStepInputDecoration(
                      context,
                      label: 'Material',
                      hint: 'e.g. Plastic granules',
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Text(
                  l10n.clientBookingMaterialWeight,
                  style: AppType.label(context),
                ),
                const SizedBox(height: 8),
                Opacity(
                  opacity: _weightUnknown ? 0.45 : 1,
                  child: IgnorePointer(
                    ignoring: _weightUnknown,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _weightController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: AppType.display(
                            context,
                          ).copyWith(fontWeight: FontWeight.w600),
                          onChanged: (_) => setState(() => _weightError = null),
                          decoration:
                              _weightStepInputDecoration(
                                context,
                                hint: 'Approx. weight',
                                errorText: _weightError,
                              ).copyWith(
                                suffixIcon: Padding(
                                  padding: const EdgeInsets.only(right: 14),
                                  child: Text(
                                    'ton',
                                    style: AppType.title(context).copyWith(
                                      color: context.colors.textSecondary,
                                    ),
                                  ),
                                ),
                                suffixIconConstraints: const BoxConstraints(),
                              ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final value in const [
                              1.0,
                              4.5,
                              7.0,
                              12.0,
                              15.0,
                              18.0,
                              25.0,
                            ])
                              _WeightChip(
                                label: '${_formatTons(value)} ton',
                                selected: (weight - value).abs() < 0.001,
                                onTap: () => setState(() {
                                  _weightError = null;
                                  _weightController.text = _formatTons(value);
                                }),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: _weightUnknown,
                  onChanged: (value) => setState(() {
                    _weightUnknown = value ?? false;
                    _weightError = null;
                  }),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppColors.brand,
                  title: Text(
                    'I\'m not sure of the weight',
                    style: AppType.body(
                      context,
                    ).copyWith(color: context.colors.textPrimary),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    otherController.dispose();
    if (saved != true && mounted) {
      setState(() {
        _material = previous.material;
        _weightController.text = previous.weight;
        _weightUnknown = previous.unknown;
        _weightError = null;
      });
    }
  }

  /// Next on the details step: point the user at whatever is missing.
  Future<void> _onDetailsNext() async {
    if (_draft.billedTo == 'receiver' && !_validateBillingParty()) {
      await _openGstSheet();
      return;
    }
    final weight = double.tryParse(_weightController.text.trim());
    if (!_weightUnknown && (weight == null || weight <= 0)) {
      setState(() {
        _weightError = AppLocalizations.of(context)!.clientBookingWeightError;
      });
      await _openGoodsSheet();
      return;
    }
    await _advanceFromWeightStep(unknown: _weightUnknown);
  }

  InputDecoration _weightStepInputDecoration(
    BuildContext context, {
    String? label,
    required String hint,
    Widget? prefixIcon,
    String? errorText,
  }) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
      borderSide: BorderSide(color: color),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: prefixIcon,
      errorText: errorText,
      labelStyle: AppType.body(context),
      hintStyle: AppType.title(context).copyWith(
        fontWeight: FontWeight.w400,
        color: context.colors.textTertiary,
      ),
      filled: true,
      fillColor: context.colors.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 42),
      border: border(context.colors.line),
      enabledBorder: border(context.colors.line),
      focusedBorder: border(AppColors.brand),
      errorBorder: border(const Color(0xFFE23A4B)),
      focusedErrorBorder: border(const Color(0xFFE23A4B)),
    );
  }

  Widget _buildItemDetailsStep(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mode = _draft.searchMode ?? BookingSearchMode.truck;
    final partMode = _isPartLoadSearchMode;
    final truckCategory = partMode
        ? 'part'
        : (_vehicle.id.isNotEmpty ? _vehicle.id : _vehicle.label);
    var brokerName = '';
    if (mode == BookingSearchMode.broker) {
      for (final broker in _eligibleBrokers) {
        if (broker.id == _draft.selectedBrokerId.trim()) {
          brokerName = broker.name.trim();
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SelectedTruckCard(
          category: truckCategory,
          title: partMode
              ? l10n.tripTypePartTruck
              : localizedVehicleOptionLabel(l10n, _vehicle),
          subtitle: [
            if (!partMode && _vehicle.capacity.trim().isNotEmpty)
              _vehicle.capacity.trim(),
            if (partMode && _draft.partTruckSizeCategory.isNotEmpty)
              labelForTruckCategory(
                _draft.partTruckSizeCategory,
                _draft.partTruckSizeCategory,
                l10n,
              ),
            if (brokerName.isNotEmpty) brokerName,
            if (_draft.distance > 0)
              '${_draft.distance.toStringAsFixed(_draft.distance % 1 == 0 ? 0 : 1)} km',
          ].join(' · '),
          onChange: () =>
              setState(() => _step = _BookingFlowStep.brokerSelection),
        ),
        const SizedBox(height: AppSpace.gap),
        _WeightStepRouteSummary(
          pickupAddress: _draft.from,
          dropAddress: _draft.to,
          onEditTap: () async {
            // Edit the whole route: loading first, then unloading, then
            // re-validate and re-quote for the new pair.
            final pickup = await _openLocationDetailsScreen(
              _LocationFieldKind.pickup,
            );
            if (pickup == null || !mounted) {
              return;
            }
            _applyDraftPickup(pickup);
            final drop = await _openLocationDetailsScreen(
              _LocationFieldKind.drop,
            );
            if (!mounted) {
              return;
            }
            if (drop != null) {
              _applyDraftDrop(drop);
            }
            await _resolveDistanceAndContinue();
          },
          actions: [
            _WeightStepActionChip(
              label: l10n.loadingPoint,
              icon: AppIcons.add_location_alt_rounded,
              onPressed: () => _addIntermediateStop(loading: true),
            ),
            _WeightStepActionChip(
              label: l10n.unloadingPoint,
              icon: AppIcons.add_road_rounded,
              onPressed: () => _addIntermediateStop(loading: false),
            ),
          ],
        ),
        if (_draft.loadingStops.isNotEmpty ||
            _draft.unloadingStops.isNotEmpty) ...[
          const SizedBox(height: AppSpace.gap),
          _IntermediateStopsList(
            loadingStops: _draft.loadingStops,
            unloadingStops: _draft.unloadingStops,
            onRemoveLoading: (index) =>
                _removeIntermediateStop(loading: true, index: index),
            onRemoveUnloading: (index) =>
                _removeIntermediateStop(loading: false, index: index),
          ),
        ],
        const SizedBox(height: 20),
        _SectionLabel('Goods'),
        const SizedBox(height: 8),
        _buildGoodsCard(context),
        if (_draft.transportType == 'intra') ...[
          const SizedBox(height: 20),
          _SectionLabel('Add-on services'),
          const SizedBox(height: 8),
          _ExpressDeliveryOptionCard(
            selected: _draft.isExpress,
            loading: _loadingExpressQuote,
            surcharge: _draft.expressSurcharge,
            expectedDeliveryHours: _draft.expectedDeliveryHours,
            insuranceIncluded: _draft.expressInsuranceIncluded,
            onChanged: (value) => unawaited(_setExpressDelivery(value)),
          ),
        ],
        const SizedBox(height: 20),
        _SectionLabel('Billing'),
        const SizedBox(height: 8),
        _buildGstCard(context),
        const SizedBox(height: AppSpace.gap),
        _FlowCard(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(
            children: [
              const _DetailsIcon(icon: AppIcons.description_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _ewayBillController,
                  style: AppType.title(
                    context,
                  ).copyWith(fontWeight: FontWeight.w400),
                  onChanged: (_) {
                    if (_ewayBillError != null) {
                      setState(() => _ewayBillError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'E-Way Bill No. (optional)',
                    labelStyle: AppType.body(context),
                    hintText: 'Enter now if you already have it',
                    hintStyle: AppType.body(
                      context,
                    ).copyWith(color: context.colors.textTertiary),
                    errorText: _ewayBillError,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ignore: unused_element
  Widget _buildScheduleHeaderActions(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _HeaderScheduleIconButton(
          icon: AppIcons.flash_on_rounded,
          tooltip: AppLocalizations.of(context)!.bookingBookNowTooltip,
          selected: !_draft.isScheduled,
          onTap: () {
            setState(() {
              _draft = _draft.copyWith(isScheduled: false);
            });
          },
        ),
        const SizedBox(width: 8),
        _HeaderScheduleIconButton(
          icon: AppIcons.event_available_rounded,
          tooltip: _draft.scheduledDate == null
              ? l10n.checkoutBookLater
              : l10n.clientBookingBookLaterAt(
                  _formatDateTime(_draft.scheduledDate!),
                ),
          selected: _draft.isScheduled,
          onTap: _pickScheduledDateTime,
        ),
      ],
    );
  }

  Widget _buildWeightBottomActions(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final mode = _draft.searchMode ?? BookingSearchMode.truck;
    final busy = _submitting || _startingSearch;
    final amount = _draft.amount > 0
        ? _draft.amount
        : _priceValue(_vehicle.price);
    final label = _isPartLoadSearchMode
        ? 'Find Part Truck'
        : mode == BookingSearchMode.broker
        ? l10n.continueAction
        : '${l10n.findTruck} · ${localizedVehicleOptionLabel(l10n, _vehicle)}';
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpace.page,
        12,
        AppSpace.page,
        bottomInset + 12,
      ),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpace.sheetRadius),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (amount > 0 && !_isPartLoadSearchMode) ...[
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Estimated fare', style: AppType.body(context)),
                      Text(
                        'Final price is agreed with the lorry owner',
                        style: AppType.body(context).copyWith(fontSize: 10),
                      ),
                    ],
                  ),
                ),
                Text(_formatRupees(amount), style: AppType.price(context)),
              ],
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            height: AppSpace.buttonHeight,
            child: FilledButton(
              onPressed: busy ? null : _onDetailsNext,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.brand,
                disabledBackgroundColor: AppColors.brand.withValues(alpha: 0.6),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
                ),
                textStyle: AppType.button(context),
              ),
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_draft.isExpress) ...[
          _ExpressBookingSummaryCard(
            surcharge: _draft.expressSurcharge,
            expectedDeliveryHours: _draft.expectedDeliveryHours,
            insuranceIncluded: _draft.expressInsuranceIncluded,
          ),
          const SizedBox(height: 12),
        ],
        if (_draft.estimatedDeliveryDate != null ||
            _draft.expectedDeliveryHours != null) ...[
          _DeliveryEstimateCard(
            estimatedDeliveryDate: _draft.estimatedDeliveryDate,
            estimatedDeliveryDays: _draft.estimatedDeliveryDays,
            expectedDeliveryHours: _draft.expectedDeliveryHours,
            isExpress: _draft.isExpress,
          ),
          const SizedBox(height: 12),
        ],
        if (_haltingNote != null) ...[
          _HaltingInfoCard(message: _haltingNote!),
          const SizedBox(height: 12),
        ],
        _CheckoutChoiceCard(
          selectedMethod: _selectedPaymentMethod,
          advanceAmount: _advanceAmount,
          loadingAdvanceAmount: _loadingAdvanceAmount,
          allowToBeBilled:
              _postNegotiationPayment && _activeBookingId?.isNotEmpty == true,
          onSelect: (method) {
            setState(() => _selectedPaymentMethod = method);
          },
        ),
      ],
    );
  }

  /// Payment options shown in the "Choose payment method" sheet, in order.
  List<_PaymentOptionData> _paymentOptions(AppLocalizations l10n) {
    final allowToBeBilled =
        _postNegotiationPayment && _activeBookingId?.isNotEmpty == true;
    return [
      _PaymentOptionData(
        method: PaymentMethod.googlePay,
        title: l10n.paymentPayNow,
        subtitle: l10n.secureCheckout,
        icon: AppIcons.lock_outline_rounded,
        enabled: true,
      ),
      _PaymentOptionData(
        method: PaymentMethod.advance,
        title: l10n.advance,
        subtitle: _loadingAdvanceAmount
            ? l10n.clientBookingFetchingAdvance
            : _advanceAmount == null
            ? l10n.clientBookingAdvanceUnavailable
            : l10n.clientBookingAdvanceAmountNow(
                _formatRupees(_advanceAmount!),
              ),
        icon: _loadingAdvanceAmount
            ? AppIcons.hourglass_top_rounded
            : AppIcons.payments_outlined,
        enabled: _advanceAmount != null && !_loadingAdvanceAmount,
      ),
      _PaymentOptionData(
        method: PaymentMethod.wallet,
        title: 'Pay from Wallet',
        subtitle: 'Use wallet balance',
        icon: AppIcons.account_balance_wallet_rounded,
        enabled: true,
      ),
      _PaymentOptionData(
        method: PaymentMethod.payLater,
        title: l10n.toPay,
        subtitle: l10n.payOnDelivery,
        icon: AppIcons.local_shipping_outlined,
        enabled: true,
      ),
      _PaymentOptionData(
        method: PaymentMethod.toBeBilled,
        title: l10n.toBeBilled,
        subtitle: allowToBeBilled
            ? l10n.noCollectionNow
            : l10n.afterDriverConfirm,
        icon: AppIcons.receipt_long_outlined,
        enabled: allowToBeBilled,
      ),
    ];
  }

  /// The option the current [_selectedPaymentMethod] maps to. Card / UPI
  /// methods all fall under "Pay Now".
  _PaymentOptionData _selectedPaymentOption(AppLocalizations l10n) {
    final options = _paymentOptions(l10n);
    return options.firstWhere(
      (o) => o.method == _selectedPaymentMethod,
      orElse: () => options.first,
    );
  }

  Future<void> _openPaymentMethodSheet() async {
    final l10n = AppLocalizations.of(context)!;
    final picked = await showModalBottomSheet<PaymentMethod>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final current = _selectedPaymentOption(l10n).method;
        final bottom = MediaQuery.of(sheetContext).viewPadding.bottom;
        return Material(
          color: sheetContext.colors.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpace.sheetRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.fromLTRB(0, 8, 0, bottom + 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetGrabber(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.page, 12, 4, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Choose payment method',
                          style: AppType.screenTitle(sheetContext),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(AppIcons.close_rounded, size: 24),
                      ),
                    ],
                  ),
                ),
                for (final option in _paymentOptions(l10n))
                  _PaymentOptionRow(
                    option: option,
                    selected: option.method == current,
                    onTap: () => Navigator.of(sheetContext).pop(option.method),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _selectedPaymentMethod = picked);
    }
  }

  Future<void> _openFareBreakupSheet(double total) async {
    final express = _draft.isExpress ? _draft.expressSurcharge : 0.0;
    final tripFare = max(0.0, total - express);
    final l10n = AppLocalizations.of(context)!;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final bottom = MediaQuery.of(sheetContext).viewPadding.bottom;
        Widget line(String label, String value, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: bold
                      ? AppType.title(sheetContext)
                      : AppType.body(sheetContext).copyWith(
                          fontSize: 14,
                          color: sheetContext.colors.textPrimary,
                        ),
                ),
              ),
              Text(
                value,
                style: bold
                    ? AppType.price(sheetContext)
                    : AppType.title(
                        sheetContext,
                      ).copyWith(fontWeight: FontWeight.w400),
              ),
            ],
          ),
        );
        return Material(
          color: sheetContext.colors.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpace.sheetRadius),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.page,
              8,
              AppSpace.page,
              bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetGrabber(),
                const SizedBox(height: 16),
                Text('Fare breakup', style: AppType.screenTitle(sheetContext)),
                const SizedBox(height: 12),
                line('Trip fare', _formatRupees(tripFare)),
                if (express > 0)
                  line('Express delivery', _formatRupees(express)),
                if (_advanceAmount != null &&
                    _selectedPaymentMethod == PaymentMethod.advance)
                  line(l10n.advance, _formatRupees(_advanceAmount!)),
                const Divider(height: 24),
                line('Total', _formatRupees(total), bold: true),
                const SizedBox(height: 4),
                Text(
                  'Final fare is what you and the lorry owner agreed.',
                  style: AppType.body(sheetContext),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaymentMapSheetStep(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final amount = _draft.amount > 0
        ? _draft.amount
        : _priceValue(_vehicle.price);
    final selected = _selectedPaymentOption(l10n);
    final selectedMethod = _selectedPaymentMethod;
    final ctaLabel = selectedMethod == PaymentMethod.payLater
        ? l10n.clientBookingConfirmToPay
        : selectedMethod == PaymentMethod.toBeBilled
        ? l10n.clientBookingConfirmBilling
        : selectedMethod == PaymentMethod.advance
        ? l10n.clientBookingPayAdvance
        : l10n.clientBookingPaySecurely;
    final truckLabel = _draft.truckCategory == 'part'
        ? l10n.tripTypePartTruck
        : localizedVehicleOptionLabel(l10n, _vehicle);
    final truckArtKey = _draft.truckCategory == 'part'
        ? 'part'
        : (_vehicle.id.isNotEmpty ? _vehicle.id : _vehicle.label);

    void goBack() {
      if (_bookingCreated && _postNegotiationPayment) {
        _resetUnpaidPaymentBookingForRetry(
          step: _BookingFlowStep.brokerSelection,
        );
        return;
      }
      setState(() => _step = _BookingFlowStep.brokerSelection);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: context.colors.surface,
              child: SafeArea(
                bottom: false,
                child: SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      const SizedBox(width: 4),
                      IconButton(
                        onPressed: goBack,
                        icon: const Icon(AppIcons.arrow_back_rounded, size: 24),
                      ),
                      Text('Payment', style: AppType.screenTitle(context)),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.page,
                  AppSpace.page,
                  AppSpace.page,
                  24,
                ),
                children: [
                  _ReviewTruckCard(
                    truckLabel: truckLabel,
                    truckArtKey: truckArtKey,
                    distanceKm: _draft.distance,
                    pickup: _draft.from,
                    drop: _draft.to,
                    showRoute: _reviewShowRoute,
                    onToggleRoute: () =>
                        setState(() => _reviewShowRoute = !_reviewShowRoute),
                  ),
                  if (_draft.isExpress) ...[
                    const SizedBox(height: AppSpace.gap),
                    _ExpressBookingSummaryCard(
                      surcharge: _draft.expressSurcharge,
                      expectedDeliveryHours: _draft.expectedDeliveryHours,
                      insuranceIncluded: _draft.expressInsuranceIncluded,
                    ),
                  ],
                  if (_draft.estimatedDeliveryDate != null ||
                      _draft.expectedDeliveryHours != null) ...[
                    const SizedBox(height: AppSpace.gap),
                    _DeliveryEstimateCard(
                      estimatedDeliveryDate: _draft.estimatedDeliveryDate,
                      estimatedDeliveryDays: _draft.estimatedDeliveryDays,
                      expectedDeliveryHours: _draft.expectedDeliveryHours,
                      isExpress: _draft.isExpress,
                    ),
                  ],
                  if (_haltingNote != null) ...[
                    const SizedBox(height: AppSpace.gap),
                    _HaltingInfoCard(message: _haltingNote!),
                  ],
                  const SizedBox(height: 20),
                  _SectionLabel('Goods & billing'),
                  const SizedBox(height: 8),
                  _FlowCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _ReviewInfoRow(
                          icon: AppIcons.inventory_2_rounded,
                          label: 'Goods',
                          value: [
                            if (_draft.material.trim().isNotEmpty)
                              _draft.material.trim(),
                            if (_draft.weight > 0)
                              '${_formatTons(_draft.weight)} ton',
                          ].join(' · ').ifEmpty('Not added'),
                        ),
                        Divider(height: 1, color: context.colors.line),
                        _ReviewInfoRow(
                          icon: AppIcons.receipt_long_rounded,
                          label: 'GST',
                          value: _draft.billedTo == 'receiver'
                              ? 'Receiver pays · ${_draft.billingPartyGstin}'
                              : 'You pay',
                        ),
                        if (_draft.ewayBillNumber.trim().isNotEmpty) ...[
                          Divider(height: 1, color: context.colors.line),
                          _ReviewInfoRow(
                            icon: AppIcons.description_outlined,
                            label: 'E-Way Bill',
                            value: _draft.ewayBillNumber.trim(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            AnimatedSlide(
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeInOutCubic,
              offset: _paymentCompletionVisible
                  ? const Offset(0, 1.08)
                  : Offset.zero,
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.page,
                  12,
                  AppSpace.page,
                  bottomInset + 12,
                ),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppSpace.sheetRadius),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: _openPaymentMethodSheet,
                            borderRadius: BorderRadius.circular(
                              AppSpace.buttonRadius,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: context.colors.fillSubtle,
                                      borderRadius: BorderRadius.circular(
                                        AppSpace.buttonRadius,
                                      ),
                                    ),
                                    child: Icon(
                                      selected.icon,
                                      size: 22,
                                      color: AppColors.brand,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Choose payment method',
                                          style: AppType.body(context),
                                        ),
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                selected.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppType.title(context),
                                              ),
                                            ),
                                            const SizedBox(width: 2),
                                            Icon(
                                              AppIcons
                                                  .keyboard_arrow_down_rounded,
                                              size: 20,
                                              color: context.colors.textPrimary,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _formatRupees(amount),
                              style: AppType.price(context),
                            ),
                            GestureDetector(
                              onTap: () => _openFareBreakupSheet(amount),
                              child: Text(
                                'View breakup',
                                style: AppType.label(
                                  context,
                                ).copyWith(color: AppColors.brand),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: AppSpace.buttonHeight,
                      child: FilledButton(
                        onPressed: _submitting || _paymentCompletionVisible
                            ? null
                            : _next,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.brand,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppSpace.buttonRadius,
                            ),
                          ),
                          textStyle: AppType.button(context),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(ctaLabel),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_paymentCompletionVisible)
          const Positioned.fill(child: _BookingCompleteOverlay()),
      ],
    );
  }

  Future<void> _loadAdvanceAmount() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final bookingId = _activeBookingId;
    if (session == null || bookingId == null || bookingId.isEmpty) return;

    setState(() => _loadingAdvanceAmount = true);
    try {
      final response = await ref
          .read(apiClientProvider)
          .getBookingAdvanceAmount(
            accessToken: session.tokens.accessToken,
            id: bookingId,
          );
      if (!mounted) return;
      setState(() {
        _advanceAmount = _extractAdvanceAmount(response);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _advanceAmount = null;
      });
    } finally {
      if (mounted) {
        setState(() => _loadingAdvanceAmount = false);
      }
    }
  }

  Widget _buildSuccessStep(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final truckCategory = _isPartLoadSearchMode
        ? 'part'
        : (_vehicle.id.isNotEmpty ? _vehicle.id : _vehicle.label);
    if (_draft.isScheduled) {
      return _ScheduledBookingDoneCard(
        bookingReference: _bookingReference,
        scheduledDate: _draft.scheduledDate,
        from: _draft.from,
        to: _draft.to,
        onTrack: _goToClientTracking,
        onHome: _goToClientHome,
        truckCategory: truckCategory,
      );
    }
    return _BookingSuccessCard(
      bookingReference: _bookingReference,
      title: l10n.bookingConfirmed,
      message: l10n.bookingPlacedSuccessfully,
      truckCategory: truckCategory,
      truckLabel: _isPartLoadSearchMode
          ? l10n.tripTypePartTruck
          : localizedVehicleOptionLabel(l10n, _vehicle),
      from: _draft.from,
      to: _draft.to,
      onTrack: _goToClientTracking,
      onHome: _goToClientHome,
    );
  }

  Widget _buildWaitingStep(BuildContext context) {
    return _BookingWaitingCard(
      bookingReference: _bookingReference,
      driverRequest: _driverRequest,
      requestCount: _findTruckRequestCount,
      declinedCount: _findTruckDeclinedCount,
      searchRadiusKm: _draft.searchRadiusKm,
      showActions: true,
      onTrack: _goToClientTracking,
      onHome: _goToClientHome,
    );
  }

  void _goToClientTracking() {
    _bottomNavVisibleController.state = true;
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        router.go('/client/tracking');
      });
      return;
    }
    router.go('/client/tracking');
  }

  void _goToClientHome() {
    _bottomNavVisibleController.state = true;
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        router.go('/client/home');
      });
      return;
    }
    router.go('/client/home');
  }
}
