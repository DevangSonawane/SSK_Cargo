import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/services/app_socket_service.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/features/booking/controllers/client_notifications_controller.dart';
import 'package:gadidost_core/features/booking/data/client_booking_models.dart';
import 'package:gadidost_core/features/booking/widgets/tracking_route_map_view.dart';
import 'package:gadidost_core/features/shared/data/trip_route_stop.dart';
import 'package:gadidost_core/features/shared/presentation/widgets/express_badge.dart';
import 'package:gadidost_core/features/shared/presentation/widgets/halting_timer_card.dart';
import 'package:gadidost_core/features/fleet/broker_flow_widgets.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

const double _brokerTrackingBottomNavClearance = 64;

class BrokerTrackingScreen extends ConsumerStatefulWidget {
  const BrokerTrackingScreen({super.key});

  @override
  ConsumerState<BrokerTrackingScreen> createState() =>
      _BrokerTrackingScreenState();
}

class _BrokerTrackingScreenState extends ConsumerState<BrokerTrackingScreen> {
  static const _query = (page: 1, limit: 100);
  StreamSubscription<Map<String, dynamic>>? _driverRequestSubscription;
  String? _lastNegotiationDialogKey;
  final TextEditingController _driverSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_connectSocket());
  }

  void _openNegotiationRequest(BrokerDriverRequest request) {
    context.push('/broker/request', extra: request);
  }

  Future<void> _refreshTrackingData() async {
    ref.invalidate(
      brokerDriversApiProvider((status: null, page: 1, limit: 100)),
    );
    await Future.wait([
      ref.refresh(brokerDriverRequestsProvider(_query).future),
      ref.refresh(brokerVehiclesProvider.future),
      ref.refresh(clientNotificationsProvider.future),
    ]);
  }

  void _maybeShowNegotiationDialog({
    required List<BrokerDriverRequest> timedOutRequests,
    required List<ClientNotification> negotiationNotifications,
  }) {
    BrokerDriverRequest? targetRequest;
    String? dialogKey;

    if (timedOutRequests.isNotEmpty) {
      targetRequest = timedOutRequests.first;
      dialogKey = 'request:${targetRequest.id}';
    } else if (negotiationNotifications.isNotEmpty) {
      final notification = negotiationNotifications.first;
      targetRequest = brokerDriverRequestFromNotificationPayload(
        notification.raw,
      );
      dialogKey = 'notification:${notification.id}';
    }

    if (targetRequest == null || dialogKey == null) {
      return;
    }

    if (_lastNegotiationDialogKey == dialogKey) {
      return;
    }
    _lastNegotiationDialogKey = dialogKey;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            child: GestureDetector(
              onTap: () {
                Navigator.of(dialogContext).pop();
                _openNegotiationRequest(targetRequest!);
              },
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  boxShadow: AppShadows.float,
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppLocalizations.of(
                              context,
                            )!.brokerTrackingDriverHasNotBegunNegotiation,
                            style: Theme.of(dialogContext).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(AppIcons.close_rounded),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppLocalizations.of(
                        context,
                      )!.brokerTrackingClickHereToNegotiateThisTimedOut,
                      style: Theme.of(dialogContext).textTheme.bodyMedium
                          ?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.45,
                          ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                          _openNegotiationRequest(targetRequest!);
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.brand,
                        ),
                        child: Text(AppLocalizations.of(context)!.negotiate),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    });
  }

  @override
  void dispose() {
    _driverRequestSubscription?.cancel();
    _driverSearchController.dispose();
    super.dispose();
  }

  Future<void> _connectSocket() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || !mounted) {
      return;
    }

    final socketService = ref.read(appSocketServiceProvider);
    await socketService.ensureConnected(
      accessToken: session.tokens.accessToken,
    );
    if (!mounted) {
      return;
    }

    await _driverRequestSubscription?.cancel();
    _driverRequestSubscription = socketService.driverRequestStream.listen((_) {
      if (!mounted) return;
      ref.invalidate(brokerDriverRequestsProvider(_query));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ref = this.ref;
    final driversAsync = ref.watch(
      brokerDriversApiProvider((status: null, page: 1, limit: 100)),
    );
    final trucksAsync = ref.watch(brokerVehiclesProvider);
    final driverRequestsAsync = ref.watch(brokerDriverRequestsProvider(_query));
    final notificationsAsync = ref.watch(clientNotificationsProvider);
    final timedOutRequests =
        driverRequestsAsync.valueOrNull
            ?.where(isActiveBrokerDriverRequest)
            .toList() ??
        const <BrokerDriverRequest>[];
    final negotiationNotifications =
        notificationsAsync.valueOrNull
            ?.where(
              (notification) =>
                  brokerLooksLikeTimedOutNegotiationPayload(notification.raw),
            )
            .where(
              (notification) => isActiveBrokerDriverRequest(
                brokerDriverRequestFromNotificationPayload(notification.raw),
              ),
            )
            .toList() ??
        const <ClientNotification>[];

    _maybeShowNegotiationDialog(
      timedOutRequests: timedOutRequests,
      negotiationNotifications: negotiationNotifications,
    );
    final listPadding = EdgeInsets.only(
      bottom:
          MediaQuery.paddingOf(context).bottom +
          _brokerTrackingBottomNavClearance,
    );

    return RefreshIndicator(
      color: AppColors.brand,
      onRefresh: _refreshTrackingData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: listPadding,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 12,
              20,
              20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (timedOutRequests.isNotEmpty) ...[
                  Text(
                    l10n.brokerTrackingRemainingNegotiation,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (
                    var index = 0;
                    index < timedOutRequests.length;
                    index++
                  ) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.warningFill,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: AppColors.warningBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  timedOutRequests[index].bookingNumber.isEmpty
                                      ? timedOutRequests[index].bookingId
                                      : timedOutRequests[index].bookingNumber,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                ),
                              ),
                              const Icon(
                                AppIcons.warning_amber_rounded,
                                color: AppColors.warningText,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${timedOutRequests[index].pickup} → ${timedOutRequests[index].drop}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.warningText),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${timedOutRequests[index].truckType} • ₹${timedOutRequests[index].amount.toStringAsFixed(0)}',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () => _openNegotiationRequest(
                                timedOutRequests[index],
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.brand,
                              ),
                              child: Text(
                                AppLocalizations.of(context)!.negotiate,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (index != timedOutRequests.length - 1)
                      const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 18),
                ],
                if (timedOutRequests.isEmpty &&
                    negotiationNotifications.isNotEmpty) ...[
                  Text(
                    AppLocalizations.of(
                      context,
                    )!.brokerTrackingNegotiationReady,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (
                    var index = 0;
                    index < negotiationNotifications.length;
                    index++
                  ) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Color(0xFFEAF4FB),
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: const Color(0xFFC7DAFF)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            negotiationNotifications[index].title.isEmpty
                                ? AppLocalizations.of(
                                    context,
                                  )!.brokerTrackingTimedOutNegotiation
                                : negotiationNotifications[index].title,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            negotiationNotifications[index].message.isEmpty
                                ? AppLocalizations.of(
                                    context,
                                  )!.brokerTrackingOpenToContinueNegotiation
                                : negotiationNotifications[index].message,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.accentBlue),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () => _openNegotiationRequest(
                                brokerDriverRequestFromNotificationPayload(
                                  negotiationNotifications[index].raw,
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.brand,
                              ),
                              child: Text(
                                AppLocalizations.of(context)!.negotiate,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (index != negotiationNotifications.length - 1)
                      const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 18),
                ],
                Text(
                  AppLocalizations.of(context)!.brokerTrackingDrivers,
                  style: AppType.screenTitle(context),
                ),
                const SizedBox(height: 2),
                Text(
                  AppLocalizations.of(
                    context,
                  )!.brokerTrackingMonitorYourDriversAndLiveTrips,
                  style: AppType.body(context),
                ),
                const SizedBox(height: 14),
                Container(
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.field),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: TextField(
                    controller: _driverSearchController,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 15),
                      prefixIcon: const Icon(
                        AppIcons.search_rounded,
                        color: AppColors.textTertiary,
                      ),
                      hintText: AppLocalizations.of(
                        context,
                      )!.brokerTrackingSearchDriversPhoneOrVehicle,
                      hintStyle: const TextStyle(
                        color: AppColors.textTertiary,
                        fontWeight: FontWeight.w600,
                      ),
                      suffixIcon: _driverSearchController.text.isNotEmpty
                          ? IconButton(
                              onPressed: () => setState(
                                () => _driverSearchController.clear(),
                              ),
                              icon: const Icon(
                                AppIcons.close_rounded,
                                color: AppColors.textTertiary,
                                size: 18,
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                // Title shrinks (ellipsis) and the button stays compact so
                // the row fits narrow phones instead of overflowing right.
                Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              AppLocalizations.of(
                                context,
                              )!.brokerTrackingYourDrivers,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '(${driversAsync.valueOrNull?.length ?? 0})',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => context.push('/broker/drivers/add'),
                      icon: const Icon(AppIcons.add, size: 18),
                      label: Text(
                        AppLocalizations.of(context)!.addDriver,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                driversAsync.when(
                  data: (drivers) {
                    final mergedDrivers = _brokerDriverRoster(
                      AppLocalizations.of(context)!,
                      drivers,
                      trucksAsync.valueOrNull ?? const <BrokerVehicle>[],
                    );
                    final query = _driverSearchController.text
                        .trim()
                        .toLowerCase();
                    final visibleDrivers = query.isEmpty
                        ? mergedDrivers
                        : mergedDrivers
                              .where((driver) {
                                final haystack = [
                                  driver.name,
                                  driver.phone,
                                  driver.email,
                                  driver.assignedVehicle,
                                  driver.currentLocation,
                                  driver.licenseNo,
                                ].join(' ').toLowerCase();
                                return query
                                    .split(RegExp(r'\s+'))
                                    .every(haystack.contains);
                              })
                              .toList(growable: false);

                    if (visibleDrivers.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              query.isEmpty
                                  ? AppLocalizations.of(
                                      context,
                                    )!.brokerTrackingNoDriversYet
                                  : AppLocalizations.of(
                                      context,
                                    )!.brokerTrackingNoDriversMatch(query),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              query.isEmpty
                                  ? AppLocalizations.of(
                                      context,
                                    )!.brokerTrackingCreateDriverFromPlus
                                  : AppLocalizations.of(
                                      context,
                                    )!.brokerTrackingTryDifferentQuery,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          var index = 0;
                          index < visibleDrivers.length;
                          index++
                        ) ...[
                          DriverListTile(
                            driver: visibleDrivers[index],
                            onTap: () => _showDriverActions(
                              context,
                              ref,
                              visibleDrivers[index],
                            ),
                            onEdit: () => context.push(
                              '/broker/drivers/add',
                              extra: visibleDrivers[index],
                            ),
                            onRemove: () => _confirmDeleteDriver(
                              context,
                              ref,
                              visibleDrivers[index],
                            ),
                          ),
                          if (index != visibleDrivers.length - 1)
                            const SizedBox(height: 10),
                        ],
                      ],
                    );
                  },
                  loading: () => const Padding(
                    padding: EdgeInsets.only(top: 36),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, stackTrace) => Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Text(
                      userFacingError(error),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.dangerText,
                      ),
                    ),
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

/// Roster is API drivers only — like the web app. Trucks are used solely to
/// fill in a missing assigned-vehicle plate for display. We never invent
/// phantom drivers from truck assignments: those ghosts survived deletes
/// (the truck kept the old name, so the row reappeared and "remove" looked
/// like it did nothing) and showed stale names the web app doesn't have.
List<BrokerDriver> _brokerDriverRoster(
  AppLocalizations l10n,
  List<BrokerDriver> drivers,
  List<BrokerVehicle> trucks,
) {
  final roster = <BrokerDriver>[];
  for (final driver in drivers) {
    final truck = _truckForDriver(trucks, driver);
    if (truck != null && driver.assignedVehicle.trim().isEmpty) {
      roster.add(
        BrokerDriver(
          id: driver.id,
          name: driver.name,
          email: driver.email,
          phone: driver.phone,
          licenseNo: driver.licenseNo,
          licenseExpiry: driver.licenseExpiry,
          aadhaar: driver.aadhaar,
          avatar: driver.avatar,
          vehicleType: driver.vehicleType.isNotEmpty
              ? driver.vehicleType
              : truck.label,
          status: driver.status,
          currentLocation: driver.currentLocation.isNotEmpty
              ? driver.currentLocation
              : l10n.brokerTrackingAssignedTo(truck.plateNumber),
          currentLatitude: driver.currentLatitude,
          currentLongitude: driver.currentLongitude,
          assignedVehicle: truck.plateNumber,
          onTripSince: driver.onTripSince,
          currentBookingRef: driver.currentBookingRef,
          activeTripId: driver.activeTripId,
          tripStatus: driver.tripStatus,
        ),
      );
    } else {
      roster.add(driver);
    }
  }

  roster.sort((a, b) {
    final aScore = a.status == BrokerDriverStatus.onTrip
        ? 0
        : a.status == BrokerDriverStatus.idle
        ? 1
        : 2;
    final bScore = b.status == BrokerDriverStatus.onTrip
        ? 0
        : b.status == BrokerDriverStatus.idle
        ? 1
        : 2;
    return aScore != bScore
        ? aScore.compareTo(bScore)
        : a.name.compareTo(b.name);
  });

  return roster;
}

BrokerVehicle? _truckForDriver(
  List<BrokerVehicle> trucks,
  BrokerDriver driver,
) {
  final driverId = driver.id.trim();
  final driverName = driver.name.trim().toLowerCase();
  final assigned = driver.assignedVehicle.trim();
  for (final truck in trucks) {
    if (driverId.isNotEmpty &&
        truck.driverId.trim().isNotEmpty &&
        truck.driverId.trim() == driverId) {
      return truck;
    }
    if (assigned.isNotEmpty &&
        (truck.plateNumber.trim() == assigned || truck.id == assigned)) {
      return truck;
    }
    final truckDriver = truck.assignedDriverName.trim();
    if (truckDriver.isNotEmpty &&
        driverName.isNotEmpty &&
        truckDriver.toLowerCase() == driverName) {
      return truck;
    }
  }
  return null;
}

Future<void> _showDriverActions(
  BuildContext context,
  WidgetRef ref,
  BrokerDriver driver,
) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      var resetting = false;
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> resetSession() async {
            final session = ref.read(authSessionProvider).valueOrNull;
            if (session == null) return;
            setDialogState(() => resetting = true);
            try {
              await ref
                  .read(apiClientProvider)
                  .forceLogoutDriver(
                    accessToken: session.tokens.accessToken,
                    id: driver.id,
                  );
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '${driver.name}\u2019s session has been reset — they can log in again now.',
                  ),
                ),
              );
            } catch (error) {
              if (!dialogContext.mounted) return;
              setDialogState(() => resetting = false);
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                SnackBar(
                  content: Text(userFacingError(error)),
                  backgroundColor: AppColors.dangerIcon,
                ),
              );
            }
          }

          final l10n = AppLocalizations.of(dialogContext)!;
          final initials = driver.name.trim().isEmpty
              ? '?'
              : driver.name
                    .trim()
                    .split(RegExp(r'\s+'))
                    .take(2)
                    .map((part) => part.characters.first.toUpperCase())
                    .join();
          return Dialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            backgroundColor: Colors.transparent,
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.card),
                boxShadow: AppShadows.float,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: driverAvatarColor(driver.status),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          initials,
                          style: Theme.of(dialogContext).textTheme.titleLarge
                              ?.copyWith(
                                color: driverAvatarTextColor(driver.status),
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              driver.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 5),
                            StatusPill(
                              label: driverStatusLabel(driver.status, l10n),
                              backgroundColor: driverStatusBackground(
                                driver.status,
                              ),
                              textColor: driverStatusColor(driver.status),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        icon: const Icon(AppIcons.close_rounded),
                        style: IconButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.fillSubtle,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      children: [
                        _DriverActionRow(
                          label: 'Truck',
                          value: driver.assignedVehicle.trim().isEmpty
                              ? 'Unassigned'
                              : driver.assignedVehicle,
                        ),
                        _DriverActionRow(
                          label: 'Phone',
                          value: driver.phone.trim().isEmpty
                              ? '—'
                              : driver.phone,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: resetting ? null : resetSession,
                      icon: resetting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(AppIcons.lock_outline_rounded, size: 19),
                      label: Text(
                        resetting ? 'Resetting…' : 'Reset login session',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.dangerIcon,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Signs them out everywhere so they can log in again.',
                    textAlign: TextAlign.center,
                    style: Theme.of(dialogContext).textTheme.bodySmall
                        ?.copyWith(color: AppColors.textTertiary, fontSize: 12),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _DriverActionRow extends StatelessWidget {
  const _DriverActionRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _confirmDeleteDriver(
  BuildContext context,
  WidgetRef ref,
  BrokerDriver driver,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(AppLocalizations.of(context)!.removeDriverQuestion),
        content: Text(
          AppLocalizations.of(context)!.deleteDriverFromFleet(driver.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.dangerIcon,
            ),
            child: Text(AppLocalizations.of(context)!.delete),
          ),
        ],
      );
    },
  );

  if (confirmed != true || !context.mounted) return;

  final session = ref.read(authSessionProvider).valueOrNull;
  if (session == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppLocalizations.of(context)!.signInAgainToDeleteDriver),
      ),
    );
    return;
  }

  try {
    await ref
        .read(apiClientProvider)
        .deleteDriver(accessToken: session.tokens.accessToken, id: driver.id);
    if (!context.mounted) return;
    ref.invalidate(
      brokerDriversApiProvider((status: null, page: 1, limit: 100)),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.driverRemoved)),
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
  }
}

class _DriverRequestsSheet extends ConsumerStatefulWidget {
  const _DriverRequestsSheet();

  @override
  ConsumerState<_DriverRequestsSheet> createState() =>
      _DriverRequestsSheetState();
}

class _DriverRequestsSheetState extends ConsumerState<_DriverRequestsSheet> {
  static const _query = (page: 1, limit: 100);
  bool _countering = false;
  bool _refreshing = false;
  StreamSubscription<Map<String, dynamic>>? _driverRequestSubscription;

  @override
  void initState() {
    super.initState();
    unawaited(_connectSocket());
  }

  @override
  void dispose() {
    _driverRequestSubscription?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      ref.invalidate(brokerDriverRequestsProvider(_query));
      await ref.read(brokerDriverRequestsProvider(_query).future);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _connectSocket() async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || !mounted) {
      return;
    }

    final socketService = ref.read(appSocketServiceProvider);
    await socketService.ensureConnected(
      accessToken: session.tokens.accessToken,
    );
    if (!mounted) {
      return;
    }

    await _driverRequestSubscription?.cancel();
    _driverRequestSubscription = socketService.driverRequestStream.listen((_) {
      if (!mounted) return;
      ref.invalidate(brokerDriverRequestsProvider(_query));
    });
  }

  Future<void> _runAction({
    required BrokerDriverRequest request,
    required Future<void> Function(SskApiClient api, String token) action,
  }) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    try {
      await action(ref.read(apiClientProvider), session.tokens.accessToken);
      ref.invalidate(brokerDriverRequestsProvider(_query));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.requestUpdated)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final requestsAsync = ref.watch(brokerDriverRequestsProvider(_query));
    final screenHeight = MediaQuery.of(context).size.height;
    return Padding(
      padding: EdgeInsets.only(
        left: 12,
        right: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 12,
      ),
      child: SizedBox(
        height: screenHeight * 0.88,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: EdgeInsets.fromLTRB(18, 18, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 54,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    AppLocalizations.of(context)!.driverRequests,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _refreshing ? null : _refresh,
                    icon: _refreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(AppIcons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: requestsAsync.when(
                  loading: () => Center(child: CircularProgressIndicator()),
                  error: (error, _) =>
                      Center(child: Text(userFacingError(error))),
                  data: (requests) {
                    if (requests.isEmpty) {
                      return Center(
                        child: Text(
                          AppLocalizations.of(context)!.noDriverRequestsYet,
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: requests.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final request = requests[index];
                        final brokerAssigned = request.noNegotiation;
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.fillSubtle,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      request.bookingNumber.isEmpty
                                          ? request.bookingId
                                          : request.bookingNumber,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    request.status,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: AppColors.brand,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ],
                              ),
                              if (brokerAssigned) ...[
                                const SizedBox(height: 8),
                                _BrokerAssignedInlineBadge(
                                  adminAssigned: request.isAdminAssigned,
                                ),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                '${request.clientName} • ${request.pickup} → ${request.drop}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: AppColors.textSecondary),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '₹${request.amount.toStringAsFixed(0)} • ${request.truckType}',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => _runAction(
                                        request: request,
                                        action: (api, token) =>
                                            api.acceptDriverRequestAsDriver(
                                              accessToken: token,
                                              id: request.id,
                                            ),
                                      ),
                                      child: Text(
                                        AppLocalizations.of(context)!.accept,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => _runAction(
                                        request: request,
                                        action: (api, token) =>
                                            api.rejectDriverRequestAsDriver(
                                              accessToken: token,
                                              id: request.id,
                                            ),
                                      ),
                                      child: Text(
                                        AppLocalizations.of(context)!.decline,
                                      ),
                                    ),
                                  ),
                                  if (!brokerAssigned &&
                                      !request.counterLimitReached) ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: FilledButton(
                                        onPressed: _countering
                                            ? null
                                            : () async {
                                                final counter =
                                                    await showDialog<
                                                      ({
                                                        double amount,
                                                        String note,
                                                      })
                                                    >(
                                                      context: context,
                                                      useRootNavigator: true,
                                                      barrierColor: Colors.black
                                                          .withValues(
                                                            alpha: 0.35,
                                                          ),
                                                      builder: (dialogContext) =>
                                                          _CounterFareDialog(
                                                            initialAmount: request
                                                                .amount
                                                                .toStringAsFixed(
                                                                  0,
                                                                ),
                                                          ),
                                                    );
                                                if (counter == null) return;
                                                setState(
                                                  () => _countering = true,
                                                );
                                                try {
                                                  await _runAction(
                                                    request: request,
                                                    action: (api, token) => api
                                                        .counterDriverRequestAsDriver(
                                                          accessToken: token,
                                                          id: request.id,
                                                          amount:
                                                              counter.amount,
                                                          // The dialog's note was
                                                          // collected but dropped
                                                          // before — web sends it.
                                                          note: counter.note,
                                                        ),
                                                  );
                                                } finally {
                                                  if (mounted) {
                                                    setState(
                                                      () => _countering = false,
                                                    );
                                                  }
                                                }
                                              },
                                        child: Text(
                                          AppLocalizations.of(
                                            context,
                                          )!.brokerTrackingChangeFare,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrokerAssignedInlineBadge extends StatelessWidget {
  const _BrokerAssignedInlineBadge({this.adminAssigned = false});

  final bool adminAssigned;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.brandFill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.brandBorder),
      ),
      child: Text(
        adminAssigned
            ? l10n.noNegotiationAdminAssignedNoFareChange
            : l10n.brokerTrackingBrokerAssignedNoFareChange,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.brand,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CounterFareDialog extends StatefulWidget {
  const _CounterFareDialog({required this.initialAmount});

  final String initialAmount;

  @override
  State<_CounterFareDialog> createState() => _CounterFareDialogState();
}

class _CounterFareDialogState extends State<_CounterFareDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(text: widget.initialAmount);
    _noteController = TextEditingController();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      title: Text(l10n.brokerTrackingChangeFareRequest),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              cursorColor: AppColors.brand,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.brokerTrackingAmount),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteController,
              cursorColor: AppColors.brand,
              style: const TextStyle(color: AppColors.textPrimary),
              maxLines: 2,
              inputFormatters: [LengthLimitingTextInputFormatter(500)],
              decoration: InputDecoration(labelText: l10n.brokerTrackingNote),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.brokerTrackingCancel),
        ),
        FilledButton(
          onPressed: () {
            final amount = double.tryParse(_amountController.text.trim());
            if (amount == null || amount <= 0) {
              Navigator.of(context).pop();
              return;
            }
            Navigator.of(
              context,
            ).pop((amount: amount, note: _noteController.text));
          },
          child: Text(l10n.brokerTrackingSend),
        ),
      ],
    );
  }
}

class _BrokerDriverTripSheet extends ConsumerStatefulWidget {
  const _BrokerDriverTripSheet({required this.driver});

  final BrokerDriver driver;

  @override
  ConsumerState<_BrokerDriverTripSheet> createState() =>
      _BrokerDriverTripSheetState();
}

class _BrokerDriverTripSheetState
    extends ConsumerState<_BrokerDriverTripSheet> {
  late Future<_BrokerDriverTripSnapshot> _snapshotFuture;
  bool _refreshing = false;
  bool _reassigning = false;
  int? _completingStopIndex;

  @override
  void initState() {
    super.initState();
    _snapshotFuture = _loadSnapshot();
  }

  String _resolveTripId() {
    if (widget.driver.activeTripId.isNotEmpty) {
      return widget.driver.activeTripId;
    }
    if (widget.driver.currentBookingRef.isNotEmpty) {
      return widget.driver.currentBookingRef;
    }
    return '';
  }

  Future<_BrokerDriverTripSnapshot> _loadSnapshot() async {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.read(authSessionProvider).valueOrNull;
    final tripId = _resolveTripId();
    if (session == null) {
      return _BrokerDriverTripSnapshot.fromDriver(
        driver: widget.driver,
        tripId: tripId,
        statusLabel: l10n.signInToLoadTripProgress,
        l10n: l10n,
      );
    }

    if (tripId.isEmpty) {
      return _BrokerDriverTripSnapshot.fromDriver(
        driver: widget.driver,
        tripId: tripId,
        statusLabel: widget.driver.hasCompletedTrip
            ? l10n.tripCompleted
            : l10n.driverLocationOnly,
        l10n: l10n,
      );
    }

    try {
      final api = ref.read(apiClientProvider);
      final tripResponse = await api.getTrip(
        accessToken: session.tokens.accessToken,
        tripId: tripId,
      );
      final incidentsResponse = await api.getTripIncidents(
        accessToken: session.tokens.accessToken,
        tripId: tripId,
      );

      final tripData = _tripMapOf(
        tripResponse['data'] ?? tripResponse['trip'] ?? tripResponse,
      );
      final tripPayload = _tripMapOf(
        tripData['trip'] ??
            tripData['booking'] ??
            tripData['shipment'] ??
            tripData,
      );
      final incidents = _tripListOfMaps(
        incidentsResponse['data'] ??
            incidentsResponse['incidents'] ??
            incidentsResponse,
      ).map(_BrokerTripIncident.fromJson).toList();

      return _BrokerDriverTripSnapshot(
        driver: widget.driver,
        tripId: tripId,
        shipment: _shipmentFromTripData(
          driver: widget.driver,
          tripId: tripId,
          tripData: tripPayload,
          l10n: l10n,
        ),
        incidents: incidents,
        statusLabel: _tripString(tripPayload, const [
          'status',
          'trip_status',
          'tripStatus',
          'delivery_status',
          'shipment_status',
        ]),
        tripAmount:
            _tripDouble(tripPayload, const [
              'amount',
              'total_amount',
              'total',
              'fare',
              'price',
              'value',
            ]) ??
            0,
        paymentStatus: _tripString(tripPayload, const [
          'payment_status',
          'paymentStatus',
        ]),
        jobRequestId: _tripString(tripPayload, const [
          'jobRequestId',
          'job_request_id',
          'jobId',
          'job_id',
        ]),
        truckId: _tripString(tripPayload, const [
          'truckId',
          'truck_id',
          'assignedTruckId',
          'assigned_truck_id',
        ]),
        startedAt: _tripDateTime(tripPayload, const [
          'startedAt',
          'started_at',
          'tripStartedAt',
          'trip_started_at',
        ]),
        haltingGraceHours: _tripDouble(tripPayload, [
          'haltingGraceHours',
          'halting_grace_hours',
        ]),
        haltingRatePerHour: _tripDouble(tripPayload, [
          'haltingRatePerHour',
          'halting_rate_per_hour',
        ]),
        haltingHours:
            _tripDouble(tripPayload, ['haltingHours', 'halting_hours']) ?? 0,
        haltingCharge:
            _tripDouble(tripPayload, ['haltingCharge', 'halting_charge']) ?? 0,
      );
    } catch (_) {
      return _BrokerDriverTripSnapshot.fromDriver(
        driver: widget.driver,
        tripId: tripId,
        statusLabel: widget.driver.tripStatus.isNotEmpty
            ? widget.driver.tripStatus
            : l10n.liveDetailsUnavailable,
        l10n: l10n,
      );
    }
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      ref.invalidate(
        brokerDriversApiProvider((status: null, page: 1, limit: 100)),
      );
      setState(() {
        _snapshotFuture = _loadSnapshot();
      });
      await _snapshotFuture;
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _reassignDriver(_BrokerDriverTripSnapshot snapshot) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final jobRequestId = snapshot.jobRequestId.trim();
    if (session == null || jobRequestId.isEmpty || _reassigning) {
      return;
    }

    setState(() => _reassigning = true);
    try {
      final drivers = await ref.read(
        brokerDriversApiProvider((status: null, page: 1, limit: 100)).future,
      );
      final trucks = await ref.read(brokerVehiclesProvider.future);
      if (!mounted) return;

      final draft = await showDialog<_ReassignDriverDraft>(
        context: context,
        builder: (dialogContext) => _ReassignDriverDialog(
          currentDriverId: snapshot.driver.id,
          currentDriverName: snapshot.driver.name,
          initialTruckId: snapshot.truckId,
          drivers: drivers,
          trucks: trucks,
        ),
      );
      if (draft == null) {
        return;
      }

      await ref
          .read(apiClientProvider)
          .assignDriverToJob(
            accessToken: session.tokens.accessToken,
            id: jobRequestId,
            driverId: draft.driverId,
            truckId: draft.truckId,
            reason: draft.reason,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.driverReassigned)),
      );
      ref.invalidate(
        brokerDriversApiProvider((status: null, page: 1, limit: 100)),
      );
      setState(() {
        _snapshotFuture = _loadSnapshot();
      });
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
      if (mounted) {
        setState(() => _reassigning = false);
      }
    }
  }

  Future<void> _reportIncident(_BrokerDriverTripSnapshot snapshot) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final tripId = snapshot.tripId;
    if (session == null || tripId.isEmpty) {
      return;
    }

    final reasonController = TextEditingController();
    final notesController = TextEditingController();
    final details = await showDialog<_IncidentReportPayload>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)!.reportIncident),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: reasonController,
                cursorColor: AppColors.brand,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.reason,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesController,
                cursorColor: AppColors.brand,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.notes,
                ),
                minLines: 2,
                maxLines: 4,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(
                  _IncidentReportPayload(
                    reason: reasonController.text.trim(),
                    notes: notesController.text.trim(),
                  ),
                );
              },
              child: Text(AppLocalizations.of(context)!.send),
            ),
          ],
        );
      },
    );

    if (details == null || details.reason.isEmpty) {
      return;
    }

    try {
      await ref
          .read(apiClientProvider)
          .reportTripIssue(
            accessToken: session.tokens.accessToken,
            tripId: tripId,
            reason: details.reason,
            notes: details.notes,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.incidentReported)),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  Future<void> _collectSettlement(_BrokerDriverTripSnapshot snapshot) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final tripId = snapshot.tripId;
    if (session == null || tripId.isEmpty) {
      return;
    }

    final mode = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)!.collectSettlement),
          content: Text(AppLocalizations.of(context)!.chooseSettlementMode),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop('cash'),
              child: Text(AppLocalizations.of(context)!.cash),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.of(dialogContext).pop('online'),
              child: Text(AppLocalizations.of(context)!.online),
            ),
          ],
        );
      },
    );

    if (mode == null || mode.isEmpty) {
      return;
    }

    try {
      await ref
          .read(apiClientProvider)
          .collectTripPayment(
            accessToken: session.tokens.accessToken,
            tripId: tripId,
            mode: mode,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.settlementUpdated),
        ),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  Future<void> _completeTrip(_BrokerDriverTripSnapshot snapshot) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final tripId = snapshot.tripId;
    if (session == null || tripId.isEmpty) {
      return;
    }

    try {
      await ref
          .read(apiClientProvider)
          .completeTrip(
            accessToken: session.tokens.accessToken,
            tripId: tripId,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.tripMarkedCompleted),
        ),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  Future<void> _completeStop(
    _BrokerDriverTripSnapshot snapshot,
    TripRouteStop stop,
  ) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final tripId = snapshot.tripId;
    if (session == null || tripId.isEmpty || _completingStopIndex != null) {
      return;
    }

    setState(() => _completingStopIndex = stop.index);
    try {
      await ref
          .read(apiClientProvider)
          .completeTripStop(
            accessToken: session.tokens.accessToken,
            tripId: tripId,
            index: stop.index,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(
              context,
            )!.stopMarkedCompleteWithLabel(stop.label),
          ),
        ),
      );
      await _refresh();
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
      if (mounted) {
        setState(() => _completingStopIndex = null);
      }
    }
  }

  Future<void> _updateIncidentMechanic(
    _BrokerTripIncident incident,
    _BrokerDriverTripSnapshot snapshot,
  ) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final tripId = snapshot.tripId;
    if (session == null || tripId.isEmpty || incident.id.isEmpty) {
      return;
    }

    final mechanicNameController = TextEditingController();
    final mechanicPhoneController = TextEditingController();
    final notesController = TextEditingController();

    final details = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)!.updateMechanic),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: mechanicNameController,
                cursorColor: AppColors.brand,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.mechanicName,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: mechanicPhoneController,
                cursorColor: AppColors.brand,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.mechanicPhone,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesController,
                cursorColor: AppColors.brand,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.notes,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(AppLocalizations.of(context)!.save),
            ),
          ],
        );
      },
    );

    if (details != true) {
      return;
    }

    try {
      await ref
          .read(apiClientProvider)
          .updateTripIncidentMechanic(
            accessToken: session.tokens.accessToken,
            tripId: tripId,
            incidentId: incident.id,
            status: 'assigned',
            mechanicName: mechanicNameController.text.trim(),
            mechanicPhone: mechanicPhoneController.text.trim(),
            notes: notesController.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.mechanicDetailsUpdated),
        ),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  Future<void> _resolveIncident(
    _BrokerTripIncident incident,
    _BrokerDriverTripSnapshot snapshot,
  ) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    final tripId = snapshot.tripId;
    if (session == null || tripId.isEmpty || incident.id.isEmpty) {
      return;
    }

    try {
      await ref
          .read(apiClientProvider)
          .resolveTripIncident(
            accessToken: session.tokens.accessToken,
            tripId: tripId,
            incidentId: incident.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.incidentResolved)),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final height = MediaQuery.of(context).size.height;
    return Padding(
      padding: EdgeInsets.all(12),
      child: Container(
        constraints: BoxConstraints(maxHeight: height * 0.9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: FutureBuilder<_BrokerDriverTripSnapshot>(
          future: _snapshotFuture,
          builder: (context, snapshot) {
            final data =
                snapshot.data ??
                _BrokerDriverTripSnapshot.fromDriver(
                  driver: widget.driver,
                  tripId: _resolveTripId(),
                  statusLabel: AppLocalizations.of(context)!.loading,
                  l10n: AppLocalizations.of(context)!,
                );

            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 54,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AppColors.line,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.driver.name,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                          ),
                        ),
                        IconButton(
                          onPressed: _refreshing ? null : _refresh,
                          icon: _refreshing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(AppIcons.refresh_rounded),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            this.context.push('/broker/settings/settlements');
                          },
                          child: Text(
                            AppLocalizations.of(context)!.settlements,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      data.tripId.isEmpty
                          ? AppLocalizations.of(
                              context,
                            )!.driverLocationActivityOverview
                          : AppLocalizations.of(context)!.tripId(data.tripId),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (data.shipment.isExpress) ...[
                      const SizedBox(height: 10),
                      const ExpressBadge(),
                    ],
                    const SizedBox(height: 14),
                    TrackingRouteMapView(
                      shipment: data.shipment,
                      liveMode: true,
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _TripInfoChip(
                          icon: AppIcons.route_rounded,
                          label: data.statusLabel.isEmpty
                              ? AppLocalizations.of(context)!.live
                              : data.statusLabel,
                        ),
                        _TripInfoChip(
                          icon: AppIcons.payments_rounded,
                          label: data.paymentStatus.isEmpty
                              ? AppLocalizations.of(context)!.paymentPending
                              : data.paymentStatus,
                        ),
                        _TripInfoChip(
                          icon: AppIcons.report_problem_rounded,
                          label: AppLocalizations.of(
                            context,
                          )!.incidentsCount(data.incidents.length),
                        ),
                        if (data.shipment.expectedDeliveryHours != null)
                          _TripInfoChip(
                            icon: AppIcons.schedule_rounded,
                            label: AppLocalizations.of(context)!
                                .brokerTrackingSLA(
                                  _formatTripHours(
                                    data.shipment.expectedDeliveryHours!,
                                  ),
                                ),
                          ),
                        if (data.shipment.slaOverageCharge > 0)
                          _TripInfoChip(
                            icon: AppIcons.warning_amber_rounded,
                            label: AppLocalizations.of(context)!
                                .brokerTrackingDelay(
                                  data.shipment.slaOverageCharge
                                      .toStringAsFixed(
                                        data.shipment.slaOverageCharge % 1 == 0
                                            ? 0
                                            : 2,
                                      ),
                                ),
                          ),
                      ],
                    ),
                    if (data.haltingGraceHours != null) ...[
                      const SizedBox(height: 14),
                      HaltingTimerCard(
                        status: data.statusLabel,
                        startedAt: data.startedAt,
                        haltingGraceHours: data.haltingGraceHours,
                        haltingRatePerHour: data.haltingRatePerHour,
                        haltingHours: data.haltingHours,
                        haltingCharge: data.haltingCharge,
                        showNotStarted: true,
                        showLiveChargeEstimate: true,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      AppLocalizations.of(context)!.tripProgress,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _TimelineSection(steps: data.shipment.timeline),
                    if (data.shipment.stops.any((stop) => stop.isExtraStop))
                      _BrokerStopsPanel(
                        stops: data.shipment.stops,
                        completingStopIndex: _completingStopIndex,
                        onComplete: data.tripId.isEmpty
                            ? null
                            : (stop) => _completeStop(data, stop),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: data.tripId.isEmpty
                                ? null
                                : () => _reportIncident(data),
                            icon: const Icon(AppIcons.warning_amber_rounded),
                            label: Text(
                              AppLocalizations.of(context)!.reportIssue,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: data.tripId.isEmpty
                                ? null
                                : () => _collectSettlement(data),
                            icon: const Icon(AppIcons.payments_rounded),
                            label: Text(AppLocalizations.of(context)!.settle),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: data.tripId.isEmpty
                                ? null
                                : () => _completeTrip(data),
                            icon: const Icon(AppIcons.check_circle_outline),
                            label: Text(
                              AppLocalizations.of(context)!.markComplete,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (data.jobRequestId.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _reassigning
                              ? null
                              : () => _reassignDriver(data),
                          icon: _reassigning
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(AppIcons.swap_horiz_rounded),
                          label: Text(
                            _reassigning
                                ? AppLocalizations.of(
                                    context,
                                  )!.brokerFlowReassigning
                                : AppLocalizations.of(context)!.reassignDriver,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      AppLocalizations.of(context)!.brokerTrackingIncidents,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (data.incidents.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.fillSubtle,
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Text(
                          data.tripId.isEmpty
                              ? AppLocalizations.of(
                                  context,
                                )!.brokerTrackingNoActiveTripIncidentData
                              : AppLocalizations.of(
                                  context,
                                )!.brokerTrackingNoIncidentsYet,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textSecondary),
                        ),
                      )
                    else
                      Column(
                        children: [
                          for (final incident in data.incidents) ...[
                            _TripIncidentCard(
                              incident: incident,
                              onResolve: () => _resolveIncident(incident, data),
                              onMechanic: () =>
                                  _updateIncidentMechanic(incident, data),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BrokerDriverTripSnapshot {
  const _BrokerDriverTripSnapshot({
    required this.driver,
    required this.tripId,
    required this.shipment,
    required this.incidents,
    required this.statusLabel,
    required this.tripAmount,
    required this.paymentStatus,
    this.jobRequestId = '',
    this.truckId = '',
    this.startedAt,
    this.haltingGraceHours,
    this.haltingRatePerHour,
    this.haltingHours = 0,
    this.haltingCharge = 0,
  });

  factory _BrokerDriverTripSnapshot.fromDriver({
    required BrokerDriver driver,
    required String tripId,
    required String statusLabel,
    required AppLocalizations l10n,
  }) {
    final shipment = TrackingDemoShipment(
      packageName: driver.name,
      trackingId: tripId.isEmpty ? driver.id : tripId,
      fromLocation: driver.currentLocation.isEmpty
          ? l10n.driverLocation
          : driver.currentLocation,
      toLocation: driver.assignedVehicle.isEmpty
          ? l10n.tripDestinationNotAvailable
          : driver.assignedVehicle,
      status: statusLabel,
      customerName: driver.name,
      weight: driver.vehicleType.isEmpty
          ? l10n.vehicleTracking
          : driver.vehicleType,
      liveLat: driver.currentLatitude,
      liveLng: driver.currentLongitude,
      timeline: _driverTimelineFromStatus(statusLabel, driver, l10n),
      bookingId: tripId.isEmpty ? null : tripId,
      bookingStatus: statusLabel,
      assignedDriverName: driver.name,
      assignedTruckName: driver.assignedVehicle,
    );
    return _BrokerDriverTripSnapshot(
      driver: driver,
      tripId: tripId,
      shipment: shipment,
      incidents: const [],
      statusLabel: statusLabel,
      tripAmount: 0,
      paymentStatus: '',
      jobRequestId: '',
      truckId: '',
    );
  }

  final BrokerDriver driver;
  final String tripId;
  final TrackingDemoShipment shipment;
  final List<_BrokerTripIncident> incidents;
  final String statusLabel;
  final double tripAmount;
  final String paymentStatus;
  final String jobRequestId;
  final String truckId;
  final DateTime? startedAt;
  final double? haltingGraceHours;
  final double? haltingRatePerHour;
  final double haltingHours;
  final double haltingCharge;
}

class _BrokerStopsPanel extends StatelessWidget {
  const _BrokerStopsPanel({
    required this.stops,
    required this.completingStopIndex,
    required this.onComplete,
  });

  final List<TripRouteStop> stops;
  final int? completingStopIndex;
  final ValueChanged<TripRouteStop>? onComplete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final extraStops = stops.where((stop) => stop.isExtraStop).toList();
    if (extraStops.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.only(top: 16),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.fillSubtle,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.brokerTrackingLoadingUnloadingStops,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            for (final stop in extraStops) ...[
              _BrokerStopRow(
                stop: stop,
                actionable:
                    !stop.isDone &&
                    TripRouteStop.nextActionableIndex(stops, stop.type) ==
                        stop.index,
                completing: completingStopIndex == stop.index,
                blocked: completingStopIndex != null,
                onComplete: onComplete,
              ),
              if (stop != extraStops.last) const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _BrokerStopRow extends StatelessWidget {
  const _BrokerStopRow({
    required this.stop,
    required this.actionable,
    required this.completing,
    required this.blocked,
    required this.onComplete,
  });

  final TripRouteStop stop;
  final bool actionable;
  final bool completing;
  final bool blocked;
  final ValueChanged<TripRouteStop>? onComplete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final color = stop.isDone
        ? AppColors.successText
        : stop.isLoading
        ? AppColors.warningText
        : AppColors.brand;
    final canComplete = actionable && !blocked && onComplete != null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            stop.isDone
                ? AppIcons.check_circle_rounded
                : stop.isLoading
                ? AppIcons.inventory_2_outlined
                : AppIcons.inventory_2_rounded,
            size: 19,
            color: color,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stop.label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                stop.location.isEmpty ? '-' : stop.location,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
              if (!stop.isDone && !actionable) ...[
                const SizedBox(height: 4),
                Text(
                  l10n.brokerTrackingCompleteEarlierStopFirst(stop.type),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (stop.isDone)
          const Icon(
            AppIcons.check_circle_rounded,
            color: AppColors.successText,
          )
        else
          OutlinedButton(
            onPressed: canComplete ? () => onComplete?.call(stop) : null,
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: completing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(stop.actionLabel),
          ),
      ],
    );
  }
}

class _BrokerTripIncident {
  const _BrokerTripIncident({
    required this.id,
    required this.title,
    required this.status,
    required this.notes,
    required this.mechanicName,
    required this.createdAt,
  });

  factory _BrokerTripIncident.fromJson(Map<String, dynamic> json) {
    return _BrokerTripIncident(
      id: _tripString(json, const ['id', 'incident_id', 'uuid']),
      title: _tripString(json, const ['title', 'reason', 'type', 'name']),
      status: _tripString(json, const ['status', 'state']),
      notes: _tripString(json, const ['notes', 'description', 'message']),
      mechanicName: _tripString(json, const [
        'mechanicName',
        'mechanic_name',
        'mechanic',
      ]),
      createdAt: _tripString(json, const [
        'createdAt',
        'created_at',
        'reported_at',
        'updated_at',
      ]),
    );
  }

  final String id;
  final String title;
  final String status;
  final String notes;
  final String mechanicName;
  final String createdAt;
}

class _IncidentReportPayload {
  const _IncidentReportPayload({required this.reason, required this.notes});

  final String reason;
  final String notes;
}

class _ReassignDriverDraft {
  const _ReassignDriverDraft({
    required this.driverId,
    required this.truckId,
    required this.reason,
  });

  final String driverId;
  final String truckId;
  final String reason;
}

class _ReassignDriverDialog extends StatefulWidget {
  const _ReassignDriverDialog({
    required this.currentDriverId,
    required this.currentDriverName,
    required this.initialTruckId,
    required this.drivers,
    required this.trucks,
  });

  final String currentDriverId;
  final String currentDriverName;
  final String initialTruckId;
  final List<BrokerDriver> drivers;
  final List<BrokerVehicle> trucks;

  @override
  State<_ReassignDriverDialog> createState() => _ReassignDriverDialogState();
}

class _ReassignDriverDialogState extends State<_ReassignDriverDialog> {
  late String _driverId;
  late String _truckId;
  final _reasonController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final candidates = widget.drivers
        .where((driver) => driver.id != widget.currentDriverId)
        .toList();
    _driverId = candidates.isEmpty ? '' : candidates.first.id;
    _truckId = widget.initialTruckId.isNotEmpty
        ? widget.initialTruckId
        : (widget.trucks.isEmpty ? '' : widget.trucks.first.id);
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final driverOptions = widget.drivers
        .where((driver) => driver.id != widget.currentDriverId)
        .toList();
    final truckOptions = widget.trucks;

    return AlertDialog(
      title: Text(AppLocalizations.of(context)!.reassignDriver),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)!.currentlyAssigned(
              widget.currentDriverName.isEmpty
                  ? AppLocalizations.of(context)!.driver
                  : widget.currentDriverName,
            ),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _driverId.isEmpty ? null : _driverId,
            isExpanded: true,
            isDense: true,
            itemHeight: 56,
            dropdownColor: Colors.white,
            menuMaxHeight: 320,
            borderRadius: BorderRadius.circular(AppRadius.field),
            icon: const Icon(
              AppIcons.keyboard_arrow_down_rounded,
              color: AppColors.textSecondary,
            ),
            decoration: brokerFieldDecoration(
              labelText: AppLocalizations.of(context)!.reassignTo,
              prefixIcon: AppIcons.person_rounded,
            ),
            items: [
              for (final driver in driverOptions)
                DropdownMenuItem(
                  value: driver.id,
                  child: Text(
                    driver.name.isEmpty ? 'Lorry Owner' : driver.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
            ],
            onChanged: (value) => setState(() => _driverId = value ?? ''),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _truckId.isEmpty ? null : _truckId,
            isExpanded: true,
            isDense: true,
            itemHeight: 56,
            dropdownColor: Colors.white,
            menuMaxHeight: 320,
            borderRadius: BorderRadius.circular(AppRadius.field),
            icon: const Icon(
              AppIcons.keyboard_arrow_down_rounded,
              color: AppColors.textSecondary,
            ),
            decoration: brokerFieldDecoration(
              labelText: AppLocalizations.of(context)!.truck,
              prefixIcon: AppIcons.local_shipping_rounded,
            ),
            items: [
              for (final truck in truckOptions)
                DropdownMenuItem(
                  value: truck.id,
                  child: Text(
                    [
                          if (truck.label.isNotEmpty) truck.label,
                          if (truck.plateNumber.isNotEmpty) truck.plateNumber,
                        ].join(' • ').isEmpty
                        ? AppLocalizations.of(context)!.truck
                        : [
                            if (truck.label.isNotEmpty) truck.label,
                            if (truck.plateNumber.isNotEmpty) truck.plateNumber,
                          ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
            ],
            onChanged: (value) => setState(() => _truckId = value ?? ''),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonController,
            cursorColor: AppColors.brand,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.reasonOptional,
              hintText: AppLocalizations.of(context)!.reassignReasonHint,
            ),
            minLines: 2,
            maxLines: 3,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context)!.cancel),
        ),
        FilledButton(
          onPressed: _driverId.isEmpty || _truckId.isEmpty
              ? null
              : () => Navigator.of(context).pop(
                  _ReassignDriverDraft(
                    driverId: _driverId,
                    truckId: _truckId,
                    reason: _reasonController.text.trim(),
                  ),
                ),
          child: Text(AppLocalizations.of(context)!.reassign),
        ),
      ],
    );
  }
}

class _TripInfoChip extends StatelessWidget {
  const _TripInfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.brand),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineSection extends StatelessWidget {
  const _TimelineSection({required this.steps});

  final List<TrackingTimelineStep> steps;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        for (var index = 0; index < steps.length; index++) ...[
          _TimelineRow(step: steps[index]),
          if (index != steps.length - 1)
            Container(
              margin: const EdgeInsets.only(left: 10),
              width: 2,
              height: 18,
              color: AppColors.line,
            ),
        ],
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.step});

  final TrackingTimelineStep step;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final color = step.completed ? AppColors.brand : AppColors.textTertiary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: step.completed ? AppColors.brandFill : AppColors.fillSubtle,
            shape: BoxShape.circle,
          ),
          child: Icon(
            step.completed
                ? AppIcons.check_rounded
                : AppIcons.radio_button_unchecked,
            size: 14,
            color: color,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.titleDisplay(AppLocalizations.of(context)!),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  step.subtitleDisplay(AppLocalizations.of(context)!),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TripIncidentCard extends StatelessWidget {
  const _TripIncidentCard({
    required this.incident,
    required this.onResolve,
    required this.onMechanic,
  });

  final _BrokerTripIncident incident;
  final VoidCallback onResolve;
  final VoidCallback onMechanic;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.fillSubtle,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  incident.title.isEmpty
                      ? AppLocalizations.of(context)!.brokerTrackingIncident
                      : incident.title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (incident.status.isNotEmpty)
                Text(
                  incident.status,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.brand,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          if (incident.notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              incident.notes,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
          if (incident.mechanicName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              l10n.brokerTrackingMechanic(incident.mechanicName),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (incident.createdAt.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              incident.createdAt,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onMechanic,
                  child: Text(AppLocalizations.of(context)!.mechanic),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: onResolve,
                  child: Text(AppLocalizations.of(context)!.resolve),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

List<TrackingTimelineStep> _driverTimelineFromStatus(
  String status,
  BrokerDriver driver,
  AppLocalizations l10n,
) {
  final text = status.trim().toLowerCase();
  final origin = driver.currentLocation.isEmpty
      ? l10n.driverLocation
      : driver.currentLocation;
  final destination = driver.assignedVehicle.isEmpty
      ? l10n.tripDestination
      : driver.assignedVehicle;
  if (const {'completed', 'delivered', 'closed', 'settled'}.contains(text)) {
    return [
      TrackingTimelineStep(
        title: l10n.assigned,
        subtitle: origin,
        completed: true,
      ),
      TrackingTimelineStep(
        title: l10n.inTransit,
        subtitle: destination,
        completed: true,
      ),
      TrackingTimelineStep(
        title: l10n.delivered,
        subtitle: l10n.tripCompleted,
        completed: true,
      ),
      TrackingTimelineStep(
        title: l10n.settled,
        subtitle: l10n.brokerUpdatedPayout,
        completed: true,
      ),
    ];
  }
  return [
    TrackingTimelineStep(
      title: l10n.assigned,
      subtitle: origin,
      completed: true,
    ),
    TrackingTimelineStep(
      title: l10n.inTransit,
      subtitle: destination,
      completed: true,
    ),
    TrackingTimelineStep(
      title: l10n.delivered,
      subtitle: l10n.pending,
      completed: false,
    ),
    TrackingTimelineStep(
      title: l10n.settled,
      subtitle: l10n.pending,
      completed: false,
    ),
  ];
}

TrackingDemoShipment _shipmentFromTripData({
  required BrokerDriver driver,
  required String tripId,
  required Map<String, dynamic> tripData,
  required AppLocalizations l10n,
}) {
  final status = _tripString(tripData, const [
    'status',
    'trip_status',
    'tripStatus',
    'delivery_status',
    'shipment_status',
  ]);
  final pickup = _tripString(tripData, const [
    'pickup_location',
    'pickupLocation',
    'origin',
    'from',
    'source_location',
  ]);
  final drop = _tripString(tripData, const [
    'dropoff_location',
    'dropoffLocation',
    'destination',
    'to',
    'target_location',
  ]);
  final currentLat = _tripDouble(tripData, const [
    'current_lat',
    'currentLat',
    'truck_lat',
    'truckLat',
    'lat',
  ]);
  final currentLng = _tripDouble(tripData, const [
    'current_lng',
    'currentLng',
    'truck_lng',
    'truckLng',
    'lng',
  ]);
  final pickupLat = _tripDouble(tripData, const [
    'pickup_lat',
    'pickupLat',
    'origin_lat',
    'source_lat',
  ]);
  final pickupLng = _tripDouble(tripData, const [
    'pickup_lng',
    'pickupLng',
    'origin_lng',
    'source_lng',
  ]);
  final dropLat = _tripDouble(tripData, const [
    'drop_lat',
    'dropLat',
    'destination_lat',
    'target_lat',
  ]);
  final dropLng = _tripDouble(tripData, const [
    'drop_lng',
    'dropLng',
    'destination_lng',
    'target_lng',
  ]);

  return TrackingDemoShipment(
    packageName:
        _tripString(tripData, const [
          'package_name',
          'packageName',
          'title',
          'cargo_name',
        ]).isEmpty
        ? driver.name
        : _tripString(tripData, const [
            'package_name',
            'packageName',
            'title',
            'cargo_name',
          ]),
    trackingId: tripId,
    fromLocation: pickup.isEmpty ? driver.currentLocation : pickup,
    toLocation: drop.isEmpty
        ? (driver.assignedVehicle.isEmpty
              ? l10n.brokerTrackingDestinationNotAvailable
              : driver.assignedVehicle)
        : drop,
    status: status.isEmpty
        ? (driver.hasCompletedTrip ? l10n.completed : l10n.inTransit)
        : status,
    customerName:
        _tripString(tripData, const [
          'client_name',
          'customer_name',
          'clientName',
          'customerName',
        ]).isEmpty
        ? driver.name
        : _tripString(tripData, const [
            'client_name',
            'customer_name',
            'clientName',
            'customerName',
          ]),
    weight:
        _tripString(tripData, const [
          'weight',
          'cargo_weight',
          'load_weight',
          'item_weight',
        ]).isEmpty
        ? (driver.vehicleType.isEmpty ? 'Vehicle tracking' : driver.vehicleType)
        : _tripString(tripData, const [
            'weight',
            'cargo_weight',
            'load_weight',
            'item_weight',
          ]),
    pickupLat: pickupLat,
    pickupLng: pickupLng,
    dropLat: dropLat,
    dropLng: dropLng,
    liveLat: currentLat ?? driver.currentLatitude,
    liveLng: currentLng ?? driver.currentLongitude,
    isExpress: _tripBool(tripData, const ['isExpress', 'is_express']),
    expectedDeliveryHours: _tripDouble(tripData, const [
      'expectedDeliveryHours',
      'expected_delivery_hours',
    ]),
    estimatedDeliveryDate: _tripDateTime(tripData, const [
      'estimatedDeliveryDate',
      'estimated_delivery_date',
    ]),
    estimatedDeliveryDays: _tripInt(tripData, const [
      'estimatedDeliveryDays',
      'estimated_delivery_days',
    ]),
    slaOverageHours:
        _tripDouble(tripData, const ['slaOverageHours', 'sla_overage_hours']) ??
        0,
    slaOverageCharge:
        _tripDouble(tripData, const [
          'slaOverageCharge',
          'sla_overage_charge',
        ]) ??
        0,
    timeline: _driverTimelineFromStatus(
      status.isEmpty ? driver.tripStatus : status,
      driver,
      l10n,
    ),
    bookingId: tripId,
    bookingStatus: status,
    assignedDriverName: driver.name,
    assignedTruckName: driver.assignedVehicle,
    stops: tripRouteStopsFromSource(tripData),
  );
}

Map<String, dynamic> _tripMapOf(Object? value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return <String, dynamic>{};
}

String _formatTripHours(double value) {
  return '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}h';
}

List<Map<String, dynamic>> _tripListOfMaps(Object? value) {
  final items = <Map<String, dynamic>>[];
  if (value is List) {
    for (final item in value) {
      final map = _tripMapOf(item);
      if (map.isNotEmpty) {
        items.add(map);
      }
    }
  } else if (value is Map<String, dynamic>) {
    final data = value['data'];
    if (data is List) {
      for (final item in data) {
        final map = _tripMapOf(item);
        if (map.isNotEmpty) {
          items.add(map);
        }
      }
    } else {
      final map = _tripMapOf(value);
      if (map.isNotEmpty) {
        items.add(map);
      }
    }
  }
  return items;
}

String _tripString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key]?.toString().trim();
    if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
      return value;
    }
  }
  return '';
}

double? _tripDouble(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) continue;
    final parsed = double.tryParse(value.toString());
    if (parsed != null) return parsed;
  }
  return null;
}

int? _tripInt(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value == null) continue;
    if (value is int) return value;
    if (value is num) return value.round();
    final parsed = int.tryParse(value.toString().trim());
    if (parsed != null) return parsed;
  }
  return null;
}

bool _tripBool(Map<String, dynamic> json, List<String> keys) {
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

DateTime? _tripDateTime(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is DateTime) return value.toLocal();
    final text = value?.toString().trim();
    if (text == null || text.isEmpty || text.toLowerCase() == 'null') {
      continue;
    }
    final parsed = DateTime.tryParse(text);
    if (parsed != null) return parsed.toLocal();
  }
  return null;
}
