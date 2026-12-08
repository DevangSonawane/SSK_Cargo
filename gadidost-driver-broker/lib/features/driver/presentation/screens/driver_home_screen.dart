import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/providers/driver_tracking_state_provider.dart';
import 'package:gadidost_core/theme/app_tokens.dart';
import 'package:gadidost_core/widgets/empty_state_view.dart';
import 'package:gadidost_core/theme/app_type.dart';
import 'package:gadidost_driver_broker/core/widgets/kyc_gate_dialog.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_driver_broker/features/driver/data/driver_dashboard_models.dart';
import 'package:gadidost_driver_broker/features/driver/data/driver_trip_handoff_utils.dart';
import 'package:gadidost_core/features/requests/driver_request_models.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/widgets/driver_currency.dart';
import 'package:gadidost_driver_broker/features/driver/presentation/widgets/slide_to_action.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class DriverHomeScreen extends ConsumerStatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  ConsumerState<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends ConsumerState<DriverHomeScreen> {
  bool _launchingActiveTrip = false;
  bool _togglingTruckMode = false;
  bool? _optimisticPartTruckMode;
  int _truckModeSeq = 0;
  bool _togglingAcceptingLoads = false;
  bool? _optimisticAcceptingLoads;
  int _acceptingLoadsSeq = 0;
  bool _reconcilingActiveTrip = false;
  String _reconcilingTripId = '';
  final Set<String> _answeringRequestIds = <String>{};
  final Set<String> _autoNavigatedAcceptedIds = <String>{};
  Timer? _activeTripReconcileTimer;
  late final WidgetsBindingObserver _lifecycleObserver;

  @override
  void initState() {
    super.initState();
    _lifecycleObserver = _HomeLifecycleObserver(
      onResume: () {
        if (!mounted) return;
        ref.invalidate(driverRequestFeedProvider);
        _reconcileActiveTripLock();
      },
    );
    WidgetsBinding.instance.addObserver(_lifecycleObserver);
  }

  @override
  void dispose() {
    _activeTripReconcileTimer?.cancel();
    WidgetsBinding.instance.removeObserver(_lifecycleObserver);
    super.dispose();
  }

  void _clearActiveTripLock() {
    ref.read(driverActiveTripIdProvider.notifier).state = null;
    ref.read(driverTripSessionProvider.notifier).state = null;
    ref.invalidate(driverDashboardProvider);
  }

  bool _isInactiveTripStatus(String status) {
    final normalized = status.trim().toLowerCase();
    return normalized == 'completed' ||
        normalized == 'delivered' ||
        normalized == 'cancelled' ||
        normalized == 'canceled' ||
        normalized == 'rejected' ||
        normalized == 'declined' ||
        normalized == 'expired';
  }

  String _readStatus(Map<String, dynamic> json) {
    for (final key in const [
      'status',
      'rawStatus',
      'bookingStatus',
      'booking_status',
    ]) {
      final value = json[key]?.toString().trim();
      if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
        return value;
      }
    }
    return '';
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

  Future<void> _setTruckMode(
    Map<String, dynamic>? truck, {
    required bool partTruckMode,
  }) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || truck == null) return;
    final serverMode = _readTruckBool(truck, const [
      'partTruckMode',
      'part_truck_mode',
    ]);
    final effective = _optimisticPartTruckMode ?? serverMode;
    if (effective == partTruckMode) return;
    final serverAccepting = _readTruckBool(truck, const [
      'acceptingLoads',
      'accepting_loads',
    ]);
    // Instant UI: flip selection immediately, sync in background.
    final seq = ++_truckModeSeq;
    setState(() {
      _optimisticPartTruckMode = partTruckMode;
      _togglingTruckMode = true;
      // Switching to Part mode must resume part matching — otherwise the
      // driver sits in Part + online with zero part requests and no way to
      // tell why (stale accepting_loads=false).
      if (partTruckMode && !serverAccepting) {
        _optimisticAcceptingLoads = true;
      }
    });
    try {
      await ref
          .read(apiClientProvider)
          .updateDriverTruckMode(
            accessToken: session.tokens.accessToken,
            partTruckMode: partTruckMode,
          );
      if (seq != _truckModeSeq) return; // superseded by a newer tap
      // Best-effort: re-enable part matching when entering Part mode.
      if (partTruckMode && !serverAccepting) {
        try {
          await ref
              .read(apiClientProvider)
              .updateDriverAcceptingLoads(
                accessToken: session.tokens.accessToken,
                acceptingLoads: true,
              );
        } catch (_) {
          // Non-fatal — clear the optimistic flip so the button shows the
          // real paused state and the driver can retry.
          if (mounted && seq == _truckModeSeq) {
            setState(() => _optimisticAcceptingLoads = null);
          }
        }
      }
      ref.invalidate(driverDashboardProvider);
    } on ApiException catch (error) {
      if (seq != _truckModeSeq) return;
      if (mounted) {
        setState(() {
          _optimisticPartTruckMode = serverMode;
          _optimisticAcceptingLoads = null;
        });
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userFacingError(error))));
      }
    } finally {
      if (mounted && seq == _truckModeSeq) {
        setState(() => _togglingTruckMode = false);
      }
    }
  }

  Future<void> _toggleAcceptingLoads(Map<String, dynamic>? truck) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || truck == null) return;
    final serverCurrent = _readTruckBool(truck, const [
      'acceptingLoads',
      'accepting_loads',
    ]);
    final desired = !(_optimisticAcceptingLoads ?? serverCurrent);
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
      if (seq != _acceptingLoadsSeq) return;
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

  void _syncActiveTripReconciliation(String activeTripId) {
    final normalizedTripId = activeTripId.trim();
    if (normalizedTripId.isEmpty) {
      _activeTripReconcileTimer?.cancel();
      _activeTripReconcileTimer = null;
      _reconcilingTripId = '';
      return;
    }

    if (_reconcilingTripId == normalizedTripId &&
        _activeTripReconcileTimer != null) {
      return;
    }

    _activeTripReconcileTimer?.cancel();
    _reconcilingTripId = normalizedTripId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reconcilingTripId == normalizedTripId) {
        unawaited(_reconcileActiveTripLock());
      }
    });
    _activeTripReconcileTimer = Timer.periodic(const Duration(seconds: 12), (
      _,
    ) {
      unawaited(_reconcileActiveTripLock());
    });
  }

  /// Mirrors the online toggle to the backend. Best-effort by design: the
  /// UI already flipped, a 409 just means a trip locked the status.
  Future<void> _syncOnlineStatus(bool online) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) return;
    try {
      await ref
          .read(apiClientProvider)
          .updateDriverStatus(
            accessToken: session.tokens.accessToken,
            status: online ? 'available' : 'offline',
          );
    } catch (_) {
      // Local toggle stands; the next location ping / toggle retry resyncs.
    }
  }

  Future<void> _reconcileActiveTripLock() async {
    if (_reconcilingActiveTrip || !mounted) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    final localTripId =
        (ref.read(driverTripSessionProvider)?.tripId ??
                ref.read(driverActiveTripIdProvider) ??
                '')
            .trim();
    if (session == null || localTripId.isEmpty) {
      return;
    }

    _reconcilingActiveTrip = true;
    try {
      final response = await ref
          .read(apiClientProvider)
          .getActiveTrip(accessToken: session.tokens.accessToken);
      final trip = extractTripFromResponse(response);
      if (!mounted || localTripId != _reconcilingTripId) {
        return;
      }

      if (trip == null) {
        _clearActiveTripLock();
        return;
      }

      final tripStatus = _readStatus(trip);
      if (_isInactiveTripStatus(tripStatus)) {
        _clearActiveTripLock();
        return;
      }

      final serverTripId = extractTripId(trip);
      if (serverTripId.isNotEmpty && serverTripId != localTripId) {
        ref.read(driverActiveTripIdProvider.notifier).state = serverTripId;
        final currentSession = ref.read(driverTripSessionProvider);
        ref
            .read(driverTripSessionProvider.notifier)
            .state = (currentSession ?? DriverTripSession(tripId: serverTripId))
            .copyWith(tripId: serverTripId, status: tripStatus);
      }
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      if (error.statusCode == 404) {
        _clearActiveTripLock();
      }
    } finally {
      _reconcilingActiveTrip = false;
    }
  }

  Future<void> _answerBrokerAssignedRequest(
    DriverRequestItem request, {
    required bool accept,
  }) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || _answeringRequestIds.contains(request.id)) {
      return;
    }
    if (accept &&
        !await ensureKycVerifiedForAccept(
          context: context,
          ref: ref,
          role: 'driver',
        )) {
      return;
    }

    setState(() => _answeringRequestIds.add(request.id));
    try {
      final api = ref.read(apiClientProvider);
      if (accept) {
        await api.acceptDriverRequestAsDriver(
          accessToken: session.tokens.accessToken,
          id: request.id,
        );
      } else {
        await api.rejectDriverRequestAsDriver(
          accessToken: session.tokens.accessToken,
          id: request.id,
        );
      }
      ref.read(driverRequestFeedProvider.notifier).refresh();
      ref.invalidate(driverDashboardProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            accept
                ? AppLocalizations.of(context)!.driverHomeTripAccepted
                : AppLocalizations.of(context)!.driverHomeTripDeclined,
          ),
          backgroundColor: accept ? AppColors.brand : AppColors.dangerIcon,
        ),
      );
      if (accept) {
        _autoNavigatedAcceptedIds.add(request.id);
        unawaited(_goToActiveTrip());
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _answeringRequestIds.remove(request.id));
      }
    }
  }

  DriverRequestItem? _acceptedRequestForUser(
    List<DriverRequestItem>? requests,
    String userId,
  ) {
    if (requests == null || userId.isEmpty) {
      return null;
    }

    for (final request in requests) {
      if (request.driverId == userId &&
          request.status.trim().toLowerCase() == 'accepted') {
        return request;
      }
    }
    return null;
  }

  Future<void> _goToActiveTrip() async {
    if (_launchingActiveTrip) {
      return;
    }

    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null || !mounted) {
      return;
    }

    _launchingActiveTrip = true;
    try {
      final response = await ref
          .read(apiClientProvider)
          .getActiveTrip(accessToken: session.tokens.accessToken);
      final trip = extractTripFromResponse(response);
      final tripId = trip == null ? '' : extractTripId(trip);

      if (!mounted) {
        return;
      }

      if (trip == null ||
          tripId.isEmpty ||
          _isInactiveTripStatus(_readStatus(trip))) {
        _clearActiveTripLock();
        return;
      }

      ref.read(driverActiveTripIdProvider.notifier).state = tripId;
      ref.read(driverTripSessionProvider.notifier).state = DriverTripSession(
        tripId: tripId,
        status: _readStatus(trip),
      );
      context.go('/driver/delivery-details/$tripId');
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(error)),
          backgroundColor: AppColors.dangerIcon,
        ),
      );
    } finally {
      _launchingActiveTrip = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = ref.watch(driverOnlineProvider);
    final session = ref.watch(authSessionProvider).valueOrNull;
    final tripSession = ref.watch(driverTripSessionProvider);
    final activeTripId =
        (tripSession?.tripId ?? ref.watch(driverActiveTripIdProvider) ?? '')
            .trim();
    final hasActiveTrip = activeTripId.isNotEmpty;
    final requestsAsync = ref.watch(driverRequestFeedProvider);
    final dashboard = ref.watch(driverDashboardProvider).valueOrNull;
    final assignedTruck = dashboard?.assignedTruck;
    final serverPartTruckMode = _readTruckBool(assignedTruck, const [
      'partTruckMode',
      'part_truck_mode',
    ]);
    // Drop stale optimistic value once the server confirms it.
    if (_optimisticPartTruckMode != null &&
        _optimisticPartTruckMode == serverPartTruckMode) {
      _optimisticPartTruckMode = null;
    }
    final partTruckMode = _optimisticPartTruckMode ?? serverPartTruckMode;
    final serverAcceptingLoads = _readTruckBool(assignedTruck, const [
      'acceptingLoads',
      'accepting_loads',
    ]);
    if (_optimisticAcceptingLoads != null &&
        _optimisticAcceptingLoads == serverAcceptingLoads) {
      _optimisticAcceptingLoads = null;
    }
    final acceptingLoads = _optimisticAcceptingLoads ?? serverAcceptingLoads;
    _syncActiveTripReconciliation(activeTripId);

    ref.listen(driverRequestFeedProvider, (previous, next) {
      if (!mounted || _launchingActiveTrip) {
        return;
      }
      // Wait till any in-progress accept/decline finishes — don't yank
      // the user mid-flow.
      if (_answeringRequestIds.isNotEmpty) {
        return;
      }

      final userId = ref.read(authSessionProvider).valueOrNull?.user.id ?? '';
      final previousAccepted = _acceptedRequestForUser(
        previous?.valueOrNull,
        userId,
      );
      final nextAccepted = _acceptedRequestForUser(next.valueOrNull, userId);

      if (nextAccepted == null || nextAccepted.driverId != userId) {
        return;
      }
      // Same accepted request as before (or already auto-opened, e.g.
      // provider refresh nulls `previous` during loading) — stay put,
      // never loop.
      if (nextAccepted.id == previousAccepted?.id ||
          _autoNavigatedAcceptedIds.contains(nextAccepted.id)) {
        return;
      }
      // User already left home to complete the flow (negotiation /
      // tracking / detail page) — let them stay there.
      try {
        final path = GoRouterState.of(context).uri.path;
        if (path.contains('delivery-details') ||
            path.contains('/driver/request') ||
            path.contains('complete/')) {
          _autoNavigatedAcceptedIds.add(nextAccepted.id);
          return;
        }
      } catch (_) {
        // Router not ready — fall through to navigate.
      }
      _autoNavigatedAcceptedIds.add(nextAccepted.id);
      unawaited(_goToActiveTrip());
    });

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        // Bottom clearance for the floating DriverBottomBar (extendBody shell).
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _OnlineStatusCard(
              isOnline: isOnline,
              label: isOnline ? l10n.driverHomeOnline : l10n.driverHomeOffline,
              message: isOnline ? null : l10n.goOnlineToReceiveRequests,
              toggle: Tooltip(
                message: hasActiveTrip && isOnline
                    ? l10n.driverHomeCantGoOffline
                    : isOnline
                    ? l10n.driverHomeToggleOffline
                    : l10n.driverHomeToggleOnline,
                child: Switch(
                  value: isOnline,
                  onChanged: (isOnline && hasActiveTrip)
                      ? null
                      : (value) {
                          if (!value && hasActiveTrip) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  l10n.driverHomeCannotGoOfflineSnack,
                                ),
                              ),
                            );
                            return;
                          }
                          ref.read(driverOnlineProvider.notifier).state = value;
                          // Best-effort: tell the server too, so brokers /
                          // clients stop seeing a stale `available` after
                          // the driver goes offline. Never blocks the UI.
                          unawaited(_syncOnlineStatus(value));
                        },
                  activeThumbColor: AppColors.brand,
                  activeTrackColor: AppColors.brand.withValues(alpha: 0.35),
                  inactiveThumbColor: AppColors.surface,
                  inactiveTrackColor: AppColors.dangerIcon.withValues(
                    alpha: 0.35,
                  ),
                ),
              ),
            ),
            if (hasActiveTrip) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.brandFill,
                  borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
                ),
                child: Text(
                  l10n.driverHomeActiveTripLocksOnline,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            if (assignedTruck != null) ...[
              const SizedBox(height: 10),
              _TruckModeCard(
                partTruckMode: partTruckMode,
                acceptingLoads: acceptingLoads,
                togglingMode: _togglingTruckMode,
                togglingLoads: _togglingAcceptingLoads,
                onSelectFullTruck: () =>
                    _setTruckMode(assignedTruck, partTruckMode: false),
                onSelectPartTruck: () =>
                    _setTruckMode(assignedTruck, partTruckMode: true),
                onToggleAcceptingLoads: () =>
                    _toggleAcceptingLoads(assignedTruck),
              ),
            ],
            const SizedBox(height: 10),
            _NearbyMechanicsQuickAction(
              onTap: () => context.push('/driver/mechanics'),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.deliveries,
                    style: AppType.screenTitle(context),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    ref.read(driverRequestFeedProvider.notifier).refresh();
                  },
                  icon: const Icon(AppIcons.refresh_rounded),
                  tooltip: l10n.refreshRequests,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!isOnline)
              _EmptyStateCard(
                icon: AppIcons.wifi_off_rounded,
                title: l10n.goOnlineToReceiveRequests,
                subtitle: l10n.negotiationCardsAppearWhenAvailable,
              )
            else if (session == null)
              _EmptyStateCard(
                icon: AppIcons.lock_outline_rounded,
                title: l10n.pleaseSignInAgain,
                subtitle: l10n.activeSessionNeededForRequests,
              )
            else ...[
              Text(
                'Respond within 2 minutes — after that your broker can act on your behalf.',
                style: AppType.body(context),
              ),
              const SizedBox(height: 12),
              requestsAsync.when(
                loading: () => _EmptyStateCard(
                  icon: AppIcons.hourglass_top_rounded,
                  title: l10n.loadingRequests,
                  subtitle: l10n.fetchingDriverRequests,
                ),
                error: (error, _) => _EmptyStateCard(
                  icon: AppIcons.error_outline_rounded,
                  title: l10n.couldNotLoadRequests,
                  subtitle: userFacingError(error),
                ),
                data: (requests) {
                  // Hide duplicates of the already-accepted active trip —
                  // accepting those always fails with "offer not valid".
                  final newRequests = requests.where((request) {
                    if (!request.isVisibleInNewTravel) return false;
                    if (hasActiveTrip &&
                        request.tripId.trim().isNotEmpty &&
                        request.tripId.trim() == activeTripId) {
                      return false;
                    }
                    return true;
                  }).toList();

                  if (newRequests.isEmpty) {
                    return _EmptyStateCard(
                      icon: AppIcons.inbox_rounded,
                      title: l10n.noNewDeliveries,
                      subtitle: l10n.newClientRequestsAppearHere,
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _DeliveryOrderCard(
                        request: newRequests.first,
                        busy: _answeringRequestIds.contains(
                          newRequests.first.id,
                        ),
                        onAcceptBrokerAssigned: () =>
                            _answerBrokerAssignedRequest(
                              newRequests.first,
                              accept: true,
                            ),
                        onDeclineBrokerAssigned: () =>
                            _answerBrokerAssignedRequest(
                              newRequests.first,
                              accept: false,
                            ),
                        onOpenNegotiation: () {
                          context.push(
                            '/driver/request',
                            extra: newRequests.first.raw,
                          );
                        },
                      ),
                      if (newRequests.length > 1) ...[
                        const SizedBox(height: 18),
                        Text(
                          l10n.driverHomeMoreRequests,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 12),
                        for (var i = 1; i < newRequests.length; i++) ...[
                          _DriverRequestCard(
                            request: newRequests[i],
                            busy: _answeringRequestIds.contains(
                              newRequests[i].id,
                            ),
                            onAcceptBrokerAssigned: () =>
                                _answerBrokerAssignedRequest(
                                  newRequests[i],
                                  accept: true,
                                ),
                            onDeclineBrokerAssigned: () =>
                                _answerBrokerAssignedRequest(
                                  newRequests[i],
                                  accept: false,
                                ),
                            onOpenNegotiation: (request) {
                              context.push(
                                '/driver/request',
                                extra: request.raw,
                              );
                            },
                          ),
                          if (i != newRequests.length - 1)
                            const SizedBox(height: 14),
                        ],
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Porter-style status card: dot + Online / Offline, a short hint, and the
/// switch on the right.
class _OnlineStatusCard extends StatelessWidget {
  const _OnlineStatusCard({
    required this.isOnline,
    required this.label,
    required this.message,
    required this.toggle,
  });

  final bool isOnline;
  final String label;
  final String? message;
  final Widget toggle;

  @override
  Widget build(BuildContext context) {
    final color = isOnline ? AppColors.brand : AppColors.dangerText;
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpace.card, 10, 6, 10),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        boxShadow: AppSpace.cardShadow,
      ),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.3), blurRadius: 6),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppType.title(context).copyWith(color: color),
                ),
                if (message != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    message!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body(context),
                  ),
                ],
              ],
            ),
          ),
          toggle,
        ],
      ),
    );
  }
}

class _HomeLifecycleObserver extends WidgetsBindingObserver {
  _HomeLifecycleObserver({required this.onResume});

  final VoidCallback onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      onResume();
    }
  }
}

class _TruckModeCard extends StatelessWidget {
  const _TruckModeCard({
    required this.partTruckMode,
    required this.acceptingLoads,
    required this.togglingMode,
    required this.togglingLoads,
    required this.onSelectFullTruck,
    required this.onSelectPartTruck,
    required this.onToggleAcceptingLoads,
  });

  final bool partTruckMode;
  final bool acceptingLoads;
  final bool togglingMode;
  final bool togglingLoads;
  final VoidCallback onSelectFullTruck;
  final VoidCallback onSelectPartTruck;
  final VoidCallback onToggleAcceptingLoads;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.fillSubtle,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              Expanded(
                child: _TruckModeOptionBox(
                  title: 'Full Truck',
                  subtitle: 'Full load',
                  icon: AppIcons.local_shipping_rounded,
                  selected: !partTruckMode,
                  busy: togglingMode && !partTruckMode,
                  onTap: onSelectFullTruck,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _TruckModeOptionBox(
                  title: 'Part Truck',
                  subtitle: 'Shared',
                  icon: AppIcons.package_plus_rounded,
                  selected: partTruckMode,
                  busy: togglingMode && partTruckMode,
                  onTap: onSelectPartTruck,
                ),
              ),
            ],
          ),
        ),
        // Mark-full control — only in Part Truck section.
        if (partTruckMode) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              // Never block on sync — optimistic state already flipped.
              onPressed: onToggleAcceptingLoads,
              icon: togglingLoads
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
                togglingLoads
                    ? 'Updating…'
                    : acceptingLoads
                    ? 'Mark Truck as Full'
                    : 'Truck Full — Tap to Accept More',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: acceptingLoads
                    ? AppColors.textPrimary
                    : Colors.white,
                backgroundColor: acceptingLoads
                    ? AppColors.surface
                    : AppColors.dangerIcon,
                side: BorderSide(
                  color: acceptingLoads
                      ? AppColors.divider
                      : AppColors.dangerIcon,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TruckModeOptionBox extends StatelessWidget {
  const _TruckModeOptionBox({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.busy,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      // Never block taps while syncing — optimistic state already flipped,
      // so rapid Full <-> Part switching stays instant.
      onTap: selected ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
            Icon(
              icon,
              size: 17,
              color: selected ? AppColors.brand : AppColors.textTertiary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: selected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      height: 1.15,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                      fontWeight: FontWeight.w600,
                      fontSize: 10.5,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            if (busy)
              const SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (selected)
              const Icon(
                AppIcons.check_circle_rounded,
                size: 15,
                color: AppColors.brand,
              ),
          ],
        ),
      ),
    );
  }
}

/// Home quick action → `/driver/mechanics` (nearby repair workshops).
class _NearbyMechanicsQuickAction extends StatelessWidget {
  const _NearbyMechanicsQuickAction({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpace.buttonRadius),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.warningFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  AppIcons.build_rounded,
                  size: 18,
                  color: AppColors.warningText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nearby Mechanics', style: AppType.title(context)),
                    Text(
                      'Find a repair workshop near you',
                      style: AppType.body(context).copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(
                AppIcons.arrow_forward_ios_rounded,
                size: 16,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppSpace.cardRadius),
        boxShadow: AppSpace.cardShadow,
      ),
      child: EmptyStateView(icon: icon, title: title, message: subtitle),
    );
  }
}

class _DeliveryOrderCard extends StatelessWidget {
  const _DeliveryOrderCard({
    required this.request,
    required this.busy,
    required this.onOpenNegotiation,
    required this.onAcceptBrokerAssigned,
    required this.onDeclineBrokerAssigned,
  });

  final DriverRequestItem request;
  final bool busy;
  final VoidCallback onOpenNegotiation;
  final VoidCallback onAcceptBrokerAssigned;
  final VoidCallback onDeclineBrokerAssigned;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final amount = request.amount > 0 ? request.amount : 0.0;
    final brokerAssigned = request.noNegotiation;
    final canOpen = request.canNegotiate || brokerAssigned;
    final statusLabel = _driverRequestStatusLabel(l10n, request);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppSpace.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.driverHomeDeliveryId,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      request.displayRef,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (request.isPartLoad) ...[
                      const SizedBox(height: 6),
                      const _DriverPartLoadBadge(),
                    ],
                  ],
                ),
              ),
              Text(
                formatDriverCurrency(amount),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, thickness: 1, color: AppColors.divider),
          const SizedBox(height: 14),
          Column(
            children: [
              _RoutePointCard(
                label: AppLocalizations.of(context)!.pickup,
                value: request.pickup,
                accentColor: AppColors.brand,
              ),
              const SizedBox(height: 10),
              _RoutePointCard(
                label: AppLocalizations.of(context)!.drop,
                value: request.drop,
                accentColor: AppColors.dangerIcon,
              ),
            ],
          ),
          if (request.driverTimedOut) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.warningBorder),
              ),
              child: Text(
                AppLocalizations.of(context)!.requestTimedOutBrokerHandoff,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.warningText,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
          ],
          if (brokerAssigned) ...[
            const SizedBox(height: 12),
            _BrokerAssignedNotice(adminAssigned: request.isAdminAssigned),
          ],
          if (request.isPartLoad) ...[
            const SizedBox(height: 12),
            _DriverPartLoadNotice(request: request),
          ],
          const SizedBox(height: 14),
          if (brokerAssigned)
            _BrokerAssignedActions(
              busy: busy,
              onAccept: onAcceptBrokerAssigned,
              onDecline: onDeclineBrokerAssigned,
            )
          else if (canOpen)
            SlideToAction(
              label: AppLocalizations.of(context)!.swipeToAccept,
              onCompleted: onOpenNegotiation,
            )
          else
            Text(
              statusLabel,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

String _driverRequestStatusLabel(
  AppLocalizations l10n,
  DriverRequestItem request,
) {
  final status = request.status.trim().toLowerCase();
  final pendingBy = request.pendingConfirmationBy.trim().toLowerCase();
  if (request.driverTimedOut) {
    return l10n.driverHomeBrokerHandoffActive;
  }
  if (status == 'countered') {
    if (request.canNegotiate) {
      return l10n.driverHomeClientCountered;
    }
    return l10n.driverHomeWaitingForClientResponse;
  }
  if (status == 'awaiting_confirmation') {
    if (pendingBy == 'client') {
      return l10n.driverHomeClientAccepted;
    }
    return l10n.driverHomeWaitingForClientConfirmation;
  }
  return l10n.driverHomeNegotiationUnavailable;
}

class _DriverRequestCard extends StatefulWidget {
  const _DriverRequestCard({
    required this.request,
    required this.busy,
    required this.onOpenNegotiation,
    required this.onAcceptBrokerAssigned,
    required this.onDeclineBrokerAssigned,
  });

  final DriverRequestItem request;
  final bool busy;
  final ValueChanged<DriverRequestItem> onOpenNegotiation;
  final VoidCallback onAcceptBrokerAssigned;
  final VoidCallback onDeclineBrokerAssigned;

  @override
  State<_DriverRequestCard> createState() => _DriverRequestCardState();
}

class _DriverRequestCardState extends State<_DriverRequestCard> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final request = widget.request;
    final amount = request.amount > 0 ? request.amount : 0.0;
    final brokerAssigned = request.noNegotiation;
    final canOpen = request.canNegotiate || brokerAssigned;
    final statusLabel = _driverRequestStatusLabel(l10n, request);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppSpace.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.displayRef,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (request.isPartLoad) ...[
                      const SizedBox(height: 6),
                      const _DriverPartLoadBadge(),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      request.clientName.isNotEmpty
                          ? request.clientName
                          : l10n.driverHomeClientRequest,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.brandTint,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  formatDriverCurrency(amount),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.brand,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Column(
            children: [
              _RoutePointCard(
                label: AppLocalizations.of(context)!.pickup,
                value: request.pickup,
                accentColor: AppColors.brand,
              ),
              const SizedBox(height: 10),
              _RoutePointCard(
                label: AppLocalizations.of(context)!.drop,
                value: request.drop,
                accentColor: AppColors.dangerIcon,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            [
              if (request.truckType.isNotEmpty) request.truckType,
              if (request.weight.isNotEmpty) request.weight,
              if (request.truckReg.isNotEmpty) request.truckReg,
            ].join(' • '),
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
          if (request.driverTimedOut) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.warningBorder),
              ),
              child: Text(
                AppLocalizations.of(context)!.requestTimedOutBrokerHandoff,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.warningText,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
          ],
          if (brokerAssigned) ...[
            const SizedBox(height: 12),
            _BrokerAssignedNotice(adminAssigned: request.isAdminAssigned),
          ],
          if (request.isPartLoad) ...[
            const SizedBox(height: 12),
            _DriverPartLoadNotice(request: request),
          ],
          const SizedBox(height: 14),
          if (brokerAssigned) ...[
            _BrokerAssignedActions(
              busy: widget.busy,
              onAccept: widget.onAcceptBrokerAssigned,
              onDecline: widget.onDeclineBrokerAssigned,
            ),
          ] else if (canOpen) ...[
            SlideToAction(
              label: AppLocalizations.of(context)!.swipeToAccept,
              onCompleted: () => widget.onOpenNegotiation(request),
            ),
          ] else ...[
            Text(
              statusLabel,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BrokerAssignedActions extends StatelessWidget {
  const _BrokerAssignedActions({
    required this.busy,
    required this.onAccept,
    required this.onDecline,
  });

  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.alreadyAgreedWithBroker,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textTertiary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : onDecline,
                icon: const Icon(AppIcons.close_rounded, size: 17),
                label: Text(l10n.decline),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.dangerText,
                  side: const BorderSide(color: AppColors.dangerBorder),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: busy ? null : onAccept,
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(AppIcons.check_rounded, size: 17),
                label: Text(busy ? l10n.saving : l10n.accept),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.brand,
                  foregroundColor: AppColors.textOnBrand,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DriverPartLoadBadge extends StatelessWidget {
  const _DriverPartLoadBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.brandTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Part Truck',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AppColors.brand,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _DriverPartLoadNotice extends StatelessWidget {
  const _DriverPartLoadNotice({required this.request});

  final DriverRequestItem request;

  String _tons(double value) =>
      '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}t';

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (request.weight.isNotEmpty) 'Load ${request.weight}',
      if (request.truckCapacityTons != null)
        'Capacity ${_tons(request.truckCapacityTons!)}',
      if (request.truckSpareTons != null)
        'Spare ${_tons(request.truckSpareTons!)}',
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.brandFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.brandBorder),
      ),
      child: Text(
        [
          'Second load request for your truck.',
          if (parts.isNotEmpty) parts.join(' • '),
        ].join(' '),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w700,
          height: 1.35,
        ),
      ),
    );
  }
}

class _BrokerAssignedNotice extends StatelessWidget {
  const _BrokerAssignedNotice({this.adminAssigned = false});

  final bool adminAssigned;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.brandTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.brandBorder),
      ),
      child: Row(
        children: [
          const Icon(
            AppIcons.handshake_rounded,
            size: 18,
            color: AppColors.brand,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              adminAssigned
                  ? AppLocalizations.of(context)!.driverHomeAdminAssignedNotice
                  : AppLocalizations.of(
                      context,
                    )!.driverHomeBrokerAssignedNotice,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.brand,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePointCard extends StatelessWidget {
  const _RoutePointCard({
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final hasValue = value.trim().isNotEmpty;
    final parts = _splitLocationText(value);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: AppSpace.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            hasValue
                ? parts.title
                : AppLocalizations.of(
                    context,
                  )!.driverHomeLocationFallback(label),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          if (hasValue && parts.subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              parts.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LocationTextParts {
  const _LocationTextParts({required this.title, required this.subtitle});

  final String title;
  final String subtitle;
}

_LocationTextParts _splitLocationText(String value) {
  final raw = value.trim();
  if (raw.isEmpty) {
    return const _LocationTextParts(title: '', subtitle: '');
  }

  final separators = ['\n', ' - ', ' | ', ', '];
  for (final separator in separators) {
    final index = raw.indexOf(separator);
    if (index > 0) {
      final title = raw.substring(0, index).trim();
      final subtitle = raw.substring(index + separator.length).trim();
      if (title.isNotEmpty) {
        return _LocationTextParts(title: title, subtitle: subtitle);
      }
    }
  }

  return _LocationTextParts(title: raw, subtitle: '');
}
