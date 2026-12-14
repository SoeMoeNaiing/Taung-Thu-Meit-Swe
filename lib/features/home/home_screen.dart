import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/location/device_location_service.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/services/location/myanmar_locations.dart';
import '../../core/services/recovery/recovery_code_provider.dart';
import '../../core/services/shops/agro_shop_catalog.dart';
import '../../core/services/sync/sync_provider.dart';
import '../../core/services/weather/weather_provider.dart';
import '../../core/theme/app_theme.dart';
import '../observations/observations_controller.dart';
import '../observations/observations_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _selectedIndex = 0;

  // First-time / offline location picker state
  String _selectedRegionId = kMyanmarRegions.first.id;
  String _selectedTownId = kMyanmarRegions.first.towns.first.id;
  bool _gpsLoading = false;
  bool _gpsFallbackVisible = false;

  // Voice talker spike state + latency stopwatch
  final Stopwatch _voiceStopwatch = Stopwatch();
  bool _isListening = false;
  String? _lastQuestion;
  String? _lastAnswer;
  int? _lastLatencyMs;

  // AI disease scan state
  bool _scanResultVisible = false;

  // Recovery & GPS state
  bool _locationGranted = false;
  final _restoreController = TextEditingController();
  String? _restoreFeedback;
  bool _restoreSuccess = false;

  @override
  void dispose() {
    _restoreController.dispose();
    super.dispose();
  }

  void _toggleVoiceTalker(AppLocalizations l10n) {
    if (!_isListening) {
      _voiceStopwatch
        ..reset()
        ..start();
      setState(() {
        _isListening = true;
      });
      return;
    }

    _voiceStopwatch.stop();
    setState(() {
      _isListening = false;
      _lastQuestion = l10n.voiceSamplePrompt;
      _lastAnswer = l10n.voiceSampleReply;
      _lastLatencyMs = _voiceStopwatch.elapsedMilliseconds;
    });
  }

  void _runDiseaseScan() {
    setState(() {
      _scanResultVisible = true;
    });
  }

  Future<void> _useGpsOnFirstInstall() async {
    setState(() {
      _gpsLoading = true;
      _gpsFallbackVisible = false;
    });

    final coords = await ref
        .read(deviceLocationServiceProvider)
        .resolveCurrentPosition();

    if (!mounted) return;
    if (coords != null) {
      await ref
          .read(farmLocationControllerProvider.notifier)
          .useGpsCoordinates(lat: coords.lat, lng: coords.lng);
      if (!mounted) return;
      setState(() {
        _gpsLoading = false;
        _locationGranted = true;
        _gpsFallbackVisible = false;
      });
    } else {
      setState(() {
        _gpsLoading = false;
        _gpsFallbackVisible = true;
      });
    }
  }

  Future<void> _saveManualLocation() async {
    await ref
        .read(farmLocationControllerProvider.notifier)
        .selectRegionAndTown(
          regionId: _selectedRegionId,
          townId: _selectedTownId,
        );
    if (!mounted) return;
    setState(() {
      _gpsFallbackVisible = false;
    });
  }

  Future<void> _requestLocationPermission() async {
    final status = await Permission.locationWhenInUse.request();
    if (!mounted) return;
    setState(() {
      _locationGranted = status.isGranted;
    });
  }

  Future<void> _placeMedicationOrder({
    required AppLocalizations l10n,
    required bool isMyanmar,
    required AgroShop shop,
    required MedicationProduct medication,
  }) async {
    await ref
        .read(shopOrdersControllerProvider.notifier)
        .placeOrder(shop: shop, medication: medication);
    if (!mounted) return;
    final shopName = isMyanmar ? shop.nameMy : shop.nameEn;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.shopOrderSuccess(shopName))));
  }

  String _weatherLabel(AppLocalizations l10n, int code) {
    if (code >= 95) return l10n.weatherStorm;
    if (code >= 51) return l10n.weatherRain;
    if (code >= 2) return l10n.weatherCloudy;
    return l10n.weatherClear;
  }

  String _weatherAdvisory(AppLocalizations l10n, int code) {
    if (code >= 95) return l10n.weatherAdviceStorm;
    if (code >= 51) return l10n.weatherAdviceRain;
    if (code >= 2) return l10n.weatherAdviceCloudy;
    return l10n.weatherAdviceClear;
  }

  IconData _weatherIcon(int code) {
    if (code >= 95) return Icons.thunderstorm_outlined;
    if (code >= 51) return Icons.water_drop_outlined;
    if (code >= 2) return Icons.cloud_outlined;
    return Icons.wb_sunny_outlined;
  }

  String _activeLocationLabel(FarmLocation loc, bool isMyanmar) {
    if (loc.isGps) {
      return 'GPS (${loc.lat.toStringAsFixed(2)}, ${loc.lng.toStringAsFixed(2)})';
    }
    final region = regionById(loc.regionId);
    final town = townById(region, loc.townId);
    final regionName = isMyanmar ? region.nameMy : region.nameEn;
    final townName = isMyanmar ? town.nameMy : town.nameEn;
    return '$townName • $regionName';
  }

  Future<void> _handleRestore(AppLocalizations l10n) async {
    final code = _restoreController.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(() {
        _restoreSuccess = false;
        _restoreFeedback = l10n.restoreCodeNotFound;
      });
      return;
    }

    try {
      final service = ref.read(recoveryCodeServiceProvider);
      final userId = await service.restoreUserIdFromCode(code);
      if (userId == null || userId.isEmpty) {
        throw StateError('Recovery code not found on this device.');
      }
      await ref.read(currentUserIdProvider.notifier).setUserId(userId);
      if (!mounted) return;
      setState(() {
        _restoreSuccess = true;
        _restoreFeedback = l10n.restoreCodeSuccess;
      });
      _restoreController.clear();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _restoreSuccess = false;
        _restoreFeedback = l10n.restoreCodeNotFound;
      });
    }
  }

  Widget _iconBadge({
    required IconData icon,
    required Color foreground,
    required Color background,
  }) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: foreground, size: 22),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;
    final locale = ref.watch(localeControllerProvider);
    final isMyanmar = locale.languageCode == 'my';
    final locationState = ref.watch(farmLocationControllerProvider);
    final isLockedToOnboarding = !locationState.hasCompletedOnboarding;
    final observationsAsync = ref.watch(userObservationsStreamProvider);
    final pendingCount =
        observationsAsync.value?.where((o) => o.remoteId == null).length ?? 0;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: colors.brandTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.eco, color: colors.brandPrimary, size: 20),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                l10n.appTitle,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          if (!isLockedToOnboarding) ...[
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: pendingCount == 0
                    ? colors.brandTint
                    : colors.accentHarvestTint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    pendingCount == 0 ? Icons.cloud_done : Icons.cloud_off,
                    size: 14,
                    color: pendingCount == 0
                        ? colors.brandPrimary
                        : colors.accentHarvest,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    pendingCount == 0
                        ? l10n.syncStatusSynced
                        : l10n.syncStatusPending(pendingCount),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: pendingCount == 0
                          ? colors.brandPrimary
                          : colors.accentHarvest,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: OutlinedButton(
              key: const Key('locale_toggle_button'),
              onPressed: () =>
                  ref.read(localeControllerProvider.notifier).toggleLocale(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(54, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                side: BorderSide(
                  color: colors.brandPrimary.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                l10n.languageToggle,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: colors.brandPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
      body: isLockedToOnboarding
          ? _buildRequiredLocationGate(context, l10n, colors, isMyanmar)
          : IndexedStack(
              index: _selectedIndex,
              children: [
                _buildAssistantFrontScreen(
                  context,
                  l10n,
                  colors,
                  isMyanmar,
                  locationState,
                ),
                _buildShopsTab(context, l10n, colors, isMyanmar, locationState),
                _buildRecordsTab(context, l10n, colors, pendingCount),
              ],
            ),
      bottomNavigationBar: isLockedToOnboarding
          ? null
          : Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: colors.borderSubtle, width: 1),
                ),
              ),
              child: NavigationBar(
                selectedIndex: _selectedIndex,
                height: 70,
                backgroundColor: colors.bgSurface,
                indicatorColor: colors.brandTint,
                surfaceTintColor: Colors.transparent,
                onDestinationSelected: (index) {
                  setState(() => _selectedIndex = index);
                },
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.mic_none),
                    selectedIcon: Icon(Icons.mic, color: colors.brandPrimary),
                    label: l10n.navAssistant,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.storefront_outlined),
                    selectedIcon: Icon(
                      Icons.storefront,
                      color: colors.brandPrimary,
                    ),
                    label: l10n.navShops,
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.inventory_2_outlined),
                    selectedIcon: Icon(
                      Icons.inventory_2,
                      color: colors.brandPrimary,
                    ),
                    label: l10n.navRecords,
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildRequiredLocationGate(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar,
  ) {
    final currentRegion = regionById(_selectedRegionId);
    final currentTown = townById(currentRegion, _selectedTownId);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            key: const Key('required_location_gate'),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _iconBadge(
                        icon: Icons.location_on_outlined,
                        foreground: colors.brandPrimary,
                        background: colors.brandTint,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.onboardingTitle,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.onboardingSubtitle,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 56,
                    child: FilledButton.icon(
                      key: const Key('use_gps_location_button'),
                      onPressed: _gpsLoading ? null : _useGpsOnFirstInstall,
                      icon: _gpsLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.my_location),
                      label: Text(
                        l10n.useGpsButton,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (_gpsFallbackVisible) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accentHarvestTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        l10n.gpsFallbackNote,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.accentHarvest),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: const Key('region_dropdown'),
                    initialValue: currentRegion.id,
                    decoration: InputDecoration(labelText: l10n.regionLabel),
                    items: kMyanmarRegions
                        .map(
                          (r) => DropdownMenuItem<String>(
                            value: r.id,
                            child: Text(isMyanmar ? r.nameMy : r.nameEn),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      final nextRegion = regionById(value);
                      setState(() {
                        _selectedRegionId = nextRegion.id;
                        _selectedTownId = nextRegion.towns.first.id;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const Key('town_dropdown'),
                    initialValue: currentTown.id,
                    decoration: InputDecoration(labelText: l10n.townLabel),
                    items: currentRegion.towns
                        .map(
                          (t) => DropdownMenuItem<String>(
                            value: t.id,
                            child: Text(isMyanmar ? t.nameMy : t.nameEn),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _selectedTownId = value);
                    },
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 54,
                    child: OutlinedButton.icon(
                      key: const Key('save_manual_location_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.accentInfo,
                        backgroundColor: colors.accentInfoTint.withValues(
                          alpha: 0.35,
                        ),
                        side: BorderSide(color: colors.accentInfo, width: 1.5),
                      ),
                      onPressed: _saveManualLocation,
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(
                        l10n.saveLocationButton,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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

  Widget _buildAssistantFrontScreen(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar,
    FarmLocationState locationState,
  ) {
    final weatherAsync = ref.watch(currentWeatherProvider);
    final localShops = ref.watch(regionalShopsProvider);
    final primaryShop = localShops.first;
    final recommendedMed = kDefaultDiseaseMedications.first;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        // 1. Weather & Field Advisory Card (#0284C7 Sky Blue)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.location_on,
                      size: 16,
                      color: colors.brandPrimary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _activeLocationLabel(locationState.location, isMyanmar),
                        key: const Key('active_location_label'),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: colors.brandPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    InkWell(
                      key: const Key('weather_change_location_link'),
                      onTap: () => ref
                          .read(farmLocationControllerProvider.notifier)
                          .reopenSetup(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          l10n.changeLocationButton,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: colors.accentInfo),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                weatherAsync.when(
                  data: (snap) => Row(
                    children: [
                      _iconBadge(
                        icon: _weatherIcon(snap.weatherCode),
                        foreground: colors.accentInfo,
                        background: colors.accentInfoTint,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${snap.temperatureCelsius.toStringAsFixed(1)} °C',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(color: colors.accentInfo),
                            ),
                            Text(
                              _weatherLabel(l10n, snap.weatherCode),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      if (snap.isFromCache)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.accentHarvestTint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            l10n.weatherCachedBadge,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: colors.accentHarvest,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                    ],
                  ),
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => Text(
                    l10n.weatherUnavailable,
                    style: TextStyle(color: colors.textMuted),
                  ),
                ),
                if (weatherAsync.hasValue) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.bgPage,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _weatherAdvisory(l10n, weatherAsync.value!.weatherCode),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Hero 1: AI Voice Talker (#166534 Deep Paddy Green)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _iconBadge(
                      icon: Icons.record_voice_over,
                      foreground: colors.brandPrimary,
                      background: colors.brandTint,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.voiceTitle,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            _isListening
                                ? l10n.voiceListeningLabel
                                : l10n.voicePromptHint,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 62,
                  child: FilledButton.icon(
                    key: const Key('voice_talker_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _isListening
                          ? colors.accentHarvest
                          : colors.brandPrimary,
                    ),
                    onPressed: () => _toggleVoiceTalker(l10n),
                    icon: Icon(
                      _isListening ? Icons.stop_circle : Icons.mic,
                      size: 24,
                    ),
                    label: Text(
                      _isListening ? l10n.voiceListeningLabel : l10n.voiceTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (_lastAnswer != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.bgPage,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_lastQuestion != null)
                          Text(
                            _lastQuestion!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: colors.textMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        const SizedBox(height: 6),
                        Text(
                          _lastAnswer!,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (_lastLatencyMs != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.accentInfoTint,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              l10n.voiceLatencyLabel(_lastLatencyMs!),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colors.accentInfo,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. Hero 2: AI Disease Scan + Medication & Shop Ordering
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _iconBadge(
                      icon: Icons.biotech_outlined,
                      foreground: colors.accentInfo,
                      background: colors.accentInfoTint,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.diseaseTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 58,
                  child: OutlinedButton.icon(
                    key: const Key('disease_scan_button'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.accentInfo,
                      backgroundColor: colors.accentInfoTint.withValues(
                        alpha: 0.35,
                      ),
                      side: BorderSide(color: colors.accentInfo, width: 1.5),
                    ),
                    onPressed: _runDiseaseScan,
                    icon: const Icon(Icons.camera_alt_outlined, size: 22),
                    label: Text(
                      l10n.diseaseScanButton,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (_scanResultVisible) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.accentHarvestTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: colors.accentHarvest,
                              size: 20,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                l10n.diseaseSampleCondition,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: colors.accentHarvest,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.diseaseSampleConfidence,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: colors.textMuted),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.diseaseSampleAction,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 12),

                        // Recommended Medication & Local Shop Box
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.bgSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: colors.borderSubtle),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.recommendedMedicationsTitle,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: colors.brandPrimary),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isMyanmar
                                    ? recommendedMed.nameMy
                                    : recommendedMed.nameEn,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                isMyanmar
                                    ? recommendedMed.dosageMy
                                    : recommendedMed.dosageEn,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.textMuted),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    Icons.storefront,
                                    size: 16,
                                    color: colors.accentInfo,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${isMyanmar ? primaryShop.nameMy : primaryShop.nameEn} (${recommendedMed.priceMmk} MMK)',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      key: const Key(
                                        'scan_order_from_shop_btn',
                                      ),
                                      onPressed: () => _placeMedicationOrder(
                                        l10n: l10n,
                                        isMyanmar: isMyanmar,
                                        shop: primaryShop,
                                        medication: recommendedMed,
                                      ),
                                      icon: const Icon(
                                        Icons.shopping_bag_outlined,
                                        size: 18,
                                      ),
                                      label: Text(l10n.orderFromShopButton),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    key: const Key('scan_view_all_shops_btn'),
                                    onPressed: () =>
                                        setState(() => _selectedIndex = 1),
                                    child: Text(l10n.navShops),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l10n.scanSavedMessage)),
                              );
                            },
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: Text(l10n.saveScanToRecords),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShopsTab(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar,
    FarmLocationState locationState,
  ) {
    final shops = ref.watch(regionalShopsProvider);
    final orders = ref.watch(shopOrdersControllerProvider);
    final locationLabel = _activeLocationLabel(
      locationState.location,
      isMyanmar,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _iconBadge(
                  icon: Icons.store_mall_directory_outlined,
                  foreground: colors.brandPrimary,
                  background: colors.brandTint,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.nearbyShopsTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        l10n.shopFilterRegionBadge(locationLabel),
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.textMuted),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => ref
                      .read(farmLocationControllerProvider.notifier)
                      .reopenSetup(),
                  child: Text(l10n.changeLocationButton),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final shop in shops) ...[
          Card(
            key: Key('shop_card_${shop.id}'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isMyanmar ? shop.nameMy : shop.nameEn,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.brandTint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          l10n.shopInStockBadge,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: colors.brandPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${isMyanmar ? shop.addressMy : shop.addressEn} • ${shop.phone}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  for (final med in shop.medications) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.bgPage,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isMyanmar ? med.nameMy : med.nameEn,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              Text(
                                '${med.priceMmk} MMK',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: colors.accentInfo),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isMyanmar ? med.dosageMy : med.dosageEn,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () => _placeMedicationOrder(
                                l10n: l10n,
                                isMyanmar: isMyanmar,
                                shop: shop,
                                medication: med,
                              ),
                              icon: const Icon(
                                Icons.shopping_cart_checkout,
                                size: 18,
                              ),
                              label: Text(l10n.orderFromShopButton),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (orders.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            l10n.myOrdersTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final order in orders)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: _iconBadge(
                  icon: Icons.receipt_long,
                  foreground: colors.accentHarvest,
                  background: colors.accentHarvestTint,
                ),
                title: Text(
                  isMyanmar ? order.medicationNameMy : order.medicationNameEn,
                ),
                subtitle: Text(
                  '${isMyanmar ? order.shopNameMy : order.shopNameEn} • ${order.priceMmk} MMK',
                ),
                trailing: Text(
                  l10n.badgeOffline,
                  style: TextStyle(
                    color: colors.accentHarvest,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildRecordsTab(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    int pendingCount,
  ) {
    final codeAsync = ref.watch(currentRecoveryCodeProvider);
    final syncState = ref.watch(syncActionControllerProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  codeAsync.when(
                    data: (code) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.brandTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.recoveryCodeLabel,
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(color: colors.brandPrimary),
                                ),
                                Text(
                                  code,
                                  key: const Key('recovery_code_value'),
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        color: colors.brandPrimary,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 3,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: code),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l10n.codeCopiedMessage)),
                              );
                            },
                            icon: const Icon(Icons.copy, size: 16),
                            label: Text(l10n.copyCodeButton),
                          ),
                        ],
                      ),
                    ),
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('restore_code_input'),
                          controller: _restoreController,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 6,
                          decoration: InputDecoration(
                            labelText: l10n.restoreCodeHint,
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          key: const Key('restore_code_button'),
                          onPressed: () => _handleRestore(l10n),
                          child: Text(l10n.restoreCodeButton),
                        ),
                      ),
                    ],
                  ),
                  if (_restoreFeedback != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _restoreFeedback!,
                      style: TextStyle(
                        color: _restoreSuccess
                            ? colors.brandPrimary
                            : colors.accentHarvest,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('sync_now_button'),
                          onPressed: syncState.isLoading
                              ? null
                              : () async {
                                  final synced = await ref
                                      .read(
                                        syncActionControllerProvider.notifier,
                                      )
                                      .syncNow();
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ref
                                                .read(
                                                  syncActionControllerProvider,
                                                )
                                                .hasError
                                            ? l10n.syncFailedMessage
                                            : l10n.syncCompletedMessage(synced),
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.sync, size: 18),
                          label: Text(l10n.syncNowButton),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _requestLocationPermission,
                        icon: Icon(
                          _locationGranted
                              ? Icons.gps_fixed
                              : Icons.my_location,
                          size: 18,
                          color: _locationGranted
                              ? colors.brandPrimary
                              : colors.accentInfo,
                        ),
                        label: Text(l10n.checkLocationPermission),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('add_sample_observation_button'),
                    onPressed: () async {
                      final controller = ref.read(
                        observationsControllerProvider.notifier,
                      );
                      final loc = ref
                          .read(farmLocationControllerProvider)
                          .location;
                      final ts = DateTime.now().toIso8601String();
                      await controller.saveObservation(
                        title: 'Sample',
                        body: 'Created at $ts',
                        cropType: 'rice',
                        lat: loc.lat,
                        lng: loc.lng,
                      );
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Sample observation added'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('Add sample observation'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _locationGranted
                              ? l10n.locationGrantedLabel
                              : l10n.locationNeededLabel,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.textMuted),
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('change_location_button'),
                        onPressed: () async {
                          await ref
                              .read(farmLocationControllerProvider.notifier)
                              .reopenSetup();
                          if (!mounted) return;
                          setState(() => _selectedIndex = 0);
                        },
                        icon: const Icon(Icons.edit_location_alt, size: 18),
                        label: Text(l10n.changeLocationButton),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const Expanded(child: ObservationsScreen(showAppBar: false)),
      ],
    );
  }
}
