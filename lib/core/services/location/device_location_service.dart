import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

class DeviceCoordinates {
  const DeviceCoordinates({required this.lat, required this.lng});

  final double lat;
  final double lng;
}

abstract class DeviceLocationService {
  Future<DeviceCoordinates?> resolveCurrentPosition();
}

class GeolocatorDeviceLocationService implements DeviceLocationService {
  @override
  Future<DeviceCoordinates?> resolveCurrentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return DeviceCoordinates(lat: pos.latitude, lng: pos.longitude);
    } catch (_) {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        return DeviceCoordinates(
          lat: lastKnown.latitude,
          lng: lastKnown.longitude,
        );
      }
      return null;
    }
  }
}

final deviceLocationServiceProvider = Provider<DeviceLocationService>(
  (ref) => GeolocatorDeviceLocationService(),
);
