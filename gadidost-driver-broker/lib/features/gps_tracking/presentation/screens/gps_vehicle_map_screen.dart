import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gadidost_core/theme/app_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:gadidost_core/network/api_client.dart';
import 'package:gadidost_core/widgets/truck_marker_icon.dart';
import 'package:gadidost_core/l10n/app_localizations.dart';
import 'package:gadidost_core/features/auth/presentation/controllers/auth_controller.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/data/gps_tracking_models.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/data/gps_tracking_repository.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/widgets/gps_map_bottom_nav_bar.dart';
import 'package:gadidost_driver_broker/features/gps_tracking/presentation/widgets/gps_sidebar_drawer.dart';
import 'package:gadidost_core/utils/user_facing_error.dart';

class GpsVehicleMapScreen extends ConsumerStatefulWidget {
  const GpsVehicleMapScreen({super.key, required this.vehicleId});

  final String vehicleId;

  @override
  ConsumerState<GpsVehicleMapScreen> createState() =>
      _GpsVehicleMapScreenState();
}

class _GpsVehicleMapScreenState extends ConsumerState<GpsVehicleMapScreen> {
  Timer? _pollingTimer;
  GoogleMapController? _mapController;
  BitmapDescriptor? _truckIcon;
  GpsTrackerDevice? _vehicle;
  bool _loading = true;
  String _error = '';

  LatLngBounds? get _bounds {
    final vehicle = _vehicle;
    if (vehicle == null) {
      return null;
    }
    return LatLngBounds(
      southwest: LatLng(vehicle.latitude!, vehicle.longitude!),
      northeast: LatLng(vehicle.latitude!, vehicle.longitude!),
    );
  }

  Future<void> _fitCamera() async {
    final controller = _mapController;
    final bounds = _bounds;
    if (controller == null || bounds == null) {
      return;
    }

    try {
      await controller.animateCamera(CameraUpdate.newLatLngBounds(bounds, 80));
    } catch (_) {
      // The first bounds fit can fail if the map is still laying out.
    }
  }

  Future<void> _loadTruckIcon() async {
    try {
      final icon = await loadTruckMarkerIcon();
      if (!mounted) {
        return;
      }
      setState(() {
        _truckIcon = icon;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _truckIcon = BitmapDescriptor.defaultMarkerWithHue(
          BitmapDescriptor.hueAzure,
        );
      });
    }
  }

  Future<void> _loadVehicle({bool silent = false}) async {
    final session = ref.read(authSessionProvider).valueOrNull;
    if (session == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _vehicle = null;
        _loading = false;
        _error = AppLocalizations.of(context)!.gpsSignInForVehicle;
      });
      return;
    }

    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = '';
      });
    }

    try {
      final vehicle = await ref
          .read(gpsTrackingRepositoryProvider)
          .fetchDeviceByImei(
            accessToken: session.tokens.accessToken,
            imei: widget.vehicleId,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _vehicle = vehicle;
        _loading = false;
        _error = vehicle == null
            ? AppLocalizations.of(context)!.gpsVehicleNotFound
            : '';
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _vehicle = null;
        _loading = false;
        _error = userFacingError(error);
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _vehicle = null;
        _loading = false;
        _error = userFacingError(error);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _loadTruckIcon();
    _loadVehicle();
    _pollingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _loadVehicle(silent: true);
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final vehicle = _vehicle;

    if (_loading) {
      return Scaffold(
        backgroundColor: const Color(0xFFF7F9FD),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (vehicle == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF7F9FD),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.gpsVehicleNotFound),
              if (_error.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFB3261E),
                    fontSize: 12.5,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => context.go('/gps/maps'),
                child: Text(l10n.gpsBackToFleet),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FD),
      drawer: const GpsSidebarDrawer(currentRoute: '/gps/maps'),
      body: Stack(
        children: [
          const _Backdrop(),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(
                    children: [
                      _HeaderButton(
                        icon: AppIcons.arrow_back_rounded,
                        onTap: () => context.go('/gps/vehicles'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              onTap: () => context.go('/gps/maps'),
                              child: Text(
                                l10n.gpsFleet,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w900,
                                      color: const Color(0xFF0F1F44),
                                      letterSpacing: -0.7,
                                    ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.gpsVehicleLiveMap,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: const Color(0xFF63708A),
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      TextButton.icon(
                        onPressed: () => context.go('/gps/maps'),
                        icon: const Icon(AppIcons.grid_view_rounded, size: 18),
                        label: Text(l10n.gpsAllFleet),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF2D6EF2),
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _VehicleSummaryCard(vehicle: vehicle),
                ),
                if (vehicle.source == 'cached')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF4DA),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFF3D38C)),
                      ),
                      child: Text(
                        l10n.gpsVehicleCachedBanner(
                          vehicle.lastSeenAt != null
                              ? l10n.gpsTimeSuffixFrom(vehicle.timeAgoLabel)
                              : '',
                        ),
                        style: const TextStyle(
                          color: Color(0xFF9A6B00),
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: GoogleMap(
                        initialCameraPosition: CameraPosition(
                          target: LatLng(vehicle.latitude!, vehicle.longitude!),
                          zoom: 13,
                        ),
                        myLocationButtonEnabled: false,
                        zoomControlsEnabled: false,
                        mapToolbarEnabled: false,
                        markers: {
                          Marker(
                            markerId: MarkerId(vehicle.deviceImei),
                            position: LatLng(
                              vehicle.latitude!,
                              vehicle.longitude!,
                            ),
                            infoWindow: InfoWindow(
                              title: vehicle.displayName,
                              snippet: vehicle.locationLabelWith(AppLocalizations.of(context)!),
                            ),
                            icon:
                                _truckIcon ??
                                BitmapDescriptor.defaultMarkerWithHue(
                                  BitmapDescriptor.hueAzure,
                                ),
                            anchor: const Offset(0.5, 0.5),
                          ),
                        },
                        onMapCreated: (controller) {
                          _mapController = controller;
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => _fitCamera(),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: const GpsMapBottomNavBar(
        currentRoute: '/gps/maps/detail',
      ),
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFDFEFF), Color(0xFFF4F7FC)],
        ),
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF101828).withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Icon(icon, size: 25, color: const Color(0xFF182B4E)),
        ),
      ),
    );
  }
}

class _VehicleSummaryCard extends StatelessWidget {
  const _VehicleSummaryCard({required this.vehicle});

  final GpsTrackerDevice vehicle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF101828).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: vehicle.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(vehicle.icon, color: vehicle.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vehicle.plate,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF10213F),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${vehicle.driver} · ${vehicle.model}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 11.5,
                    color: const Color(0xFF63708A),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: vehicle.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              vehicle.statusDisplayLabel(AppLocalizations.of(context)!),
              style: TextStyle(
                color: vehicle.color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
