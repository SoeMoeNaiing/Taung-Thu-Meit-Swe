import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_location_service.dart';
import 'location_resolver.dart';
import 'location_provider.dart';

class GpsStatus {
  final bool? gpsReady;
  final double? lat;
  final double? lng;
  final String? error;

  const GpsStatus({this.gpsReady, this.lat, this.lng, this.error});
}

class GpsStatusNotifier extends Notifier<GpsStatus> {
  @override
  GpsStatus build() => const GpsStatus();

  Future<void> refresh() async {
    state = const GpsStatus(gpsReady: null);
    try {
      final coords = await ref
          .read(deviceLocationServiceProvider)
          .resolveCurrentPosition();
      if (coords == null) {
        state = const GpsStatus(
          gpsReady: false,
          error:
              'GPS မရနိုင်ပါ — ခွင့်ပြုချက် သို့မဟုတ် တည်နေရာဝန်ဆောင်မှု စစ်ပါ',
        );
        return;
      }
      final place = await ref
          .read(locationResolverProvider)
          .resolve(coords.lat, coords.lng);
      await ref
          .read(farmLocationControllerProvider.notifier)
          .useGpsCoordinates(lat: coords.lat, lng: coords.lng, place: place);
      state = GpsStatus(gpsReady: true, lat: coords.lat, lng: coords.lng);
    } catch (e) {
      state = GpsStatus(gpsReady: false, error: e.toString());
    }
  }
}

final gpsStatusProvider = NotifierProvider<GpsStatusNotifier, GpsStatus>(
  GpsStatusNotifier.new,
);
