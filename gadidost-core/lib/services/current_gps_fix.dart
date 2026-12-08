import 'package:geolocator/geolocator.dart';

/// A one-off GPS fix for screens that need "where am I right now"
/// (e.g. nearby mechanic search). Unlike `userLocationProvider`, failures
/// surface as a [CurrentGpsFixException] with a message the UI can show.
class CurrentGpsFix {
  const CurrentGpsFix({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

class CurrentGpsFixException implements Exception {
  const CurrentGpsFixException(this.message);

  final String message;

  @override
  String toString() => message;
}

Future<CurrentGpsFix> getCurrentGpsFix({
  Duration timeout = const Duration(seconds: 15),
}) async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const CurrentGpsFixException(
      'Location is turned off. Turn on location to find places near you.',
    );
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied) {
    throw const CurrentGpsFixException(
      'Location permission is needed to find places near you.',
    );
  }
  if (permission == LocationPermission.deniedForever) {
    throw const CurrentGpsFixException(
      'Location permission is blocked. Allow it in Settings to find places near you.',
    );
  }
  try {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    ).timeout(timeout);
    return CurrentGpsFix(
      latitude: position.latitude,
      longitude: position.longitude,
    );
  } catch (_) {
    final last = await Geolocator.getLastKnownPosition();
    if (last != null) {
      return CurrentGpsFix(latitude: last.latitude, longitude: last.longitude);
    }
    throw const CurrentGpsFixException(
      'Could not get your location. Please try again.',
    );
  }
}
