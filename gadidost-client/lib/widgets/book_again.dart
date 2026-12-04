import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gadidost_core/features/booking/data/client_booking_models.dart';
import 'package:gadidost_core/features/booking/widgets/client_flow_widgets.dart';
import 'package:gadidost_core/providers/app_providers.dart';
import 'package:gadidost_core/providers/google_places_provider.dart';

/// Whether a booking can be re-booked: it needs both addresses.
bool canBookAgain(ClientBooking booking) =>
    booking.pickupLocation.trim().isNotEmpty &&
    booking.dropoffLocation.trim().isNotEmpty;

/// Re-opens the booking flow with a past booking's pickup and drop already
/// filled in, skipping the location step. Used by Home ("Previous trips")
/// and Activity ("Book again"). Callers apply the KYC lock themselves.
Future<void> bookAgain(
  BuildContext context,
  WidgetRef ref,
  ClientBooking booking,
) async {
  if (!canBookAgain(booking)) return;
  final pickup = booking.pickupLocation.trim();
  final drop = booking.dropoffLocation.trim();

  HapticFeedback.lightImpact();
  final bottomNav = ref.read(bottomNavVisibleProvider.notifier);
  bottomNav.state = false;
  try {
    final tripType = _tripTypeFor(booking);
    var coordinates = _BookingCoordinates.fromBooking(booking);
    // Most booking responses include the saved coordinates. For older
    // responses that only contain addresses, resolve them before skipping
    // the location screen so the remaining booking flow stays unchanged.
    if (!coordinates.isComplete) {
      try {
        final places = ref.read(googlePlacesServiceProvider);
        final locations = await Future.wait([
          places.geocodeAddress(address: pickup),
          places.geocodeAddress(address: drop),
        ]);
        coordinates = coordinates.withMissing(
          pickupLat: locations[0].latitude,
          pickupLng: locations[0].longitude,
          dropLat: locations[1].latitude,
          dropLng: locations[1].longitude,
        );
      } catch (_) {
        // The original addresses are retained; the flow can still let the
        // user amend the route from its back navigation if needed.
      }
    }
    if (!context.mounted) return;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => BookingLocationScreen(
          tripType: tripType,
          initialVehicleIndex: 0,
          skipLocationStep: true,
          initialBookingData: BookingData(
            from: pickup,
            to: drop,
            tripType: tripType,
            pickupLat: coordinates.pickupLat,
            pickupLng: coordinates.pickupLng,
            dropLat: coordinates.dropLat,
            dropLng: coordinates.dropLng,
            scheduledDate: DateTime.now().add(const Duration(hours: 3)),
            searchMode: BookingSearchMode.truck,
          ),
        ),
      ),
    );
  } finally {
    bottomNav.state = true;
  }
}

class _BookingCoordinates {
  const _BookingCoordinates({
    this.pickupLat,
    this.pickupLng,
    this.dropLat,
    this.dropLng,
  });

  factory _BookingCoordinates.fromBooking(ClientBooking booking) {
    final raw = booking.raw;
    final pickup = _nestedMap(raw, const ['pickup', 'origin', 'source']);
    final drop = _nestedMap(raw, const [
      'drop',
      'dropoff',
      'destination',
      'target',
    ]);
    return _BookingCoordinates(
      pickupLat:
          _coordinate(raw, const ['pickup_lat', 'pickupLat']) ??
          _coordinate(pickup, const ['lat', 'latitude']),
      pickupLng:
          _coordinate(raw, const ['pickup_lng', 'pickupLng']) ??
          _coordinate(pickup, const ['lng', 'longitude', 'lon']),
      dropLat:
          _coordinate(raw, const ['drop_lat', 'dropLat', 'dropoff_lat']) ??
          _coordinate(drop, const ['lat', 'latitude']),
      dropLng:
          _coordinate(raw, const ['drop_lng', 'dropLng', 'dropoff_lng']) ??
          _coordinate(drop, const ['lng', 'longitude', 'lon']),
    );
  }

  final double? pickupLat;
  final double? pickupLng;
  final double? dropLat;
  final double? dropLng;

  bool get isComplete =>
      pickupLat != null &&
      pickupLng != null &&
      dropLat != null &&
      dropLng != null;

  _BookingCoordinates withMissing({
    double? pickupLat,
    double? pickupLng,
    double? dropLat,
    double? dropLng,
  }) {
    return _BookingCoordinates(
      pickupLat: this.pickupLat ?? pickupLat,
      pickupLng: this.pickupLng ?? pickupLng,
      dropLat: this.dropLat ?? dropLat,
      dropLng: this.dropLng ?? dropLng,
    );
  }
}

Map<String, dynamic> _nestedMap(
  Map<String, dynamic> source,
  List<String> keys,
) {
  for (final key in keys) {
    final value = source[key];
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return value.cast<String, dynamic>();
  }
  return const {};
}

double? _coordinate(Map<String, dynamic> source, List<String> keys) {
  for (final key in keys) {
    final value = source[key];
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed != null) return parsed;
  }
  return null;
}

TripType _tripTypeFor(ClientBooking booking) {
  final raw = booking.raw;
  final value =
      [
            raw['transport_type'],
            raw['transportType'],
            raw['trip_type'],
            raw['tripType'],
          ]
          .map((value) => value?.toString().trim().toLowerCase() ?? '')
          .firstWhere((value) => value.isNotEmpty, orElse: () => '');
  return value.contains('intra') ? TripType.intraCity : TripType.interCity;
}
