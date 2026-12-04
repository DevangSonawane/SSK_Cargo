part of '../client_flow_widgets.dart';

enum TripType { interCity, intraCity }

enum _LocationFieldKind { pickup, drop }

enum _MapPinTarget { pickup, drop }

class BookingStop {
  const BookingStop({
    required this.location,
    required this.lat,
    required this.lng,
  });

  final String location;
  final double lat;
  final double lng;

  LatLng get latLng => LatLng(lat, lng);

  Map<String, dynamic> toPayload() => <String, dynamic>{
    'location': location,
    'lat': lat,
    'lng': lng,
  };
}

class _SavedLocationShortcut {
  const _SavedLocationShortcut({
    required this.id,
    required this.label,
    required this.address,
    this.latitude,
    this.longitude,
    this.city = '',
    this.addressType = 'pickup',
  });

  final String id;
  final String label;
  final String address;
  final double? latitude;
  final double? longitude;
  final String city;
  final String addressType;

  factory _SavedLocationShortcut.fromJson(
    Map<String, dynamic> json, [
    AppLocalizations? l10n,
  ]) {
    return _SavedLocationShortcut(
      id: _locationString(json, const ['id']),
      label: _locationString(json, const ['label']).isEmpty
          ? (l10n?.locationFlowSavedAddress ?? 'Saved address')
          : _locationString(json, const ['label']),
      address: _locationString(json, const ['address']),
      latitude: _locationDouble(json, const ['lat', 'latitude']),
      longitude: _locationDouble(json, const ['lng', 'longitude']),
      city: _locationString(json, const ['city']),
      addressType: _locationString(json, const [
        'addressType',
        'address_type',
      ]).toLowerCase(),
    );
  }
}

String _locationString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key]?.toString().trim();
    if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
      return value;
    }
  }
  return '';
}

double? _locationDouble(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed != null) return parsed;
  }
  return null;
}

class _LocationDetailsScreen extends ConsumerStatefulWidget {
  const _LocationDetailsScreen({
    required this.kind,
    required this.initialValue,
    this.title,
    this.subtitle,
    this.mapButtonLabel,
    this.showCurrentLocation,
    this.pickupAddress,
  });

  /// Set when choosing the drop: shown as a grey row above the input, and
  /// tapping it goes back to change the pickup.
  final String? pickupAddress;
  final _LocationFieldKind kind;
  final String initialValue;
  final String? title;
  final String? subtitle;
  final String? mapButtonLabel;
  final bool? showCurrentLocation;

  @override
  ConsumerState<_LocationDetailsScreen> createState() =>
      _LocationDetailsScreenState();
}

class _LocationDetailsScreenState
    extends ConsumerState<_LocationDetailsScreen> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  final Random _random = Random();
  Timer? _debounce;
  String _sessionToken = '';
  bool _loadingSuggestions = false;
  bool _selectingSuggestion = false;
  String? _errorMessage;
  List<GooglePlaceSuggestion> _suggestions = const [];
  List<_SavedLocationShortcut> _savedAddresses = const [];
  bool _resolvingCurrentLocation = false;
  bool _applyingLocationSelection = false;
  GooglePlaceSelection? _pendingLocationSelection;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
    _focusNode = FocusNode();
    _sessionToken = _newSessionToken();
    _controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
    unawaited(_loadSavedAddresses());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final shouldAutofillCurrentLocation =
          _showCurrentLocation &&
          widget.kind == _LocationFieldKind.pickup &&
          _controller.text.trim().isEmpty;
      if (shouldAutofillCurrentLocation) {
        unawaited(
          Future<void>.delayed(const Duration(milliseconds: 350), () {
            if (mounted && _controller.text.trim().isEmpty) {
              return _useCurrentLocation();
            }
          }),
        );
      } else {
        _focusNode.requestFocus();
      }
    });
  }

  Future<void> _loadSavedAddresses() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;

    try {
      final response = await ref
          .read(apiClientProvider)
          .getSavedAddresses(accessToken: session.tokens.accessToken);
      if (!mounted) return;
      final payload = response['data'];
      final data = payload is Map<String, dynamic> ? payload : response;
      final raw =
          data['addresses'] ??
          data['items'] ??
          data['results'] ??
          data['rows'] ??
          data['data'];
      if (raw is! List) return;
      final l10n = AppLocalizations.of(context);
      setState(() {
        _savedAddresses = raw
            .whereType<Map>()
            .map(
              (item) => _SavedLocationShortcut.fromJson(
                item.cast<String, dynamic>(),
                l10n,
              ),
            )
            .where(
              (address) => address.id.isNotEmpty && address.address.isNotEmpty,
            )
            .toList(growable: false);
      });
    } catch (_) {
      // Saved addresses are a convenience; autocomplete remains available.
    }
  }

  List<_SavedLocationShortcut> get _matchingSavedAddresses {
    final isDropoff = widget.kind == _LocationFieldKind.drop;
    return _savedAddresses
        .where(
          (address) => isDropoff
              ? address.addressType == 'dropoff'
              : address.addressType != 'dropoff',
        )
        .take(8)
        .toList(growable: false);
  }

  void _selectSavedAddress(_SavedLocationShortcut address) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(
      GooglePlaceSelection(
        placeId: '',
        formattedAddress: address.address,
        latitude: address.latitude,
        longitude: address.longitude,
        city: address.city,
        // A city-level saved shortcut can never satisfy an active pincode
        // whitelist on its own — no pincode is asserted here (web parity:
        // the saved-address chip resets the pincode to null entirely).
        pincode: '',
      ),
    );
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_selectingSuggestion) {
      return;
    }
    if (_focusNode.hasFocus && _controller.text.trim().isNotEmpty) {
      _scheduleSearch();
      return;
    }
    if (!_focusNode.hasFocus) {
      setState(() {
        _suggestions = const [];
      });
    }
  }

  void _onTextChanged() {
    if (_applyingLocationSelection) {
      return;
    }
    if (_selectingSuggestion) {
      return;
    }
    _pendingLocationSelection = null;
    if (!_focusNode.hasFocus) {
      return;
    }
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() {
        _suggestions = const [];
        _errorMessage = null;
      });
      _sessionToken = _newSessionToken();
      return;
    }
    _scheduleSearch();
    setState(() {});
  }

  void _applyLocationSelection(GooglePlaceSelection selection) {
    _applyingLocationSelection = true;
    _controller
      ..text = selection.formattedAddress
      ..selection = TextSelection.collapsed(offset: _controller.text.length);
    _applyingLocationSelection = false;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _pendingLocationSelection = selection;
      _suggestions = const [];
      _errorMessage = null;
      _sessionToken = _newSessionToken();
    });
  }

  void _submitLocation() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      return;
    }
    final pending = _pendingLocationSelection;
    Navigator.of(context).pop(
      pending != null && pending.formattedAddress.trim() == text
          ? pending
          : GooglePlaceSelection(
              placeId: '',
              formattedAddress: text,
              latitude: null,
              longitude: null,
              city: '',
            ),
    );
  }

  void _scheduleSearch() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _search);
  }

  Future<void> _search() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      return;
    }

    setState(() {
      _loadingSuggestions = true;
      _errorMessage = null;
    });

    try {
      final service = ref.read(googlePlacesServiceProvider);
      final suggestions = await service.autocomplete(
        input: text,
        sessionToken: _sessionToken,
      );
      if (!mounted) return;
      setState(() {
        _suggestions = suggestions;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = userFacingError(error);
        _suggestions = const [];
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingSuggestions = false;
        });
      }
    }
  }

  Future<void> _selectSuggestion(GooglePlaceSuggestion suggestion) async {
    setState(() {
      _loadingSuggestions = true;
      _errorMessage = null;
      _selectingSuggestion = true;
      _suggestions = const [];
    });

    try {
      FocusManager.instance.primaryFocus?.unfocus();
      final service = ref.read(googlePlacesServiceProvider);
      final selection = await service.fetchPlaceSelection(
        placeId: suggestion.placeId,
      );
      if (!mounted) return;
      _controller
        ..text = selection.formattedAddress.isNotEmpty
            ? selection.formattedAddress
            : suggestion.description
        ..selection = TextSelection.collapsed(offset: _controller.text.length);
      Navigator.of(context).pop(
        GooglePlaceSelection(
          placeId: selection.placeId,
          formattedAddress: _controller.text,
          latitude: selection.latitude,
          longitude: selection.longitude,
          city: selection.city,
          // Geofencing: capture the postal_code component of the precise
          // address right here, same as lat/lng (web PlacesAutocompleteInput
          // selectPrediction). Null if Google gave none — e.g. whole-city
          // results — which is passed to the whitelist verbatim.
          pincode: selection.pincode,
        ),
      );
      setState(() {
        _sessionToken = _newSessionToken();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = userFacingError(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingSuggestions = false;
          _selectingSuggestion = false;
        });
      }
    }
  }

  String _newSessionToken() {
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final randomPart = _random.nextInt(1 << 32).toRadixString(36);
    return '$timestamp$randomPart'.substring(
      0,
      min(36, timestamp.length + randomPart.length),
    );
  }

  String get _hintText => widget.kind == _LocationFieldKind.pickup
      ? AppLocalizations.of(context)!.locationFlowPickupHint
      : AppLocalizations.of(context)!.locationFlowDropHint;

  String get _title =>
      widget.title ??
      (widget.kind == _LocationFieldKind.pickup
          ? AppLocalizations.of(context)!.locationFlowPickupTitle
          : AppLocalizations.of(context)!.locationFlowDropTitle);

  String get _subtitle =>
      widget.subtitle ??
      (widget.kind == _LocationFieldKind.pickup
          ? AppLocalizations.of(context)!.locationFlowPickupSubtitle
          : AppLocalizations.of(context)!.locationFlowDropSubtitle);

  String get _useCurrentLocationLabel =>
      widget.kind == _LocationFieldKind.pickup
      ? AppLocalizations.of(context)!.locationFlowUseCurrentPickup
      : AppLocalizations.of(context)!.locationFlowUseCurrent;

  String get _mapButtonLabel =>
      widget.mapButtonLabel ??
      AppLocalizations.of(context)!.locationFlowSelectOnMap;

  IconData get _fieldIcon => widget.kind == _LocationFieldKind.pickup
      ? AppIcons.arrow_upward_rounded
      : AppIcons.arrow_downward_rounded;

  Color get _fieldIconColor => widget.kind == _LocationFieldKind.pickup
      ? const Color(0xFF38B47A)
      : const Color(0xFFF05252);

  bool get _showCurrentLocation =>
      widget.showCurrentLocation ?? widget.kind == _LocationFieldKind.pickup;

  Future<void> _useCurrentLocation() async {
    if (!_showCurrentLocation || _resolvingCurrentLocation) {
      return;
    }

    // Fast path: reuse the fix prefetched right after login so the
    // "Fetching your current location..." spinner is skipped entirely.
    final cached = ref.read(userLocationProvider).valueOrNull;
    if (cached != null && cached.isFresh && cached.address.isNotEmpty) {
      _applyLocationSelection(
        GooglePlaceSelection(
          placeId: '',
          formattedAddress: cached.address,
          latitude: cached.latitude,
          longitude: cached.longitude,
          city: '',
        ),
      );
      // Refresh quietly in the background for next time.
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
            content: Text(
              AppLocalizations.of(context)!.locationFlowTurnOnLocation,
            ),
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
              AppLocalizations.of(context)!.locationFlowPermissionNeeded,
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
      final address = await service.reverseGeocode(
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (!mounted) return;

      if (address.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.locationFlowResolveCurrent,
            ),
          ),
        );
        return;
      }

      _applyLocationSelection(
        GooglePlaceSelection(
          placeId: '',
          formattedAddress: address,
          latitude: position.latitude,
          longitude: position.longitude,
          city: '',
        ),
      );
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isPickup = widget.kind == _LocationFieldKind.pickup;
    final saved = _matchingSavedAddresses;
    final canSubmit =
        _controller.text.trim().isNotEmpty && !_resolvingCurrentLocation;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            // Header: back + title, like every Porter screen.
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(AppIcons.arrow_back_rounded, size: 24),
                    color: context.colors.textPrimary,
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                  ),
                  Expanded(
                    child: Text(
                      _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.screenTitle(context),
                    ),
                  ),
                  if (isPickup)
                    IconButton(
                      onPressed: () => _showServiceableAreasSheet(context),
                      tooltip: l10n.serviceableAreasTitle,
                      icon: Icon(
                        AppIcons.info_outline_rounded,
                        size: 22,
                        color: context.colors.textSecondary,
                      ),
                    ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.page,
                  4,
                  AppSpace.page,
                  AppSpace.page,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_subtitle, style: AppType.body(context)),
                  ),
                  _FlowCard(
                    child: Column(
                      children: [
                        if ((widget.pickupAddress ?? '').isNotEmpty) ...[
                          Row(
                            children: [
                              Container(
                                width: 20,
                                height: 20,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF16A34A),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  AppIcons.arrow_upward_rounded,
                                  color: Colors.white,
                                  size: 13,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Material(
                                  color: context.colors.fillSubtle,
                                  borderRadius: BorderRadius.circular(
                                    AppSpace.buttonRadius,
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      AppSpace.buttonRadius,
                                    ),
                                    onTap: () => Navigator.of(context).pop(),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        10,
                                        8,
                                        10,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              widget.pickupAddress!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppType.body(
                                                context,
                                              ).copyWith(fontSize: 14),
                                            ),
                                          ),
                                          Icon(
                                            AppIcons.chevron_right_rounded,
                                            size: 20,
                                            color: context.colors.textSecondary,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: _fieldIconColor,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _fieldIcon,
                                color: Colors.white,
                                size: 13,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    AppSpace.buttonRadius,
                                  ),
                                  border: Border.all(
                                    color: AppColors.brand,
                                    width: 1.5,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: TextField(
                                        controller: _controller,
                                        focusNode: _focusNode,
                                        textInputAction: TextInputAction.search,
                                        cursorColor: AppColors.brand,
                                        style: AppType.title(
                                          context,
                                        ).copyWith(fontWeight: FontWeight.w400),
                                        decoration: InputDecoration(
                                          hintText: _hintText,
                                          hintStyle: AppType.title(context)
                                              .copyWith(
                                                fontWeight: FontWeight.w400,
                                                color:
                                                    context.colors.textTertiary,
                                              ),
                                          filled: false,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                vertical: 14,
                                              ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 40,
                                      height: 40,
                                      child: Center(
                                        child: _loadingSuggestions
                                            ? const SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              )
                                            : _controller.text.isEmpty
                                            ? const SizedBox.shrink()
                                            : IconButton(
                                                onPressed: () {
                                                  _controller.clear();
                                                  _focusNode.requestFocus();
                                                },
                                                icon: Icon(
                                                  AppIcons.close_rounded,
                                                  size: 18,
                                                  color: context
                                                      .colors
                                                      .textSecondary,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_resolvingCurrentLocation) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.locationFlowFetching,
                      style: AppType.body(context),
                    ),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.locationFlowSuggestionsError,
                      style: AppType.body(
                        context,
                      ).copyWith(color: context.colors.dangerEmphasis),
                    ),
                  ],
                  const SizedBox(height: AppSpace.gap),
                  // Porter-style action blocks. Pickup gets "Select on map"
                  // and "Use current location" side by side, 50/50.
                  Row(
                    children: [
                      Expanded(
                        child: _LocationActionBlock(
                          icon: AppIcons.location_on_outlined,
                          label: _mapButtonLabel,
                          onTap: _openMapPicker,
                        ),
                      ),
                      if (_showCurrentLocation) ...[
                        const SizedBox(width: AppSpace.gap),
                        Expanded(
                          child: _LocationActionBlock(
                            icon: AppIcons.my_location_rounded,
                            label: _useCurrentLocationLabel,
                            busy: _resolvingCurrentLocation,
                            onTap: _resolvingCurrentLocation
                                ? null
                                : _useCurrentLocation,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_suggestions.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.gap),
                    _FlowCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final entry in _suggestions.asMap().entries) ...[
                            if (entry.key > 0)
                              Divider(
                                height: 1,
                                indent: 48,
                                color: context.colors.divider,
                              ),
                            _LocationSuggestionTile(
                              suggestion: entry.value,
                              onTap: () => _selectSuggestion(entry.value),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ] else if (saved.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(
                      l10n.locationFlowSavedTitle,
                      style: AppType.label(
                        context,
                      ).copyWith(color: context.colors.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    _FlowCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final entry in saved.asMap().entries) ...[
                            if (entry.key > 0)
                              Divider(
                                height: 1,
                                indent: 48,
                                color: context.colors.divider,
                              ),
                            _SavedAddressRow(
                              address: entry.value,
                              onTap: () => _selectSavedAddress(entry.value),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                12,
                AppSpace.page,
                12,
              ),
              decoration: BoxDecoration(
                color: context.colors.surface,
                boxShadow: AppSpace.cardShadow,
              ),
              child: SizedBox(
                width: double.infinity,
                height: AppSpace.buttonHeight,
                child: FilledButton(
                  onPressed: canSubmit ? _submitLocation : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brand,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: context.colors.fillSubtle,
                    disabledForegroundColor: context.colors.textTertiary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        AppSpace.buttonRadius,
                      ),
                    ),
                    textStyle: AppType.button(context),
                  ),
                  child: Text(l10n.continueAction),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMapPicker() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final selection = await Navigator.of(context).push<GooglePlaceSelection>(
      MaterialPageRoute(
        builder: (context) => _MapLocationPickerScreen(kind: widget.kind),
      ),
    );
    if (selection == null || !mounted) {
      return;
    }

    _controller
      ..text = selection.formattedAddress
      ..selection = TextSelection.collapsed(offset: _controller.text.length);
    Navigator.of(context).pop(selection);
  }
}

class _IntermediateStopDetailsScreen extends StatelessWidget {
  const _IntermediateStopDetailsScreen({required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _LocationDetailsScreen(
      kind: loading ? _LocationFieldKind.pickup : _LocationFieldKind.drop,
      initialValue: '',
      title: loading
          ? l10n.locationFlowAddLoading
          : l10n.locationFlowAddUnloading,
      subtitle: loading
          ? l10n.locationFlowAddLoadingHint
          : l10n.locationFlowAddUnloadingHint,
      mapButtonLabel: loading
          ? l10n.locationFlowPinLoading
          : l10n.locationFlowPinUnloading,
      showCurrentLocation: loading,
    );
  }
}

class _MapLocationPickerScreen extends ConsumerStatefulWidget {
  const _MapLocationPickerScreen({required this.kind});

  final _LocationFieldKind kind;

  @override
  ConsumerState<_MapLocationPickerScreen> createState() =>
      _MapLocationPickerScreenState();
}

class _MapLocationPickerScreenState
    extends ConsumerState<_MapLocationPickerScreen> {
  static const LatLng _defaultCenter = LatLng(19.0760, 72.8777);

  GoogleMapController? _mapController;
  LatLng _center = _defaultCenter;
  LatLng? _ownLocation;
  bool _locationPermissionGranted = false;
  bool _locatingOwnLocation = false;
  bool _resolving = false;
  bool _dragging = false;
  // Live address under the pin, refreshed when the camera settles.
  GooglePlaceSelection? _preview;
  LatLng? _previewFor;
  bool _previewLoading = false;
  int _previewSeq = 0;

  bool get _isPickup => widget.kind == _LocationFieldKind.pickup;

  String get _setLocationTitle {
    final l10n = AppLocalizations.of(context)!;
    return _isPickup
        ? l10n.locationFlowSetPickupLocation
        : l10n.locationFlowSetDropLocation;
  }

  String get _useThisLocationLabel {
    final l10n = AppLocalizations.of(context)!;
    return _isPickup
        ? l10n.locationFlowUseThisPickup
        : l10n.locationFlowUseThisDrop;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadCurrentPosition());
  }

  Future<LatLng?> _loadCurrentPosition() async {
    // Fast path: centre the map instantly on the login-prefetched fix.
    final cached = ref.read(userLocationProvider).valueOrNull;
    if (cached != null && cached.isFresh) {
      final center = LatLng(cached.latitude, cached.longitude);
      if (mounted) {
        setState(() {
          _center = center;
          _ownLocation = center;
          _locationPermissionGranted = true;
        });
      }
      // Camera may not be ready yet — retry once after first frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mapController?.animateCamera(CameraUpdate.newLatLngZoom(center, 15));
      });
      unawaited(
        _mapController?.animateCamera(CameraUpdate.newLatLngZoom(center, 15)),
      );
      ref.read(userLocationProvider.notifier).refreshInBackground();
      return center;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return null;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      if (mounted) {
        setState(() {
          _locationPermissionGranted = true;
        });
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return null;
      final center = LatLng(position.latitude, position.longitude);
      setState(() {
        _center = center;
        _ownLocation = center;
      });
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
      await _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(center, 15),
      );
      return center;
    } catch (_) {
      // The picker remains usable from the default map center.
      return null;
    }
  }

  Future<void> _returnToOwnLocation() async {
    if (_locatingOwnLocation) {
      return;
    }
    setState(() {
      _locatingOwnLocation = true;
    });
    try {
      if (_ownLocation == null) {
        await _loadCurrentPosition();
      }
      final ownLocation = _ownLocation;
      if (ownLocation == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.locationFlowOwnUnavailable,
            ),
          ),
        );
        return;
      }
      setState(() {
        _center = ownLocation;
      });
      await _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(ownLocation, 15),
      );
    } finally {
      if (mounted) {
        setState(() {
          _locatingOwnLocation = false;
        });
      }
    }
  }

  Future<void> _refreshPreview() async {
    final target = _center;
    final seq = ++_previewSeq;
    setState(() => _previewLoading = true);
    try {
      final resolved = await ref
          .read(googlePlacesServiceProvider)
          .reverseGeocodeSelection(
            latitude: target.latitude,
            longitude: target.longitude,
          );
      if (!mounted || seq != _previewSeq) return;
      setState(() {
        _preview = resolved.formattedAddress.isEmpty ? null : resolved;
        _previewFor = target;
      });
    } catch (_) {
      // The confirm button resolves again and shows any error.
    } finally {
      if (mounted && seq == _previewSeq) {
        setState(() => _previewLoading = false);
      }
    }
  }

  Future<void> _confirmLocation() async {
    if (_resolving) {
      return;
    }
    setState(() {
      _resolving = true;
    });
    try {
      final cached = _preview;
      final resolved = cached != null && _previewFor == _center
          ? cached
          : await ref
                .read(googlePlacesServiceProvider)
                .reverseGeocodeSelection(
                  latitude: _center.latitude,
                  longitude: _center.longitude,
                );
      if (!mounted) return;
      if (resolved.formattedAddress.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.locationFlowResolvePoint,
            ),
          ),
        );
        return;
      }
      Navigator.of(context).pop(
        GooglePlaceSelection(
          placeId: '',
          formattedAddress: resolved.formattedAddress,
          latitude: _center.latitude,
          longitude: _center.longitude,
          city: resolved.city,
          // Map-picked points reach the whitelist too (see
          // GooglePlacesService.reverseGeocodeSelection for why a Plus Code
          // first result may legitimately leave this empty).
          pincode: resolved.pincode,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    } finally {
      if (mounted) {
        setState(() {
          _resolving = false;
        });
      }
    }
  }

  Widget _buildPreviewText(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final preview = _preview;
    if (_dragging || (_previewLoading && preview == null)) {
      return Column(
        key: const ValueKey('loading'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _dragging
                ? l10n.locationFlowMovePin
                : l10n.locationFlowFindingAddress,
            style: AppType.title(context),
          ),
          const SizedBox(height: 6),
          const _SkeletonBar(width: 200, height: 12),
        ],
      );
    }
    if (preview == null) {
      return Column(
        key: const ValueKey('hint'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.locationFlowMovePin, style: AppType.title(context)),
          const SizedBox(height: 2),
          Text(l10n.locationFlowPinHint, style: AppType.body(context)),
        ],
      );
    }
    final full = preview.formattedAddress.trim();
    final comma = full.indexOf(',');
    final title = comma > 0 ? full.substring(0, comma).trim() : full;
    final rest = comma > 0 ? full.substring(comma + 1).trim() : '';
    return Column(
      key: ValueKey(full),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.title(context),
        ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            rest,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.body(context),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          GoogleMap(
            style: ClientMapTheme.styleFor(context),
            initialCameraPosition: CameraPosition(target: _center, zoom: 15),
            myLocationEnabled: _locationPermissionGranted,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            compassEnabled: false,
            mapToolbarEnabled: false,
            onMapCreated: (controller) {
              _mapController = controller;
              final ownLocation = _ownLocation;
              if (ownLocation != null) {
                unawaited(
                  controller.animateCamera(
                    CameraUpdate.newLatLngZoom(ownLocation, 15),
                  ),
                );
              }
            },
            onCameraMove: (position) {
              _center = position.target;
            },
            onCameraMoveStarted: () {
              if (!_dragging && mounted) {
                setState(() {
                  _dragging = true;
                });
              }
            },
            onCameraIdle: () {
              if (_dragging && mounted) {
                setState(() {
                  _dragging = false;
                });
              }
              if (mounted && _previewFor != _center) {
                unawaited(_refreshPreview());
              }
            },
          ),
          Center(
            child: _CenterPin(
              lifted: _dragging,
              color: _isPickup
                  ? const Color(0xFF22B573)
                  : const Color(0xFFEF4058),
              tooltip: _isPickup
                  ? 'Goods will be picked up here'
                  : 'Goods will be delivered here',
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: [
                  _MapCircleButton(
                    icon: AppIcons.arrow_back_rounded,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        borderRadius: BorderRadius.circular(
                          AppSpace.buttonRadius,
                        ),
                        boxShadow: AppSpace.cardShadow,
                      ),
                      child: Text(
                        _setLocationTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.label(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: AppSpace.page),
                  child: _MapCircleButton(
                    icon: AppIcons.my_location_rounded,
                    loading: _locatingOwnLocation,
                    onTap: _locatingOwnLocation ? () {} : _returnToOwnLocation,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.page,
                    20,
                    AppSpace.page,
                    AppSpace.page + MediaQuery.paddingOf(context).bottom,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(AppSpace.sheetRadius),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 16,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _setLocationTitle,
                        style: AppType.caption(
                          context,
                        ).copyWith(color: context.colors.textTertiary),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              AppIcons.location_on_rounded,
                              color: _isPickup
                                  ? const Color(0xFF22B573)
                                  : const Color(0xFFEF4058),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              child: _buildPreviewText(context),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _OutlineChangeButton(
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: AppSpace.buttonHeight,
                        child: FilledButton(
                          onPressed: _resolving ? null : _confirmLocation,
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
                          child: _resolving
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      AppLocalizations.of(
                                        context,
                                      )!.locationFlowFindingAddress,
                                    ),
                                  ],
                                )
                              : Text(_useThisLocationLabel),
                        ),
                      ),
                    ],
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

class _MapCircleButton extends StatelessWidget {
  const _MapCircleButton({
    required this.icon,
    required this.onTap,
    this.loading = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.surface,
      shape: CircleBorder(side: BorderSide(color: context.colors.line)),
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 42,
          height: 42,
          child: loading
              ? Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.colors.textSecondary,
                    ),
                  ),
                )
              : Icon(icon, color: context.colors.textPrimary),
        ),
      ),
    );
  }
}

/// Centre pin with a ground shadow and a small tooltip above it. Lifts
/// while the camera moves so the pin feels detached from the map.
class _CenterPin extends StatelessWidget {
  const _CenterPin({
    required this.lifted,
    required this.color,
    required this.tooltip,
  });

  final bool lifted;
  final Color color;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    // The pin tip sits on the map centre: the column is shifted up by half
    // its own height so its bottom edge lands on the centre point.
    return IgnorePointer(
      child: FractionalTranslation(
        translation: const Offset(0, -0.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: lifted ? 0 : 1,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1D2939),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  tooltip,
                  style: AppType.label(context).copyWith(color: Colors.white),
                ),
              ),
            ),
            CustomPaint(
              size: const Size(12, 6),
              painter: _TooltipTailPainter(
                lifted ? Colors.transparent : const Color(0xFF1D2939),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedSlide(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              offset: lifted ? const Offset(0, -0.25) : Offset.zero,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.4),
                          blurRadius: lifted ? 16 : 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 3, height: 14, color: color),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: lifted ? 14 : 8,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: lifted ? 0.15 : 0.3),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TooltipTailPainter extends CustomPainter {
  const _TooltipTailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TooltipTailPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _OutlineChangeButton extends StatelessWidget {
  const _OutlineChangeButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: AppColors.brand,
        side: BorderSide(color: context.colors.line),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
        ),
        textStyle: AppType.label(context),
      ),
      child: const Text('Change'),
    );
  }
}

/// Grey shimmer-free placeholder bar used while content loads.
class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({this.width, this.height = 10});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: context.colors.fillSubtle,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}

class _LocationSuggestionTile extends StatelessWidget {
  const _LocationSuggestionTile({
    required this.suggestion,
    required this.onTap,
  });

  final GooglePlaceSuggestion suggestion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final distance = suggestion.distanceMeters;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Icon(
              AppIcons.location_on_outlined,
              size: 20,
              color: context.colors.textSecondary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    suggestion.mainText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title(context),
                  ),
                  if (suggestion.secondaryText.isNotEmpty)
                    Text(
                      suggestion.secondaryText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body(context),
                    ),
                ],
              ),
            ),
            if (distance != null) ...[
              const SizedBox(width: 10),
              Text(
                '${(distance / 1000).toStringAsFixed(distance >= 1000 ? 1 : 0)} km',
                style: AppType.body(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// White rounded card with the soft shadow used across the booking flow.
class _FlowCard extends StatelessWidget {
  const _FlowCard({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(AppSpace.card),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        boxShadow: AppSpace.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _SavedAddressRow extends StatelessWidget {
  const _SavedAddressRow({required this.address, required this.onTap});

  final _SavedLocationShortcut address;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = address.label.toLowerCase();
    final icon = label.contains('home')
        ? AppIcons.home_rounded
        : label.contains('shop') ||
              label.contains('office') ||
              label.contains('work')
        ? AppIcons.apartment_rounded
        : AppIcons.place_outlined;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: context.colors.textSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    address.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title(context),
                  ),
                  if (address.address.isNotEmpty)
                    Text(
                      address.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body(context),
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

extension TripTypeDisplayLabel on TripType {
  // Home header labels: this switch is trip DISTANCE (it drives
  // transport_type inter/intra for pricing), not the truck mode. It used to
  // say 'Full truck'/'Part truck', which now collides with the real Part
  // Truck (shared) booking mode — hence the truthful city labels.
  String get displayLabel => switch (this) {
    TripType.interCity => 'Inter-city',
    TripType.intraCity => 'Intra-city',
  };

  String get helperText => switch (this) {
    TripType.interCity => 'Dedicated truck for one shipment',
    TripType.intraCity => 'Share capacity and optimize cost',
  };
}

/// Localized display label for a trip type. `TripType.displayLabel` stays
/// English because callers key off it; prefer this wherever the value is
/// only rendered.
String localizedTripTypeLabel(AppLocalizations l10n, TripType type) {
  return switch (type) {
    TripType.interCity => l10n.tripTypeFullTruck,
    TripType.intraCity => l10n.tripTypePartTruck,
  };
}

/// Localized helper line for a trip type. See [localizedTripTypeLabel].
String localizedTripTypeHelperText(AppLocalizations l10n, TripType type) {
  return switch (type) {
    TripType.interCity => l10n.tripTypeFullTruckHelper,
    TripType.intraCity => l10n.tripTypePartTruckHelper,
  };
}

/// Half-width action block on the location screen ("Select on map",
/// "Use current location").
class _LocationActionBlock extends StatelessWidget {
  const _LocationActionBlock({
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(AppSpace.cardRadius),
      elevation: 0,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSpace.cardRadius),
          boxShadow: AppSpace.cardShadow,
          color: context.colors.surface,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpace.cardRadius),
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(icon, size: 20, color: AppColors.brand),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.label(
                        context,
                      ).copyWith(color: AppColors.brand),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
