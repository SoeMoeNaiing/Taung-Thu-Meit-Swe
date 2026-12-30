import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/services/backend/announcements_repository.dart';
import '../../core/services/backend/public_api_models.dart';
import '../../core/services/disease/scan_session_controller.dart';
import '../../core/services/location/device_location_service.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/services/location/location_resolver.dart';
import '../../core/services/location/myanmar_locations.dart';
import '../../core/services/sync/pending_sync_provider.dart';
import '../../core/services/weather/weather_advice_service.dart';
import '../../core/services/weather/weather_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/farm_ui_kit.dart';
import '../announcements/announcements_screen.dart';
import '../disease/scan_progress_card.dart';
import '../market/market_screen.dart';
import '../shops/shops_tab.dart';
import '../shops/widgets/nearby_shops_strip.dart';
import '../voice/widgets/offline_download_resource.dart';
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
  final List<int> _tabHistory = <int>[];
  final PageController _pageController = PageController();
  final ValueNotifier<double> _pagePosition = ValueNotifier<double>(0);
  int _programmaticPageAnimations = 0;
  bool _isDockDragging = false;
  final ValueNotifier<bool> _dockDragging = ValueNotifier<bool>(false);
  int _navDragStartIndex = 0;
  double _navDragStartPosition = 0;
  double _navDragStartX = 0;
  double? _navDragPosition;
  int _lastNavTarget = 0;
  DateTime? _lastExitBackAt;
  bool _locationSetupWasCompleted = false;
  bool _topBarVisible = true;
  bool _heroBehindStatusBar = true;
  double _scrollAccumulator = 0;
  final GlobalKey _heroMeasureKey = GlobalKey();

  // First-time / offline location picker state
  String _selectedRegionId = kMyanmarRegions.first.id;
  String _selectedTownId = kMyanmarRegions.first.towns.first.id;
  bool _gpsLoading = false;
  bool _gpsFallbackVisible = false;

  @override
  void initState() {
    super.initState();
    _pageController.addListener(_handlePageControllerChanged);
  }

  @override
  void dispose() {
    _pageController.removeListener(_handlePageControllerChanged);
    _pageController.dispose();
    _pagePosition.dispose();
    _dockDragging.dispose();
    super.dispose();
  }

  void _handlePageControllerChanged() {
    if (!_pageController.hasClients) return;
    final page = _pageController.page;
    if (page == null) return;
    final clamped = page.clamp(0.0, 3.0);
    if ((clamped - _pagePosition.value).abs() > 0.0005) {
      _pagePosition.value = clamped;
    }
  }

  void _pushTabHistory(int index) {
    _tabHistory.add(index);
    if (_tabHistory.length > 16) {
      _tabHistory.removeAt(0);
    }
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    setState(() {
      _pushTabHistory(_selectedIndex);
      _selectedIndex = index;
      _topBarVisible = true;
      _scrollAccumulator = 0;
    });
    _animateToPage(index);
  }

  void _animateToPage(int index) {
    if (!_pageController.hasClients) {
      _pagePosition.value = index.toDouble();
      return;
    }
    unawaited(_runPageAnimation(index));
  }

  Future<void> _runPageAnimation(int index) async {
    _programmaticPageAnimations++;
    try {
      await _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {
      // A route change or shell rebuild can cancel an in-flight animation.
    } finally {
      _programmaticPageAnimations--;
    }
  }

  void _handlePageChanged(int index) {
    if (_programmaticPageAnimations > 0 || _isDockDragging) return;
    if (index == _selectedIndex) return;
    setState(() {
      _pushTabHistory(_selectedIndex);
      _selectedIndex = index;
      _topBarVisible = true;
      _scrollAccumulator = 0;
    });
  }

  void _handleNavDragStart(DragStartDetails details) {
    _isDockDragging = true;
    _dockDragging.value = true;
    _navDragStartIndex = _selectedIndex;
    _navDragStartPosition = _pagePosition.value.clamp(0.0, 3.0);
    _navDragStartX = details.localPosition.dx;
    _navDragPosition = _navDragStartPosition;
    _lastNavTarget = _selectedIndex;
  }

  void _handleNavDragUpdate(DragUpdateDetails details, double slotWidth) {
    if (!_isDockDragging || slotWidth <= 0) return;
    final dx = details.localPosition.dx - _navDragStartX;
    final position = (_navDragStartPosition + dx / slotWidth).clamp(0.0, 3.0);
    _navDragPosition = position;
    _pagePosition.value = position;
    final liveTarget = position.round().clamp(0, 3);
    if (liveTarget != _lastNavTarget) {
      _lastNavTarget = liveTarget;
      HapticFeedback.selectionClick();
      if (mounted && liveTarget != _selectedIndex) {
        setState(() => _selectedIndex = liveTarget);
      }
    }
    if (_pageController.hasClients) {
      final viewport = _pageController.position.viewportDimension;
      _pageController.jumpTo(position * viewport);
    }
  }

  void _handleNavDragEnd(DragEndDetails details, double slotWidth) {
    if (!_isDockDragging) return;
    final position = _navDragPosition ?? _pagePosition.value;
    var target = position.round().clamp(0, 3);
    final velocity = details.primaryVelocity ?? 0;
    if (slotWidth > 0 && velocity.abs() > 650) {
      final direction = velocity > 0 ? 1 : -1;
      final moved = position - _navDragStartPosition;
      if (moved.sign == direction && (target - _navDragStartIndex).abs() < 1) {
        final next = (_navDragStartIndex + direction).clamp(0, 3);
        if (next != _navDragStartIndex) target = next;
      }
    }
    _finishNavDrag(target);
  }

  void _handleNavDragCancel() {
    if (!_isDockDragging) return;
    _finishNavDrag(_navDragStartIndex);
  }

  void _finishNavDrag(int target) {
    final start = _navDragStartIndex;
    _isDockDragging = false;
    _dockDragging.value = false;
    _navDragPosition = null;
    if (target != start) {
      HapticFeedback.selectionClick();
    }
    setState(() {
      if (target != start) {
        _pushTabHistory(start);
      }
      _selectedIndex = target;
      _topBarVisible = true;
      _scrollAccumulator = 0;
    });
    _animateToPage(target);
  }

  void _setTopBarVisible(bool visible) {
    if (!mounted || _topBarVisible == visible) return;
    setState(() {
      _topBarVisible = visible;
      _scrollAccumulator = 0;
    });
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    // Only Home carries the floating top bar; it hides while scrolling down
    // and returns on scroll up or near the top.
    if (_selectedIndex != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _scrollAccumulator = 0;
    }
    if (notification is ScrollUpdateNotification) {
      final pixels = notification.metrics.pixels;
      final heroBox = _heroMeasureKey.currentContext?.findRenderObject();
      final statusTop = MediaQuery.paddingOf(context).top;
      final heroBehindStatusBar =
          heroBox is! RenderBox || pixels <= heroBox.size.height - statusTop;
      if (heroBehindStatusBar != _heroBehindStatusBar) {
        setState(() => _heroBehindStatusBar = heroBehindStatusBar);
      }
      final delta = notification.scrollDelta ?? 0;
      if (pixels <= 12) {
        _setTopBarVisible(true);
        _scrollAccumulator = 0;
      } else if (delta < -6) {
        _setTopBarVisible(true);
        _scrollAccumulator = 0;
      } else if (delta > 0) {
        _scrollAccumulator += delta;
        if (_scrollAccumulator > 28 && _topBarVisible) {
          _setTopBarVisible(false);
        }
      }
    }
    return false;
  }

  void _handleBack(bool didPop, Object? result) {
    if (didPop) return;
    if (_tabHistory.isNotEmpty) {
      final target = _tabHistory.removeLast();
      setState(() {
        _selectedIndex = target;
        _topBarVisible = true;
        _scrollAccumulator = 0;
      });
      _animateToPage(target);
      return;
    }
    if (_selectedIndex != 0) {
      setState(() {
        _selectedIndex = 0;
        _topBarVisible = true;
        _scrollAccumulator = 0;
      });
      _animateToPage(0);
      return;
    }
    final now = DateTime.now();
    if (_lastExitBackAt == null ||
        now.difference(_lastExitBackAt!) > const Duration(seconds: 2)) {
      _lastExitBackAt = now;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            key: const Key('home_exit_hint'),
            duration: const Duration(seconds: 2),
            content: Text(
              context.tr(
                'Press back again to exit',
                'ထွက်ရန် နောက်တစ်ကြိမ် နှိပ်ပါ',
              ),
            ),
          ),
        );
      return;
    }
    _lastExitBackAt = null;
    SystemNavigator.pop();
  }

  Future<void> _cancelLocationSetup() async {
    await ref
        .read(farmLocationControllerProvider.notifier)
        .markOnboardingCompleteWithoutChange(sync: false);
    if (!mounted) return;
    setState(() => _locationSetupWasCompleted = false);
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

  Widget _buildTopBar(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar,
    bool isLockedToOnboarding,
    int pendingCount, {
    required bool compact,
    required bool showPendingBadge,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ribbonTint = Color.lerp(
      colors.glassSurface,
      colors.leafMist50,
      isDark ? 0.34 : 0.42,
    )!;
    final ribbonBorder = Color.lerp(
      colors.glassBorder,
      colors.brandStrong,
      isDark ? 0.28 : 0.22,
    )!;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        child: FarmGlassSurface(
          key: const Key('home_top_bar'),
          radius: 22,
          blur: 14,
          tintColor: ribbonTint,
          borderColor: ribbonBorder,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: 6,
          ),
          child: SizedBox(
            height: 44,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  key: const Key('home_brand_medallion'),
                  width: 38,
                  height: 38,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(
                          colors.bgSurface,
                          colors.brandPrimary,
                          isDark ? 0.35 : 0.55,
                        )!,
                        colors.brandPrimary,
                      ],
                    ),
                    border: Border.all(
                      color: colors.brandStrong.withValues(
                        alpha: isDark ? 0.35 : 0.28,
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadowSoft,
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/farmer.png',
                      key: const Key('home_brand_logo'),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                SizedBox(width: compact ? 6 : 9),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.appTitle,
                      key: const Key('home_app_title'),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.start,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colors.textMain,
                        fontSize: compact ? 14.5 : 16,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: compact ? 4 : 6),
                if (!isLockedToOnboarding &&
                    pendingCount > 0 &&
                    showPendingBadge) ...[
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: colors.accentHarvestTint,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: colors.accentHarvest.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 14,
                          color: colors.accentHarvest,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          l10n.syncStatusPending(pendingCount),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.accentHarvest,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                FarmLanguageToggle(
                  key: const Key('locale_toggle_button'),
                  localeCode: isMyanmar ? 'my' : 'en',
                  width: compact ? 88 : 100,
                  height: 44,
                  onChanged: (code) => ref
                      .read(localeControllerProvider.notifier)
                      .setLocale(Locale(code)),
                ),
                const SizedBox(width: 3),
                IconButton(
                  key: const Key('settings_button'),
                  tooltip: l10n.settingsTitle,
                  constraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 44,
                  ),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    backgroundColor: Color.lerp(
                      colors.bgSurface,
                      colors.brandPrimary,
                      isDark ? 0.24 : 0.52,
                    ),
                    foregroundColor: colors.brandStrong,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: BorderSide(
                        color: colors.brandStrong.withValues(
                          alpha: isDark ? 0.22 : 0.16,
                        ),
                      ),
                    ),
                  ),
                  onPressed: () => context.pushNamed('settings'),
                  icon: Icon(
                    Icons.settings_outlined,
                    size: 21,
                    color: colors.brandStrong,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNav(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar,
    int pendingCount,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final indicatorTint = Color.lerp(
      colors.glassSurface,
      colors.brandTint,
      isDark ? 0.55 : 0.62,
    )!;
    final indicatorBorder = colors.brandStrong.withValues(
      alpha: isDark ? 0.30 : 0.18,
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: FarmGlassSurface(
        key: const Key('farm_bottom_nav'),
        radius: 24,
        blur: 16,
        padding: const EdgeInsets.all(3),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final slotWidth = constraints.maxWidth / 4;
            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragStart: _handleNavDragStart,
              onHorizontalDragUpdate: (details) =>
                  _handleNavDragUpdate(details, slotWidth),
              onHorizontalDragEnd: (details) =>
                  _handleNavDragEnd(details, slotWidth),
              onHorizontalDragCancel: _handleNavDragCancel,
              child: Stack(
                alignment: Alignment.topLeft,
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: LayoutBuilder(
                        builder: (context, layerConstraints) {
                          final width = layerConstraints.maxWidth;
                          final slot = width / 4;
                          return ValueListenableBuilder<double>(
                            valueListenable: _pagePosition,
                            builder: (context, page, _) {
                              final position = page.clamp(0.0, 3.0);
                              return ValueListenableBuilder<bool>(
                                valueListenable: _dockDragging,
                                builder: (context, dragging, _) {
                                  final activeTint = dragging
                                      ? Color.lerp(
                                          indicatorTint,
                                          colors.brandPrimary,
                                          isDark ? 0.16 : 0.10,
                                        )!
                                      : indicatorTint;
                                  return Stack(
                                    children: [
                                      Positioned(
                                        left: position * slot,
                                        top: 0,
                                        width: slot,
                                        height: 68,
                                        child: AnimatedScale(
                                          scale: dragging ? 1.045 : 1.0,
                                          duration: const Duration(
                                            milliseconds: 140,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          child: FarmGlassSurface(
                                            key: const Key(
                                              'farm_bottom_nav_indicator',
                                            ),
                                            radius: 20,
                                            blur: 8,
                                            padding: EdgeInsets.zero,
                                            shadow: false,
                                            tintColor: activeTint,
                                            borderColor: indicatorBorder,
                                            child: const SizedBox.expand(),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                  NavigationBar(
                    selectedIndex: _selectedIndex,
                    height: 68,
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    surfaceTintColor: Colors.transparent,
                    indicatorColor: Colors.transparent,
                    overlayColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    onDestinationSelected: _selectTab,
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.home_outlined),
                        selectedIcon: Icon(
                          Icons.home_rounded,
                          color: colors.brandStrong,
                        ),
                        label: l10n.navAssistant,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.storefront_outlined),
                        selectedIcon: Icon(
                          Icons.storefront,
                          color: colors.brandStrong,
                        ),
                        label: l10n.navShops,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.shopping_basket_outlined),
                        selectedIcon: Icon(
                          Icons.shopping_basket,
                          color: colors.brandStrong,
                        ),
                        label: isMyanmar ? 'ဈေးကွက်' : 'Market',
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: pendingCount > 0,
                          smallSize: 8,
                          backgroundColor: colors.accentHarvest,
                          child: const Icon(Icons.inventory_2_outlined),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: pendingCount > 0,
                          smallSize: 8,
                          backgroundColor: colors.accentHarvest,
                          child: Icon(
                            Icons.inventory_2,
                            color: colors.brandStrong,
                          ),
                        ),
                        label: l10n.navRecords,
                      ),
                    ],
                  ),
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < 4; i++)
                            Expanded(
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  key: Key('farm_bottom_nav_slot_$i'),
                                  onTap: () => _selectTab(i),
                                  borderRadius: BorderRadius.circular(20),
                                  overlayColor: WidgetStateProperty.resolveWith(
                                    (states) {
                                      if (states.contains(
                                            WidgetState.pressed,
                                          ) ||
                                          states.contains(
                                            WidgetState.hovered,
                                          ) ||
                                          states.contains(
                                            WidgetState.focused,
                                          )) {
                                        return colors.brandStrong.withValues(
                                          alpha: isDark ? 0.16 : 0.09,
                                        );
                                      }
                                      return null;
                                    },
                                  ),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildGlassRail(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar,
    double topInset,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12, topInset, 0, 12),
      child: FarmGlassSurface(
        key: const Key('farm_rail_nav'),
        radius: 24,
        blur: 14,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: NavigationRail(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _selectTab,
          labelType: NavigationRailLabelType.all,
          backgroundColor: Colors.transparent,
          indicatorColor: colors.brandTint,
          destinations: [
            NavigationRailDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: colors.brandStrong),
              label: Text(l10n.navAssistant),
            ),
            NavigationRailDestination(
              icon: const Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront, color: colors.brandStrong),
              label: Text(l10n.navShops),
            ),
            NavigationRailDestination(
              icon: const Icon(Icons.shopping_basket_outlined),
              selectedIcon: Icon(
                Icons.shopping_basket,
                color: colors.brandStrong,
              ),
              label: Text(isMyanmar ? 'ဈေးကွက်' : 'Market'),
            ),
            NavigationRailDestination(
              icon: const Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2, color: colors.brandStrong),
              label: Text(l10n.navRecords),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;
    ref.listen(farmLocationControllerProvider, (previous, next) {
      if (previous?.hasCompletedOnboarding == true &&
          !next.hasCompletedOnboarding) {
        _locationSetupWasCompleted = true;
      }
    });
    final locale = ref.watch(localeControllerProvider);
    final isMyanmar = locale.languageCode == 'my';
    final locationState = ref.watch(farmLocationControllerProvider);
    final isLockedToOnboarding = !locationState.hasCompletedOnboarding;
    final observationsAsync = isLockedToOnboarding
        ? null
        : ref.watch(userObservationsStreamProvider);
    final extraPendingAsync = isLockedToOnboarding
        ? null
        : ref.watch(extraPendingSyncCountProvider);
    final pendingCount =
        (observationsAsync?.value?.where((o) => o.remoteId == null).length ??
            0) +
        (extraPendingAsync?.value ?? 0);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final useRail = screenWidth >= 760 && !isLockedToOnboarding;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final useHeroStatusIcons =
        !isLockedToOnboarding && _selectedIndex == 0 && _heroBehindStatusBar;
    final statusOverlayStyle =
        (isDark || useHeroStatusIcons
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: colors.bgPage,
              systemNavigationBarIconBrightness: isDark
                  ? Brightness.light
                  : Brightness.dark,
            );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: statusOverlayStyle,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: _handleBack,
        child: Scaffold(
          extendBody: true,
          body: FarmAmbientBackground(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final useRailLayout =
                    constraints.maxWidth >= 760 && !isLockedToOnboarding;
                final statusTop = MediaQuery.paddingOf(context).top;
                final topBarInset = statusTop + 68;
                final tabTopInset = statusTop + 12;
                final shopsTopInset = statusTop + 8;
                final bottomInset = useRailLayout ? 24.0 : 96.0;
                final showTopBar = isLockedToOnboarding || _selectedIndex == 0;
                final topBar = showTopBar
                    ? _buildTopBar(
                        context,
                        l10n,
                        colors,
                        isMyanmar,
                        isLockedToOnboarding,
                        pendingCount,
                        compact: constraints.maxWidth < 480,
                        showPendingBadge: constraints.maxWidth >= 600,
                      )
                    : null;

                Widget shellContent;
                if (isLockedToOnboarding) {
                  shellContent = Padding(
                    padding: EdgeInsets.only(top: topBarInset),
                    child: _buildRequiredLocationGate(
                      context,
                      l10n,
                      colors,
                      isMyanmar,
                      canCancel: _locationSetupWasCompleted,
                    ),
                  );
                } else {
                  final pages = <Widget>[
                    NotificationListener<ScrollNotification>(
                      onNotification: _handleScrollNotification,
                      child: _buildAssistantFrontScreen(
                        context,
                        l10n,
                        colors,
                        isMyanmar,
                        locationState,
                        topInset: topBarInset,
                        bottomInset: bottomInset,
                      ),
                    ),
                    ShopsTab(topInset: shopsTopInset, bottomInset: bottomInset),
                    MarketScreen(
                      topInset: tabTopInset,
                      bottomInset: bottomInset,
                    ),
                    DefaultTabController(
                      length: 2,
                      child: Column(
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: tabTopInset),
                            child: TabBar(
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
                          ),
                          Expanded(
                            child: TabBarView(
                              children: [
                                MarketScreen(
                                  onlyMine: true,
                                  bottomInset: bottomInset,
                                ),
                                ObservationsScreen(
                                  showAppBar: false,
                                  bottomInset: bottomInset,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ];
                  final tabs = PageView(
                    key: const Key('home_tab_pager'),
                    controller: _pageController,
                    onPageChanged: _handlePageChanged,
                    physics: const PageScrollPhysics(),
                    children: [
                      for (var index = 0; index < pages.length; index++)
                        _KeepAliveTabPage(
                          key: ValueKey<String>('home_tab_page_$index'),
                          active: _selectedIndex == index,
                          child: pages[index],
                        ),
                    ],
                  );
                  if (!useRailLayout) {
                    shellContent = tabs;
                  } else {
                    shellContent = Row(
                      children: [
                        _buildGlassRail(
                          context,
                          l10n,
                          colors,
                          isMyanmar,
                          _selectedIndex == 0 ? topBarInset : tabTopInset,
                        ),
                        VerticalDivider(width: 1, color: colors.borderSubtle),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1100),
                              child: tabs,
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                }

                return Stack(
                  children: [
                    Positioned.fill(child: shellContent),
                    if (topBar != null)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: AnimatedSlide(
                          offset: _topBarVisible
                              ? Offset.zero
                              : const Offset(0, -1.4),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: IgnorePointer(
                            ignoring: !_topBarVisible,
                            child: ExcludeSemantics(
                              excluding: !_topBarVisible,
                              child: topBar,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          bottomNavigationBar: isLockedToOnboarding || useRail
              ? null
              : _buildBottomNav(context, l10n, colors, isMyanmar, pendingCount),
        ),
      ),
    );
  }

  Widget _buildRequiredLocationGate(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar, {
    bool canCancel = false,
  }) {
    final currentRegion = regionById(_selectedRegionId);
    final currentTown = townById(currentRegion, _selectedTownId);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: FarmCard(
            key: const Key('required_location_gate'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (canCancel)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('cancel_location_setup_button'),
                      onPressed: _cancelLocationSetup,
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: Text(context.tr('Back', 'နောက်သို့')),
                    ),
                  ),
                Image.asset('assets/farmer.png', height: 104),
                const SizedBox(height: 16),
                Row(
                  children: [
                    FarmIconBadge(
                      icon: Icons.location_on_outlined,
                      size: 40,
                      iconSize: 22,
                      radius: 12,
                      foreground: colors.brandStrong,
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
                        builder: (_) =>
                            const ObservationsScreen(openComposerOnStart: true),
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
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.onBrand,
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
                FarmActionButton(
                  buttonKey: const Key('save_manual_location_button'),
                  label: l10n.saveLocationButton,
                  icon: Icons.check_circle_outline,
                  variant: FarmButtonVariant.primary,
                  height: 54,
                  labelStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  onPressed: _saveManualLocation,
                ),
              ],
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
    FarmLocationState locationState, {
    required double topInset,
    required double bottomInset,
  }) {
    final weatherAsync = ref.watch(currentWeatherProvider);
    final placeLabel = farmLocationLabel(
      locationState.location,
      isMyanmar: isMyanmar,
    );
    // Announcements are best-effort: show cached/fetched active notices only
    // when they match this farm's location. Never block Home on the network.
    final announcementsAsync = ref.watch(announcementsProvider);
    final announcementsRepository = ref.watch(announcementsRepositoryProvider);
    final locationCandidates = announcementLocationCandidates(
      locationState.location,
    );
    final announcements =
        (announcementsAsync.asData?.value ??
                announcementsRepository.cachedActive())
            .where((a) => a.matchesLocation(locationCandidates))
            .toList(growable: false);
    final scanSession = ref.watch(scanSessionControllerProvider);

    return ListView(
      padding: EdgeInsets.only(bottom: bottomInset),
      children: [
        SizedBox(
          key: _heroMeasureKey,
          child: _buildDiseaseHero(context, l10n, colors, topInset: topInset),
        ),
        if (scanSession.isRunning) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ScanProgressCard(
              key: const Key('home_active_scan_banner'),
              keyPrefix: 'home_scan_progress',
              state: scanSession,
              compact: true,
              onView: () => context.pushNamed('disease'),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FarmGlassSurface(
                key: const Key('home_today_card'),
                padding: EdgeInsets.zero,
                radius: FarmLayout.radiusHero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      decoration: BoxDecoration(
                        color: colors.leafMist50.withValues(alpha: 0.56),
                        border: Border(
                          bottom: BorderSide(
                            color: colors.glassBorder,
                            width: 1,
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          FarmIconBadge(
                            icon: Icons.location_on,
                            size: 28,
                            iconSize: 15,
                            radius: 9,
                            background: colors.brandTint,
                            foreground: colors.brandStrong,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              placeLabel,
                              key: const Key('active_location_label'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: colors.textMain,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Material(
                            color: colors.bgSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(color: colors.borderSubtle),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: const Key('weather_change_location_link'),
                              onTap: () => ref
                                  .read(farmLocationControllerProvider.notifier)
                                  .reopenSetup(),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        l10n.changeLocationButton,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: colors.brandStrong,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12.5,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          weatherAsync.when(
                            data: (snap) {
                              final tips = weatherTipsFor(snap);
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      FarmIconBadge(
                                        icon: _weatherIcon(snap.weatherCode),
                                        size: 38,
                                        iconSize: 20,
                                        radius: 11,
                                        foreground: colors.accentInfo,
                                        background: colors.accentInfoTint,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${snap.temperatureCelsius.toStringAsFixed(1)} °C',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge
                                                  ?.copyWith(
                                                    color: colors.textMain,
                                                    fontSize: 19,
                                                  ),
                                            ),
                                            Text(
                                              _weatherLabel(
                                                l10n,
                                                snap.weatherCode,
                                              ),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: colors.textMuted,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (snap.isFromCache)
                                        FarmPill(
                                          label: l10n.weatherCachedBadge,
                                          foreground: colors.accentHarvest,
                                          background: colors.accentHarvestTint,
                                        ),
                                    ],
                                  ),
                                  if (tips.isNotEmpty) ...[
                                    const SizedBox(height: 16),
                                    _buildWeatherTipsHeading(context, colors),
                                    const SizedBox(height: 8),
                                    for (var i = 0; i < tips.length; i++) ...[
                                      if (i > 0) const SizedBox(height: 8),
                                      _WeatherTipRow(
                                        icon: _tipIcon(tips[i].tone),
                                        color: _tipColor(context, tips[i].tone),
                                        text: isMyanmar
                                            ? tips[i].my
                                            : tips[i].en,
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
                                  color: colors.brandStrong,
                                  text: isMyanmar
                                      ? kNeutralWeatherTip.my
                                      : kNeutralWeatherTip.en,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          NearbyShopsStrip(onShopTap: (_) => _selectTab(1)),
                          const SizedBox(height: 16),
                          _buildQuickActions(context, colors),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (announcements.isNotEmpty) ...[
                const SizedBox(height: 16),
                _buildAnnouncementsCard(
                  context,
                  colors,
                  isMyanmar,
                  announcements,
                ),
              ],
              const SizedBox(height: 16),
              _buildVoiceCard(context, l10n, colors, isMyanmar),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDiseaseHero(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors, {
    required double topInset,
  }) {
    return FarmFullBleedHero(
      key: const Key('home_disease_hero'),
      icon: Icons.biotech_outlined,
      title: l10n.diseaseTitle,
      subtitle: context.tr(
        'Take a photo of a sick leaf. See what to do next.',
        'နာနေသော အရွက်ကို ဓာတ်ပုံရိုက်ပါ။ နောက်ဘာလုပ်ရမလဲ ကြည့်ပါ။',
      ),
      topPadding: topInset + 24,
      action: FarmActionButton(
        buttonKey: const Key('disease_scan_button'),
        label: context.tr('Scan a leaf', 'အရွက်စစ်ဆေးမည်'),
        icon: Icons.camera_alt_outlined,
        height: 56,
        background: colors.onHero,
        foreground: colors.heroStart,
        labelStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        onPressed: () => context.pushNamed('disease'),
      ),
    );
  }

  Widget _buildAnnouncementsCard(
    BuildContext context,
    AppColors colors,
    bool isMyanmar,
    List<Announcement> announcements,
  ) {
    final latest = announcements.first;
    final publish = latest.publishAt?.toLocal();
    final dateLabel = publish == null
        ? null
        : MaterialLocalizations.of(context).formatMediumDate(publish);
    final countLabel = announcements.length == 1
        ? context.tr('1 notice', 'ကြေညာချက် 1 ခု')
        : context.tr(
            '${announcements.length} notices',
            'ကြေညာချက် ${announcements.length} ခု',
          );
    return FarmGlassSurface(
      key: const Key('home_announcements_card'),
      padding: const EdgeInsets.all(16),
      radius: FarmLayout.radiusHero,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AnnouncementsScreen()),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FarmIconBadge(
                icon: Icons.campaign_rounded,
                size: 40,
                iconSize: 21,
                radius: 12,
                background: colors.accentHarvestTint,
                foreground: colors.accentHarvest,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Official announcement', 'တရားဝင် ကြေညာချက်'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.accentHarvest,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      latest.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.textMain,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FarmPill(
                label: countLabel,
                foreground: colors.brandStrong,
                background: colors.brandTint,
              ),
            ],
          ),
          if (latest.body.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              latest.body.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.textMain, height: 1.45),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if ((latest.category ?? '').trim().isNotEmpty)
                      FarmPill(
                        label: latest.category!.trim(),
                        foreground: colors.accentHarvest,
                        background: colors.accentHarvestTint,
                      ),
                    if (dateLabel != null)
                      Text(
                        dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: colors.textMuted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isMyanmar ? 'အားလုံးကြည့်ရန်' : 'View all',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.brandStrong,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colors.brandStrong,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeatherTipsHeading(BuildContext context, AppColors colors) {
    return FarmSectionHeader(
      key: const Key('weather_tips_heading'),
      icon: Icons.task_alt_rounded,
      title: context.tr('What to do now', 'ယခု လုပ်ဆောင်ရန်'),
      iconBackground: colors.leafMist50,
      iconColor: colors.brandStrong,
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
      WeatherTipTone.clear => colors.brandStrong,
    };
  }

  Widget _buildQuickActions(BuildContext context, AppColors colors) {
    final actions = [
      _QuickAction(
        actionKey: const Key('quick_buy_inputs_button'),
        icon: Icons.shopping_basket_outlined,
        label: context.tr('Buy supplies', 'ပစ္စည်းဝယ်ရန်'),
        foreground: colors.brandStrong,
        onTap: () => _selectTab(1),
      ),
      _QuickAction(
        actionKey: const Key('quick_sell_produce_button'),
        icon: Icons.sell_outlined,
        label: context.tr('Sell produce', 'သီးနှံရောင်းရန်'),
        foreground: colors.accentHarvest,
        onTap: () => _selectTab(2),
      ),
      _QuickAction(
        actionKey: const Key('quick_records_button'),
        icon: Icons.inventory_2_outlined,
        label: context.tr('Records', 'မှတ်တမ်းများ'),
        foreground: colors.brandStrong,
        onTap: () => _selectTab(3),
      ),
    ];

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: actions[0]),
          const SizedBox(width: 8),
          Expanded(child: actions[1]),
          const SizedBox(width: 8),
          Expanded(child: actions[2]),
        ],
      ),
    );
  }

  Widget _buildVoiceCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    bool isMyanmar,
  ) {
    return FarmGlassSurface(
      radius: FarmLayout.radiusHero,
      padding: const EdgeInsets.all(16),
      child: Consumer(
        builder: (context, ref, _) {
          final voiceState = ref.watch(voiceAssistantControllerProvider);
          final isDownloading = voiceState.isDownloading;
          final isPreparing =
              voiceState.phase == VoiceAssistantPhase.initializing &&
              !isDownloading;
          final isListening = voiceState.phase == VoiceAssistantPhase.listening;
          final isThinking = voiceState.phase == VoiceAssistantPhase.thinking;
          final isSpeaking = voiceState.phase == VoiceAssistantPhase.speaking;
          final turn = voiceState.currentTurn;
          final micEnabled = !isDownloading && !isPreparing && !isThinking;
          final statusText = isPreparing || isDownloading
              ? (isMyanmar
                    ? 'အသံအကူအညီ ပြင်ဆင်နေသည်…'
                    : 'Preparing voice help…')
              : isListening
              ? l10n.voiceListeningLabel
              : isSpeaking
              ? l10n.voiceSpeakingLabel
              : l10n.voicePromptHint;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  FarmIconBadge(
                    icon: Icons.record_voice_over,
                    size: 38,
                    iconSize: 20,
                    radius: 11,
                    foreground: colors.brandStrong,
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
              if (isPreparing) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    value: voiceState.initProgress > 0
                        ? voiceState.initProgress.clamp(0.0, 1.0)
                        : null,
                    backgroundColor: colors.brandTint,
                    color: colors.brandStrong,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  voiceState.initProgress < 0.3
                      ? l10n.voiceInitAsr
                      : voiceState.initProgress < 0.6
                      ? l10n.voiceInitLlm
                      : l10n.voiceInitTts,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.textMuted),
                ),
              ],
              const OfflineDownloadSection(),
              const SizedBox(height: 14),
              SizedBox(
                height: 56,
                child: FilledButton.icon(
                  key: const Key('voice_talker_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: isPreparing || isDownloading
                        ? colors.brandStrong.withValues(alpha: 0.5)
                        : isListening
                        ? colors.accentHarvest
                        : isSpeaking
                        ? colors.accentInfo
                        : colors.brandStrong,
                  ),
                  onPressed: micEnabled
                      ? () async {
                          final state = ref.read(
                            voiceAssistantControllerProvider,
                          );
                          if (state.phase == VoiceAssistantPhase.idle &&
                              !state.isDownloaded) {
                            final ready =
                                await ensureOfflineModelsReadyOrPrompt(
                                  context,
                                  ref,
                                );
                            if (!ready || !context.mounted) return;
                          }
                          await ref
                              .read(voiceAssistantControllerProvider.notifier)
                              .onMicButtonPressed();
                        }
                      : null,
                  icon: isThinking
                      ? const ThinkingPath()
                      : Icon(
                          isPreparing || isDownloading
                              ? Icons.hourglass_empty
                              : isListening
                              ? Icons.stop_circle
                              : isSpeaking
                              ? Icons.graphic_eq
                              : Icons.mic,
                          size: 24,
                        ),
                  label: Text(
                    isPreparing || isDownloading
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
                    color: colors.leafSurfaceAlt,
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
                                      voiceAssistantControllerProvider.notifier,
                                    )
                                    .stopSpeaking()
                              : () => ref
                                    .read(
                                      voiceAssistantControllerProvider.notifier,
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
    );
  }
}

class _KeepAliveTabPage extends StatefulWidget {
  const _KeepAliveTabPage({
    super.key,
    required this.child,
    required this.active,
  });

  final Widget child;
  final bool active;

  @override
  State<_KeepAliveTabPage> createState() => _KeepAliveTabPageState();
}

class _KeepAliveTabPageState extends State<_KeepAliveTabPage>
    with AutomaticKeepAliveClientMixin<_KeepAliveTabPage> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TickerMode(enabled: widget.active, child: widget.child);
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
    return FarmTipBanner(
      icon: icon,
      text: text,
      color: color,
      background: colors.leafSurfaceAlt,
      borderColor: colors.borderSubtle,
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.foreground,
    required this.onTap,
  });

  final Key actionKey;
  final IconData icon;
  final String label;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return FarmGlassSurface(
      key: actionKey,
      radius: 14,
      blur: 10,
      shadow: false,
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              FarmIconBadge(
                icon: icon,
                size: 30,
                iconSize: 17,
                radius: 10,
                background: foreground.withValues(alpha: 0.13),
                foreground: foreground,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.textMain,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  height: 1.22,
                  // Keep the bundled EN and MY labels on one line at 360dp;
                  // inherited label tracking otherwise pushes "Buy supplies"
                  // past the card's inner width.
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
