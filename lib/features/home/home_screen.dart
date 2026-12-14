import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/flags/feature_flags.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/services/weather/weather_service.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.weatherService});

  final WeatherService? weatherService;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final WeatherService _weatherService;
  double? _temperatureC;
  String? _locationStatus;

  @override
  void initState() {
    super.initState();
    _weatherService = widget.weatherService ?? FakeWeatherService();
    _loadSampleWeather();
  }

  Future<void> _loadSampleWeather() async {
    final snapshot = await _weatherService.forLocation(18.94, 96.43);
    if (!mounted) return;
    setState(() {
      _temperatureC = snapshot.temperatureCelsius;
    });
  }

  Future<void> _requestLocationPermission() async {
    final status = await Permission.locationWhenInUse.request();
    if (!mounted) return;
    setState(() {
      _locationStatus = status.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = ref.watch(localeControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          TextButton.icon(
            key: const Key('locale_toggle_button'),
            onPressed: () =>
                ref.read(localeControllerProvider.notifier).toggleLocale(),
            icon: const Icon(Icons.translate),
            label: Text(l10n.languageToggle),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${l10n.appTitle} (${locale.languageCode.toUpperCase()})',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (_temperatureC != null)
              Text(
                '${_temperatureC!.toStringAsFixed(1)} °C',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            const SizedBox(height: 16),
            if (FeatureFlags.observations)
              FilledButton.icon(
                key: const Key('open_observations_button'),
                onPressed: () => context.push('/observations'),
                icon: const Icon(Icons.note_add),
                label: Text(l10n.openObservations),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _requestLocationPermission,
              icon: const Icon(Icons.my_location),
              label: Text(l10n.languageToggle),
            ),
            if (_locationStatus != null) ...[
              const SizedBox(height: 8),
              Text(_locationStatus!),
            ],
          ],
        ),
      ),
    );
  }
}
