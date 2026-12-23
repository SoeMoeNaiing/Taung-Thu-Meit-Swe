import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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
import '../../core/services/disease/all_shops_provider.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/services/shops/shop_order_repository.dart';
import '../../core/services/sync/sync_provider.dart';
import '../../core/services/weather/weather_provider.dart';
import '../../core/theme/app_theme.dart';
import '../market/market_screen.dart';
import '../observations/observations_controller.dart';
import '../observations/observations_screen.dart';
import '../voice/voice_assistant_controller.dart';
import '../voice/widgets/thinking_path.dart';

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

  // AI disease scan state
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
    required Shop shop,
    required Product product,
  }) async {
    final userId = ref.read(currentUserIdProvider).trim();
    final location = ref.read(farmLocationControllerProvider).location;
    final priceMmk = (product.price ?? 0).round();

    var syncedToCloud = false;
    if (userId.isNotEmpty) {
      try {
        await ref
            .read(shopOrderRepositoryProvider)
            .placeOrder(
              userId: userId,
              shop: shop,
              product: product,
              location: location,
            );
        syncedToCloud = true;
      } catch (e) {
        debugPrint('[HomeShops] Appwrite order error, saving local record: $e');
        await _saveLocalFallbackOrder(shop, product, priceMmk);
      }
    } else {
      await _saveLocalFallbackOrder(shop, product, priceMmk);
    }

    if (!mounted) return;
    final message = syncedToCloud
        ? '${l10n.myOrdersTitle}: ${shop.name}'
        : l10n.shopOrderSuccess(shop.name);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveLocalFallbackOrder(
    Shop shop,
    Product product,
    int priceMmk,
  ) async {
    await ref
        .read(shopOrdersControllerProvider.notifier)
        .placeOrder(
          shop: AgroShop(
            id: shop.id,
            nameEn: shop.name,
            nameMy: shop.name,
            regionId: shop.city ?? '',
            townId: shop.township ?? '',
            addressEn: shop.displayAddress,
            addressMy: shop.displayAddress,
            phone: shop.phone ?? '',
            lat: shop.lat ?? 0.0,
            lng: shop.lng ?? 0.0,
            medications: const [],
          ),
          medication: MedicationProduct(
            id: product.id,
            diseaseCode: product.category ?? '',
            nameEn: product.name,
            nameMy: product.name,
            activeIngredient: product.unit ?? '',
            dosageEn: product.description ?? '',
            dosageMy: product.description ?? '',
            priceMmk: priceMmk,
          ),
        );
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
            Image.asset('assets/farmer.png', width: 46, height: 46),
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
          if (!isLockedToOnboarding &&
              MediaQuery.sizeOf(context).width >= 400) ...[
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
      body: LayoutBuilder(
        builder: (context, constraints) {
          final useRail = constraints.maxWidth >= 760 && !isLockedToOnboarding;
          final content = isLockedToOnboarding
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
                    _buildShopsTab(
                      context,
                      l10n,
                      colors,
                      isMyanmar,
                      locationState,
                    ),
                    if (_selectedIndex == 2)
                      const MarketScreen()
                    else
                      const SizedBox.shrink(),
                    if (_selectedIndex == 3)
                      DefaultTabController(
                        length: 2,
                        child: Column(
                          children: [
                            TabBar(
                              tabs: [
                                Tab(
                                  text: isMyanmar
                                      ? 'ကျွန်ုပ်၏ပို့စ်များ'
                                      : 'My posts',
                                ),
                                Tab(
                                  text: isMyanmar
                                      ? 'လယ်ယာမှတ်တမ်း'
                                      : 'Farm records',
                                ),
                              ],
                            ),
                            Expanded(
                              child: TabBarView(
                                children: [
                                  const MarketScreen(onlyMine: true),
                                  _buildRecordsTab(
                                    context,
                                    l10n,
                                    colors,
                                    pendingCount,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                  ],
                );
          if (!useRail) return content;
          return Row(
            children: [
              NavigationRail(
                selectedIndex: _selectedIndex,
                onDestinationSelected: (index) =>
                    setState(() => _selectedIndex = index),
                labelType: NavigationRailLabelType.all,
                backgroundColor: colors.bgSurface,
                indicatorColor: colors.brandTint,
                destinations: [
                  NavigationRailDestination(
                    icon: const Icon(Icons.mic_none),
                    selectedIcon: const Icon(Icons.mic),
                    label: Text(l10n.navAssistant),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.storefront_outlined),
                    selectedIcon: const Icon(Icons.storefront),
                    label: Text(l10n.navShops),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.shopping_basket_outlined),
                    selectedIcon: const Icon(Icons.shopping_basket),
                    label: Text(isMyanmar ? 'ဈေးကွက်' : 'Market'),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.inventory_2_outlined),
                    selectedIcon: const Icon(Icons.inventory_2),
                    label: Text(l10n.navRecords),
                  ),
                ],
              ),
              VerticalDivider(width: 1, color: colors.borderSubtle),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: content,
                  ),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar:
          isLockedToOnboarding || MediaQuery.sizeOf(context).width >= 760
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
                    icon: const Icon(Icons.shopping_basket_outlined),
                    selectedIcon: Icon(
                      Icons.shopping_basket,
                      color: colors.brandPrimary,
                    ),
                    label: isMyanmar ? 'ဈေးကွက်' : 'Market',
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
                  Image.asset('assets/farmer.png', height: 104),
                  const SizedBox(height: 16),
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        MarketBanner(onTap: () => setState(() => _selectedIndex = 2)),
        const SizedBox(height: 14),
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
                          Consumer(
                            builder: (context, ref, _) {
                              final voiceState = ref.watch(
                                voiceAssistantControllerProvider,
                              );
                              final isListening =
                                  voiceState.phase ==
                                  VoiceAssistantPhase.listening;
                              return Text(
                                isListening
                                    ? l10n.voiceListeningLabel
                                    : l10n.voicePromptHint,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.textMuted),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Consumer(
                  builder: (context, ref, _) {
                    final voiceState = ref.watch(
                      voiceAssistantControllerProvider,
                    );
                    final isInitializing =
                        voiceState.phase == VoiceAssistantPhase.initializing;
                    final isListening =
                        voiceState.phase == VoiceAssistantPhase.listening;
                    final isThinking =
                        voiceState.phase == VoiceAssistantPhase.thinking;
                    final isSpeaking =
                        voiceState.phase == VoiceAssistantPhase.speaking;
                    final isBusy =
                        isInitializing ||
                        isListening ||
                        isThinking ||
                        isSpeaking;
                    final turn = voiceState.currentTurn;

                    return Column(
                      children: [
                        if (isInitializing) ...[
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colors.brandTint,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: colors.brandPrimary.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colors.brandPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        voiceState.isDownloading
                                            ? (isMyanmar
                                                  ? 'ပထမအကြိမ် မော်ဒယ်ဒေါင်းလုဒ်လုပ်နေပါသည်။ ကွန်ရက်အမြန်နှုန်းပေါ်မူတည်၍ အချိန်ကြာနိုင်ပါသည်။'
                                                  : 'First setup is downloading AI models. This may take a while depending on your network speed.')
                                            : voiceState.initProgress < 0.3
                                            ? l10n.voiceInitAsr
                                            : voiceState.initProgress < 0.6
                                            ? l10n.voiceInitLlm
                                            : l10n.voiceInitTts,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: colors.brandPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                LinearProgressIndicator(
                                  value: voiceState.isDownloading
                                      ? (voiceState.downloadTotalBytes > 0
                                            ? (voiceState.downloadedBytes /
                                                      voiceState
                                                          .downloadTotalBytes)
                                                  .clamp(0.0, 1.0)
                                            : null)
                                      : voiceState.initProgress,
                                  backgroundColor: colors.brandPrimary
                                      .withValues(alpha: 0.1),
                                  valueColor: AlwaysStoppedAnimation(
                                    colors.brandPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  voiceState.isDownloading
                                      ? '${voiceState.downloadModel}: ${(voiceState.downloadedBytes / 1048576).toStringAsFixed(1)} MB'
                                            '${voiceState.downloadTotalBytes > 0 ? ' / ${(voiceState.downloadTotalBytes / 1048576).toStringAsFixed(1)} MB (${(voiceState.downloadedBytes * 100 / voiceState.downloadTotalBytes).toStringAsFixed(1)}%)' : ' downloaded'}'
                                      : '${(voiceState.initProgress * 100).round()}%',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: colors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        SizedBox(
                          height: 62,
                          child: FilledButton.icon(
                            key: const Key('voice_talker_button'),
                            style: FilledButton.styleFrom(
                              backgroundColor: isInitializing
                                  ? colors.brandPrimary.withValues(alpha: 0.5)
                                  : isListening
                                  ? colors.accentHarvest
                                  : isSpeaking
                                  ? Colors.teal
                                  : colors.brandPrimary,
                            ),
                            onPressed: isBusy && !isListening && !isSpeaking
                                ? null
                                : () => ref
                                      .read(
                                        voiceAssistantControllerProvider
                                            .notifier,
                                      )
                                      .onMicButtonPressed(),
                            icon: isThinking
                                ? const ThinkingPath()
                                : Icon(
                                    isInitializing
                                        ? Icons.hourglass_empty
                                        : isListening
                                        ? Icons.stop_circle
                                        : isSpeaking
                                        ? Icons.graphic_eq
                                        : Icons.mic,
                                    size: 24,
                                  ),
                            label: Text(
                              isInitializing
                                  ? l10n.voiceInitializing
                                  : isListening
                                  ? l10n.voiceListeningLabel
                                  : isSpeaking
                                  ? l10n.voiceSpeakingLabel
                                  : l10n.voiceTitle,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        if (turn != null && turn.answer.isNotEmpty) ...[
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
                                if (turn.question.isNotEmpty)
                                  Text(
                                    turn.question,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colors.textMuted,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                const SizedBox(height: 6),
                                Text(
                                  turn.answer,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 10),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: FilledButton.tonalIcon(
                                    onPressed: isSpeaking
                                        ? () => ref
                                              .read(
                                                voiceAssistantControllerProvider
                                                    .notifier,
                                              )
                                              .stopSpeaking()
                                        : () => ref
                                              .read(
                                                voiceAssistantControllerProvider
                                                    .notifier,
                                              )
                                              .speakCurrentAnswer(),
                                    icon: Icon(
                                      isSpeaking
                                          ? Icons.stop_circle_outlined
                                          : Icons.volume_up_rounded,
                                    ),
                                    label: Text(
                                      isSpeaking
                                          ? l10n.voiceStopLabel
                                          : l10n.voiceSpeakReplyLabel,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (voiceState.errorText != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            voiceState.errorText!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.accentHarvest),
                          ),
                        ],
                      ],
                    );
                  },
                ),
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
                    onPressed: () => context.pushNamed('disease'),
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
    final shopGroupsAsync = ref.watch(allShopGroupsProvider);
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
                  child: Text(
                    l10n.changeLocationButton,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            onTap: () => context.push('/orders'),
            leading: _iconBadge(
              icon: Icons.receipt_long_outlined,
              foreground: colors.accentHarvest,
              background: colors.accentHarvestTint,
            ),
            title: Text(
              l10n.myOrdersTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            subtitle: orders.isNotEmpty
                ? Text(
                    '${orders.length} ${l10n.badgeOffline}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : null,
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
        const SizedBox(height: 12),
        shopGroupsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) => Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$err',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.tonal(
                    onPressed: () => ref.invalidate(allShopGroupsProvider),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
          data: (groups) {
            if (groups.isEmpty) {
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    l10n.noShopsInArea,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: colors.textMuted),
                  ),
                ),
              );
            }
            return Column(
              children: [
                for (final entry in groups) ...[
                  _buildLiveShopCard(
                    context: context,
                    l10n: l10n,
                    colors: colors,
                    isMyanmar: isMyanmar,
                    shop: entry.$1,
                    products: entry.$2,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
        if (orders.isNotEmpty) ...[
          const SizedBox(height: 6),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              initiallyExpanded: false,
              leading: _iconBadge(
                icon: Icons.receipt_long,
                foreground: colors.accentHarvest,
                background: colors.accentHarvestTint,
              ),
              title: Text(
                '${l10n.myOrdersTitle} (${orders.length})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => context.push('/orders'),
                    child: const Text('All'),
                  ),
                  const Icon(Icons.expand_more),
                ],
              ),
              children: [
                for (final order in orders)
                  ListTile(
                    dense: true,
                    title: Text(
                      isMyanmar
                          ? order.medicationNameMy
                          : order.medicationNameEn,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${isMyanmar ? order.shopNameMy : order.shopNameEn} • ${order.priceMmk} MMK',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      l10n.badgeOffline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.accentHarvest,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildProductPhoto({
    required AppColors colors,
    required String? photoUrl,
  }) {
    if (photoUrl == null || photoUrl.isEmpty) {
      return _iconBadge(
        icon: Icons.inventory_2_outlined,
        foreground: colors.brandPrimary,
        background: colors.brandTint,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Image.network(
          photoUrl,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            // Silently fallback - 404s are expected when photo files don't exist in storage
            // debugPrint('[ProductPhoto error] $error');
            return Container(
              color: colors.brandTint,
              alignment: Alignment.center,
              child: Icon(
                Icons.inventory_2_outlined,
                size: 22,
                color: colors.brandPrimary,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLiveShopCard({
    required BuildContext context,
    required AppLocalizations l10n,
    required AppColors colors,
    required bool isMyanmar,
    required Shop shop,
    required List<Product> products,
  }) {
    final addressLine = shop.displayAddress;
    final phoneLine = shop.phone ?? '';
    final contactText = [
      addressLine,
      phoneLine,
    ].where((s) => s.trim().isNotEmpty).join(' • ');

    return Card(
      key: Key('shop_card_${shop.id}'),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (shop.photoUrl != null && shop.photoUrl!.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: Image.network(
                    shop.photoUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      debugPrint('[ShopPhoto error ${shop.id}] $error');
                      return Container(
                        color: colors.brandTint,
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.storefront_outlined,
                          size: 36,
                          color: colors.brandPrimary,
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    shop.name,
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
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.brandPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (contactText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                contactText,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.textMuted),
              ),
            ],
            const SizedBox(height: 12),
            if (products.isEmpty)
              Text(
                '-',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colors.textMuted),
              )
            else
              for (final product in products)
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildProductPhoto(
                            colors: colors,
                            photoUrl: product.photoUrl,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              product.name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            '${(product.price ?? 0).round()} MMK',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: colors.accentInfo),
                          ),
                        ],
                      ),
                      if ((product.description ?? '').isNotEmpty ||
                          (product.unit ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            if ((product.description ?? '').isNotEmpty)
                              product.description!,
                            if ((product.unit ?? '').isNotEmpty) product.unit!,
                          ].join(' • '),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colors.textMuted),
                        ),
                      ],
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: product.available
                              ? () => _placeMedicationOrder(
                                  l10n: l10n,
                                  isMyanmar: isMyanmar,
                                  shop: shop,
                                  product: product,
                                )
                              : null,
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
        ),
      ),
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

    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Card(
              child: ExpansionTile(
                leading: const Icon(Icons.settings_outlined),
                title: Text(
                  Localizations.localeOf(context).languageCode == 'my'
                      ? 'အကောင့်၊ တည်နေရာနှင့် ချိတ်ဆက်မှု'
                      : 'Account, location and sync',
                ),
                children: [
                  Padding(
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.recoveryCodeLabel,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium
                                            ?.copyWith(
                                              color: colors.brandPrimary,
                                            ),
                                      ),
                                      Text(
                                        code,
                                        key: const Key('recovery_code_value'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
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
                                      SnackBar(
                                        content: Text(l10n.codeCopiedMessage),
                                      ),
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
                                textCapitalization:
                                    TextCapitalization.characters,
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
                                              syncActionControllerProvider
                                                  .notifier,
                                            )
                                            .syncNow();
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              ref
                                                      .read(
                                                        syncActionControllerProvider,
                                                      )
                                                      .hasError
                                                  ? l10n.syncFailedMessage
                                                  : l10n.syncCompletedMessage(
                                                      synced,
                                                    ),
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
                                    .read(
                                      farmLocationControllerProvider.notifier,
                                    )
                                    .reopenSetup();
                                if (!mounted) return;
                                setState(() => _selectedIndex = 0);
                              },
                              icon: const Icon(
                                Icons.edit_location_alt,
                                size: 18,
                              ),
                              label: Text(l10n.changeLocationButton),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      body: const ObservationsScreen(showAppBar: false),
    );
  }
}
