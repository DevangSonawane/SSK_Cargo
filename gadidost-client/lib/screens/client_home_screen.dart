import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gadidost_core/features/booking/controllers/client_bookings_controller.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/providers/app_providers.dart';
import 'package:gadidost_core/providers/client_kyc_gate_provider.dart';
import 'package:gadidost_core/providers/user_location_provider.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_core/widgets/truck_art.dart';
import 'package:gadidost_client/widgets/home_offer_banners.dart';
import 'package:gadidost_client/widgets/home_schedule_sheet.dart';
import 'package:gadidost_client/widgets/home_service_sheet.dart';

/// Client home: pickup bar, our trucks as cards, and offer banners.
///
/// Tapping a truck opens "Choose your service" (Full truck / Part truck /
/// Book later). The truck picked here is pre-selected in the booking flow.
class ClientHomeScreen extends ConsumerStatefulWidget {
  const ClientHomeScreen({super.key});

  @override
  ConsumerState<ClientHomeScreen> createState() => _ClientHomeScreenState();
}

class _ClientHomeScreenState extends ConsumerState<ClientHomeScreen> {
  /// Index into the booking flow's vehicle list (`resolveVehicleOptions`),
  /// so it can be passed straight through as `initialVehicleIndex`.
  int? _selectedVehicleIndex;
  bool _kycStatusResolved = false;

  @override
  void initState() {
    super.initState();
    // Safety net: if login-time prefetch was skipped/denied, warm the
    // cache here so the booking flow still opens instantly.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(userLocationProvider.notifier).prefetch();
        ref.read(clientKycGateProvider.notifier).ensureLoaded().whenComplete(
          () {
            if (mounted) setState(() => _kycStatusResolved = true);
          },
        );
      }
    });
  }

  bool get _bookingLocked =>
      _kycStatusResolved && !ref.read(clientKycGateProvider).verified;

  List<VehicleOption> _vehicles(AppLocalizations l10n) {
    final typesState = ref.read(vehicleTypesProvider);
    return resolveVehicleOptions(
      tripType: TripType.interCity,
      isLoading: typesState.isLoading,
      vehicleTypes: typesState.valueOrNull,
      l10n: l10n,
    );
  }

  Future<void> _chooseService({int? vehicleIndex}) async {
    if (_bookingLocked) return;
    final l10n = AppLocalizations.of(context)!;
    HapticFeedback.lightImpact();
    if (vehicleIndex != null) {
      setState(() => _selectedVehicleIndex = vehicleIndex);
    }
    final index = vehicleIndex ?? _selectedVehicleIndex;
    final vehicles = _vehicles(l10n);
    final vehicle = index != null && index < vehicles.length
        ? vehicles[index]
        : null;

    final service = await showHomeServiceSheet(
      context,
      vehicle: vehicle,
      vehicleLabel: vehicle == null
          ? null
          : localizedVehicleOptionLabel(l10n, vehicle),
    );
    if (service == null || !mounted) return;
    await _startBooking(service, vehicleIndex: index);
  }

  /// Opens the booking flow for [service]. Book later asks for the pickup
  /// time first. Used by the service sheet and the offer banners.
  Future<void> _startBooking(HomeService service, {int? vehicleIndex}) async {
    if (_bookingLocked) return;
    final l10n = AppLocalizations.of(context)!;
    final index = vehicleIndex ?? _selectedVehicleIndex;
    final vehicles = _vehicles(l10n);
    final vehicle = index != null && index < vehicles.length
        ? vehicles[index]
        : null;

    DateTime? scheduled;
    if (service == HomeService.bookLater) {
      final now = DateTime.now();
      scheduled = await showHomeScheduleSheet(
        context,
        initialDateTime: now.add(const Duration(hours: 3)),
      );
      if (scheduled == null || !mounted) return;
    }

    final category = vehicle == null ? '' : categoryForVehicleOption(vehicle);
    ref.read(bottomNavVisibleProvider.notifier).state = false;
    try {
      await showQuickBookingFlow(
        context,
        tripType: TripType.interCity,
        initialVehicleIndex: index ?? 0,
        initialSearchMode: service == HomeService.partTruck
            ? BookingSearchMode.partLoad
            : null,
        initialPartTruckSizeCategory: category == 'part' ? null : category,
        initialScheduledDate: scheduled,
      );
    } finally {
      if (mounted) {
        ref.read(bottomNavVisibleProvider.notifier).state = true;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bookingLocked =
        _kycStatusResolved && !ref.watch(clientKycGateProvider).verified;
    final typesState = ref.watch(vehicleTypesProvider);
    final vehicles = resolveVehicleOptions(
      tripType: TripType.interCity,
      isLoading: typesState.isLoading,
      vehicleTypes: typesState.valueOrNull,
      l10n: l10n,
    );
    // Part truck is a service in the sheet, not a truck card.
    final truckEntries = [
      for (var i = 0; i < vehicles.length; i++)
        if (categoryForVehicleOption(vehicles[i]) != 'part')
          (index: i, vehicle: vehicles[i]),
    ];
    final pickupAddress = ref
        .watch(userLocationProvider)
        .valueOrNull
        ?.address
        .trim();
    final bottomPadding =
        ClientBottomBar.barHeight + MediaQuery.paddingOf(context).bottom + 20;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: const Alignment(0, -0.2),
          colors: [context.colors.brandFill, context.colors.canvas],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpace.page,
            AppSpace.page,
            AppSpace.page,
            bottomPadding,
          ),
          children: [
            _PickupBar(
              address: pickupAddress,
              enabled: !bookingLocked,
              onTap: () => _chooseService(),
            ),
            const SizedBox(height: 20),
            _SectionHeader(title: 'Book a truck'),
            const SizedBox(height: 12),
            Opacity(
              opacity: bookingLocked ? 0.42 : 1,
              child: IgnorePointer(
                ignoring: bookingLocked,
                child: _TruckCarousel(
                  entries: truckEntries,
                  selectedIndex: _selectedVehicleIndex,
                  labelFor: (v) => localizedVehicleOptionLabel(l10n, v),
                  onTap: (index) => _chooseService(vehicleIndex: index),
                ),
              ),
            ),
            const SizedBox(height: 24),
            _SectionHeader(title: 'Offers for you'),
            const SizedBox(height: 12),
            Opacity(
              opacity: bookingLocked ? 0.42 : 1,
              child: IgnorePointer(
                ignoring: bookingLocked,
                child: HomeOfferBanners(
                  onPartTruck: () => _startBooking(HomeService.partTruck),
                  onBookLater: () => _startBooking(HomeService.bookLater),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickupBar extends StatelessWidget {
  const _PickupBar({
    required this.address,
    required this.enabled,
    required this.onTap,
  });

  final String? address;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = address?.isNotEmpty == true
        ? address!
        : 'Set your pickup location';
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        boxShadow: AppSpace.cardShadow,
      ),
      child: Material(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: Color(0xFF22B573),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    AppIcons.arrow_upward_rounded,
                    size: 13,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pick up from', style: AppType.label(context)),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  AppIcons.chevron_right_rounded,
                  size: 20,
                  color: context.colors.textPrimary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(title, style: AppType.title(context));
  }
}

/// One swipeable row of compact truck cards. It bleeds past the page
/// padding to the screen edges so the next card peeks in, hinting a swipe.
class _TruckCarousel extends StatelessWidget {
  const _TruckCarousel({
    required this.entries,
    required this.selectedIndex,
    required this.labelFor,
    required this.onTap,
  });

  final List<({int index, VehicleOption vehicle})> entries;
  final int? selectedIndex;
  final String Function(VehicleOption) labelFor;
  final ValueChanged<int> onTap;

  static const double _cardWidth = 124;
  static const double _cardHeight = 132;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fullWidth = constraints.maxWidth + AppSpace.page * 2;
        return SizedBox(
          height: _cardHeight + 8,
          child: OverflowBox(
            minWidth: fullWidth,
            maxWidth: fullWidth,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                2,
                AppSpace.page,
                6,
              ),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final entry = entries[i];
                return SizedBox(
                  width: _cardWidth,
                  child: _TruckCard(
                    vehicle: entry.vehicle,
                    label: labelFor(entry.vehicle),
                    selected: selectedIndex == entry.index,
                    height: _cardHeight,
                    onTap: () => onTap(entry.index),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _TruckCard extends StatelessWidget {
  const _TruckCard({
    required this.vehicle,
    required this.label,
    required this.selected,
    required this.onTap,
    this.height = 146,
  });

  final VehicleOption vehicle;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: height,
        decoration: BoxDecoration(
          color: selected ? context.colors.brandFill : context.colors.surface,
          borderRadius: BorderRadius.circular(AppSpace.cardRadius),
          border: Border.all(
            color: selected ? AppColors.brand : Colors.transparent,
            width: 1.5,
          ),
          boxShadow: AppSpace.cardShadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppSpace.cardRadius),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: TruckArt(
                            category: vehicle.id.isNotEmpty
                                ? vehicle.id
                                : vehicle.label,
                          ),
                        ),
                        if (selected)
                          const Positioned(
                            top: 0,
                            right: 0,
                            child: Icon(
                              AppIcons.check_circle_rounded,
                              size: 18,
                              color: AppColors.brand,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.title(context),
                            ),
                            if (vehicle.capacity.trim().isNotEmpty)
                              Text(
                                vehicle.capacity,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.body(context),
                              ),
                          ],
                        ),
                      ),
                      Icon(
                        AppIcons.chevron_right_rounded,
                        size: 20,
                        color: context.colors.textPrimary,
                      ),
                    ],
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
