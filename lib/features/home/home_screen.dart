import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/location/device_location_service.dart';
import '../../core/services/location/location_resolver.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/services/location/myanmar_locations.dart';
import '../../core/services/recovery/recovery_code_provider.dart';
import '../../core/services/sync/sync_provider.dart';
import '../../core/services/weather/weather_advice_service.dart';
import '../../core/services/weather/weather_provider.dart';
import '../../core/theme/app_theme.dart';
import '../market/market_screen.dart';
import '../shops/shops_tab.dart';
import '../shops/widgets/nearby_shops_strip.dart';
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
      final place = await ref
          .read(locationResolverProvider)
          .resolve(coords.lat, coords.lng);
      if (!mounted) return;
      await ref
          .read(farmLocationControllerProvider.notifier)
          .useGpsCoordinates(lat: coords.lat, lng: coords.lng, place: place);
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

  String _weatherLabel(AppLocalizations l10n, int code) {
    if (code >= 95) return l10n.weatherStorm;
    if (code >= 51) return l10n.weatherRain;
    if (code >= 2) return l10n.weatherCloudy;
    return l10n.weatherClear;
  }

  IconData _weatherIcon(int code) {
    if (code >= 95) return Icons.thunderstorm_outlined;
    if (code >= 51) return Icons.water_drop_outlined;
    if (code >= 2) return Icons.cloud_outlined;
    return Icons.wb_sunny_outlined;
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
    final observationsAsync = isLockedToOnboarding
        ? null
        : ref.watch(userObservationsStreamProvider);
    final pendingCount =
        observationsAsync?.value?.where((o) => o.remoteId == null).length ?? 0;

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
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        actions: [
          if (!isLockedToOnboarding &&
              pendingCount > 0 &&
              MediaQuery.sizeOf(context).width >= 380) ...[
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: colors.accentHarvestTint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off, size: 14, color: colors.accentHarvest),
                  const SizedBox(width: 4),
                  Text(
                    l10n.syncStatusPending(pendingCount),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.accentHarvest,
                      fontWeight: FontWeight.w500,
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
                isMyanmar ? 'ဘာသာစကားပြောင်းရန်' : 'Switch language',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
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
                    const ShopsTab(),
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
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('open_observations_button'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ObservationsScreen(
                            openComposerOnStart: true,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.auto_stories_outlined, size: 18),
                      label: Text(
                        isMyanmar
                            ? 'လယ်ယာမှတ်တမ်း ကြည့်ရန်'
                            : 'Open farm records',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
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
                          fontWeight: FontWeight.w600,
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
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.regionLabel),
                    items: kMyanmarRegions
                        .map(
                          (r) => DropdownMenuItem<String>(
                            value: r.id,
                            child: Text(
                              isMyanmar ? r.nameMy : r.nameEn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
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
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.townLabel),
                    items: currentRegion.towns
                        .map(
                          (t) => DropdownMenuItem<String>(
                            value: t.id,
                            child: Text(
                              isMyanmar ? t.nameMy : t.nameEn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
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
                          fontWeight: FontWeight.w600,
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
    final placeLabel = farmLocationLabel(
      locationState.location,
      isMyanmar: isMyanmar,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        _buildDiseaseHero(context, l10n, colors),
        const SizedBox(height: 14),
        Card(
          key: const Key('home_today_card'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.location_on,
                      size: 18,
                      color: colors.brandPrimary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        placeLabel,
                        key: const Key('active_location_label'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: colors.brandPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    InkWell(
                      key: const Key('weather_change_location_link'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => ref
                          .read(farmLocationControllerProvider.notifier)
                          .reopenSetup(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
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
                  data: (snap) {
                    final tips = weatherTipsFor(snap);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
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
                                      ?.copyWith(color: colors.accentHarvest),
                                ),
                              ),
                          ],
                        ),
                        if (tips.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _buildWeatherTipsHeading(context, colors),
                          const SizedBox(height: 6),
                          for (var i = 0; i < tips.length; i++) ...[
                            if (i > 0) const SizedBox(height: 6),
                            _WeatherTipRow(
                              icon: _tipIcon(tips[i].tone),
                              color: _tipColor(context, tips[i].tone),
                              text: isMyanmar ? tips[i].my : tips[i].en,
                            ),
                          ],
                        ],
                      ],
                    );
                  },
                  loading: () => const SizedBox(
                    height: 44,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: 120,
                        child: LinearProgressIndicator(minHeight: 3),
                      ),
                    ),
                  ),
                  error: (_, _) => Column(
                    key: const Key('weather_neutral_tip'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildWeatherTipsHeading(context, colors),
                      const SizedBox(height: 6),
                      _WeatherTipRow(
                        icon: Icons.agriculture_outlined,
                        color: colors.brandPrimary,
                        text: isMyanmar
                            ? kNeutralWeatherTip.my
                            : kNeutralWeatherTip.en,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                NearbyShopsStrip(
                  onShopTap: (_) => setState(() => _selectedIndex = 1),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                _buildQuickActions(context, colors),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildVoiceCard(context, l10n, colors, isMyanmar),
      ],
    );
  }

  Widget _buildDiseaseHero(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
  ) {
    return Card(
      key: const Key('home_disease_hero'),
      clipBehavior: Clip.antiAlias,
      color: colors.accentInfoTint.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: colors.accentInfo.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: colors.accentInfo,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.biotech_outlined,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.diseaseTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.tr(
                          'Take a photo of a sick leaf or stem. Get care steps and product advice.',
                          'နာနေသော အရွက် သို့မဟုတ် ပင်စည်ကို ဓာတ်ပုံရိုက်ပါ။ ပြုစုနည်းနှင့် ဆေးဝါးအကြံဉာဏ် ရယူပါ။',
                        ),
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
              height: 58,
              child: FilledButton.icon(
                key: const Key('disease_scan_button'),
                onPressed: () => context.pushNamed('disease'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accentInfo,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(58),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.camera_alt_outlined, size: 24),
                label: Text(
                  context.tr('Scan crop disease', 'သီးနှံရောဂါ စစ်ဆေးမည်'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeatherTipsHeading(BuildContext context, AppColors colors) {
    return Row(
      key: const Key('weather_tips_heading'),
      children: [
        Icon(Icons.task_alt_rounded, size: 17, color: colors.accentInfo),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            context.tr('What to do now', 'ယခု လုပ်ဆောင်ရန်'),
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: colors.textMain),
          ),
        ),
      ],
    );
  }

  IconData _tipIcon(WeatherTipTone tone) {
    return switch (tone) {
      WeatherTipTone.storm => Icons.thunderstorm_outlined,
      WeatherTipTone.rain => Icons.umbrella_outlined,
      WeatherTipTone.heat || WeatherTipTone.clear => Icons.wb_sunny_outlined,
      WeatherTipTone.cloudy => Icons.cloud_outlined,
      WeatherTipTone.watch => Icons.visibility_outlined,
    };
  }

  Color _tipColor(BuildContext context, WeatherTipTone tone) {
    final colors = context.appColors;
    return switch (tone) {
      WeatherTipTone.storm => Theme.of(context).colorScheme.error,
      WeatherTipTone.rain ||
      WeatherTipTone.cloudy ||
      WeatherTipTone.watch => colors.accentInfo,
      WeatherTipTone.heat => colors.accentHarvest,
      WeatherTipTone.clear => colors.brandPrimary,
    };
  }

  Widget _buildQuickActions(BuildContext context, AppColors colors) {
    final actions = [
      _QuickAction(
        actionKey: const Key('quick_buy_inputs_button'),
        icon: Icons.shopping_basket_outlined,
        label: context.tr('Buy inputs', 'အသုံးအဆောင်ဝယ်ရန်'),
        foreground: colors.brandPrimary,
        background: colors.brandTint,
        onTap: () => setState(() => _selectedIndex = 1),
      ),
      _QuickAction(
        actionKey: const Key('quick_sell_produce_button'),
        icon: Icons.sell_outlined,
        label: context.tr('Sell produce', 'သီးနှံရောင်းရန်'),
        foreground: colors.accentHarvest,
        background: colors.accentHarvestTint,
        onTap: () => setState(() => _selectedIndex = 2),
      ),
      _QuickAction(
        actionKey: const Key('quick_records_button'),
        icon: Icons.inventory_2_outlined,
        label: context.tr('Records', 'မှတ်တမ်းများ'),
        foreground: colors.brandPrimary,
        background: colors.brandTint,
        onTap: () => setState(() => _selectedIndex = 3),
      ),
    ];

    return Row(
      children: [
        Expanded(child: actions[0]),
        const SizedBox(width: 8),
        Expanded(child: actions[1]),
        const SizedBox(width: 8),
        Expanded(child: actions[2]),
      ],
    );
  }

  Widget _buildVoiceCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Consumer(
          builder: (context, ref, _) {
            final voiceState = ref.watch(voiceAssistantControllerProvider);
            final isInitializing =
                voiceState.phase == VoiceAssistantPhase.initializing;
            final isListening =
                voiceState.phase == VoiceAssistantPhase.listening;
            final isThinking = voiceState.phase == VoiceAssistantPhase.thinking;
            final isSpeaking = voiceState.phase == VoiceAssistantPhase.speaking;
            final isBusy =
                isInitializing || isListening || isThinking || isSpeaking;
            final turn = voiceState.currentTurn;
            final statusText = isInitializing
                ? (isMyanmar
                      ? 'အသံအကူအညီ ပြင်ဆင်နေသည်…'
                      : 'Preparing voice assistant…')
                : isListening
                ? l10n.voiceListeningLabel
                : isSpeaking
                ? l10n.voiceSpeakingLabel
                : l10n.voicePromptHint;

            return Column(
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
                            statusText,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (isInitializing) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      value: voiceState.isDownloading
                          ? (voiceState.downloadTotalBytes > 0
                                ? (voiceState.downloadedBytes /
                                          voiceState.downloadTotalBytes)
                                      .clamp(0.0, 1.0)
                                : null)
                          : (voiceState.initProgress > 0
                                ? voiceState.initProgress.clamp(0.0, 1.0)
                                : null),
                      backgroundColor: colors.brandTint,
                      color: colors.brandPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    voiceState.isDownloading
                        ? (isMyanmar
                              ? 'ပထမအကြိမ် ပြင်ဆင်မှုမှာ ခဏကြာနိုင်ပါသည်။ အင်တာနက်ကို ဖွင့်ထားပါ။'
                              : 'First-time setup may take a few minutes. Keep your connection on.')
                        : voiceState.initProgress < 0.3
                        ? l10n.voiceInitAsr
                        : voiceState.initProgress < 0.6
                        ? l10n.voiceInitLlm
                        : l10n.voiceInitTts,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.textMuted),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  height: 58,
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
                              .read(voiceAssistantControllerProvider.notifier)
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
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (turn != null && turn.answer.isNotEmpty) ...[
                  const SizedBox(height: 12),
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
                                ?.copyWith(color: colors.textMuted),
                          ),
                        if (turn.question.isNotEmpty) const SizedBox(height: 4),
                        Text(
                          turn.answer,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 8),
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
                                              fontWeight: FontWeight.w600,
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

class _WeatherTipRow extends StatelessWidget {
  const _WeatherTipRow({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.bgPage,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textMain,
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.foreground,
    required this.background,
    required this.onTap,
  });

  final Key actionKey;
  final IconData icon;
  final String label;
  final Color foreground;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: actionKey,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 78),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 24, color: foreground),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w500,
                    fontSize: 12.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
