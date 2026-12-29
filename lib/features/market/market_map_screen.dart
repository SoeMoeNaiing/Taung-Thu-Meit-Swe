import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/location/location_resolver.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/farm_ui_kit.dart';

/// Formats the coarse uploader coordinates exactly as they are stored on a
/// listing (rounded to two decimals before upload).
String formatListingCoordinates(double latitude, double longitude) =>
    '${latitude.toStringAsFixed(2)}, ${longitude.toStringAsFixed(2)}';

bool _validMapCoordinate(double? latitude, double? longitude) {
  if (latitude == null || longitude == null) return false;
  if (!latitude.isFinite || !longitude.isFinite) return false;
  return latitude.abs() <= 90 && longitude.abs() <= 180;
}

/// Opens the uploader's approximate location in an in-app Leaflet-style map.
///
/// The map uses OpenStreetMap tiles through `flutter_map`. When tiles cannot be
/// loaded (offline or blocked network) the marker, coordinates and a clear
/// offline notice remain visible so the location is still useful.
///
/// When [originLatitude] and [originLongitude] are supplied (for example the
/// farmer's saved location when viewing a shop), the map also draws the route
/// polyline from the farm to the destination and shows the approximate
/// distance in the location sheet.
class MarketMapScreen extends StatefulWidget {
  const MarketMapScreen({
    super.key,
    required this.latitude,
    required this.longitude,
    this.title,
    this.tileProvider,
    this.originLatitude,
    this.originLongitude,
  });

  final double latitude;
  final double longitude;
  final String? title;

  /// Optional tile provider override (tests inject an offline memory tile
  /// provider so no network requests are made).
  final TileProvider? tileProvider;

  /// Optional farm origin used to draw a route to the destination.
  final double? originLatitude;
  final double? originLongitude;

  @override
  State<MarketMapScreen> createState() => _MarketMapScreenState();
}

class _MarketMapScreenState extends State<MarketMapScreen> {
  static const double _initialZoom = 15;

  late final MapController _controller;
  late final LatLng _point;
  LatLng? _origin;
  bool _tilesUnavailable = false;

  bool get _hasRoute {
    final origin = _origin;
    if (origin == null) return false;
    return origin.latitude != _point.latitude ||
        origin.longitude != _point.longitude;
  }

  double? get _distanceKm {
    final origin = _origin;
    if (origin == null) return null;
    return distanceKmBetween(
      origin.latitude,
      origin.longitude,
      _point.latitude,
      _point.longitude,
    );
  }

  CameraFit _routeCameraFit(LatLng origin) => CameraFit.bounds(
    bounds: LatLngBounds.fromPoints([origin, _point]),
    padding: const EdgeInsets.all(56),
    maxZoom: _initialZoom - 1,
  );

  @override
  void initState() {
    super.initState();
    _controller = MapController();
    _point = LatLng(widget.latitude, widget.longitude);
    if (_validMapCoordinate(widget.originLatitude, widget.originLongitude)) {
      _origin = LatLng(widget.originLatitude!, widget.originLongitude!);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _recenter() {
    final origin = _origin;
    if (origin != null && _hasRoute) {
      _controller.fitCamera(_routeCameraFit(origin));
      return;
    }
    _controller.move(_point, _initialZoom);
  }

  String _formatDistance(BuildContext context, double km) {
    if (km < 1) {
      final meters = (km * 1000).round();
      return context.tr('$meters m', 'မီတာ $meters');
    }
    final value = km >= 100 ? km.toStringAsFixed(0) : km.toStringAsFixed(1);
    return context.tr('$value km', '$value ကီလိုမီတာ');
  }

  Future<void> _copyCoordinates() async {
    final text = formatListingCoordinates(widget.latitude, widget.longitude);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    final t = context.tr;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t('Coordinates copied', 'ကိုဩဒိနိတ် ကူးယူပြီးပါပြီ')),
      ),
    );
  }

  void _onTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (_tilesUnavailable || !mounted) return;
    setState(() => _tilesUnavailable = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    final colors = context.appColors;
    final coordinates = formatListingCoordinates(
      widget.latitude,
      widget.longitude,
    );
    final title = widget.title?.trim();
    final hasOrigin = _origin != null;
    final distanceKm = _distanceKm;
    final distance = distanceKm == null
        ? null
        : _formatDistance(context, distanceKm);

    return Scaffold(
      key: const Key('market_map_screen'),
      appBar: AppBar(
        leading: Navigator.of(context).canPop() ? const FarmBackButton() : null,
        title: Text(
          hasOrigin
              ? t('Shop location', 'ဆိုင်တည်နေရာ')
              : t('Listing location', 'ကြော်ငြာတည်နေရာ'),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _controller,
                  options: MapOptions(
                    initialCenter: _point,
                    initialZoom: _initialZoom,
                    initialCameraFit: _hasRoute
                        ? _routeCameraFit(_origin!)
                        : null,
                    minZoom: 3,
                    maxZoom: 18,
                    backgroundColor: colors.leafMist50,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.taung_thu_meit_swe',
                      tileProvider: widget.tileProvider,
                      maxNativeZoom: 19,
                      errorTileCallback: _onTileError,
                    ),
                    if (_hasRoute)
                      PolylineLayer(
                        key: const ValueKey('market_map_route_polyline'),
                        polylines: [
                          Polyline(
                            points: [_origin!, _point],
                            strokeWidth: 4,
                            color: colors.brandStrong,
                            borderColor: colors.bgSurface,
                            borderStrokeWidth: 2,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        if (_hasRoute)
                          Marker(
                            key: const ValueKey('market_map_origin_marker'),
                            point: _origin!,
                            width: 52,
                            height: 52,
                            alignment: Alignment.topCenter,
                            child: _MapOriginPin(
                              background: colors.brandPrimary,
                              foreground: colors.onBrand,
                              border: colors.bgSurface,
                            ),
                          ),
                        Marker(
                          key: const ValueKey('market_map_marker'),
                          point: _point,
                          width: 56,
                          height: 56,
                          alignment: Alignment.topCenter,
                          child: _MapPin(
                            foreground: colors.heroStart,
                            background: colors.onHero,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (_tilesUnavailable)
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: _MapNotice(
                      key: const ValueKey('market_map_offline_notice'),
                      icon: Icons.cloud_off_outlined,
                      text: hasOrigin
                          ? t(
                              'Map needs internet. The shop’s saved location is still shown below.',
                              'မြေပုံအတွက် အင်တာနက်လိုအပ်သည်။ ဆိုင်၏ သိမ်းထားသော တည်နေရာကို အောက်တွင် ဆက်ပြသနေသည်။',
                            )
                          : t(
                              'Map needs internet. The seller’s saved location is still shown below.',
                              'မြေပုံအတွက် အင်တာနက်လိုအပ်သည်။ ရောင်းသူ၏ သိမ်းထားသော တည်နေရာကို အောက်တွင် ဆက်ပြသနေသည်။',
                            ),
                    ),
                  ),
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.glassSurface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.glassBorder),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text(
                          '© OpenStreetMap contributors',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: colors.textMuted, fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: _MapActionButton(
                    key: const ValueKey('market_map_recenter'),
                    tooltip: hasOrigin
                        ? t(
                            'Recenter on shop and farm',
                            'ဆိုင်နှင့် လယ်ယာသို့ ပြန်ပို့ရန်',
                          )
                        : t(
                            'Recenter on seller location',
                            'ရောင်းသူ၏ တည်နေရာသို့ ပြန်ပို့ရန်',
                          ),
                    icon: Icons.my_location_rounded,
                    onPressed: _recenter,
                  ),
                ),
              ],
            ),
          ),
          _LocationSheet(
            title: title == null || title.isEmpty ? null : title,
            caption: hasOrigin
                ? t('Shop’s saved location', 'ဆိုင်၏ သိမ်းထားသော တည်နေရာ')
                : t(
                    'Seller’s approximate location',
                    'ရောင်းသူ၏ အနီးစပ်ဆုံးတည်နေရာ',
                  ),
            coordinates: coordinates,
            distance: distance == null
                ? null
                : t(
                    'Approx. $distance from your farm',
                    'သင့်လယ်ယာမှ ခန့်မှန်း $distance',
                  ),
            onCopy: _copyCoordinates,
          ),
        ],
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({required this.foreground, required this.background});

  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Listing location marker',
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            bottom: 2,
            child: Container(
              width: 18,
              height: 6,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          Icon(
            Icons.location_pin,
            size: 48,
            color: foreground,
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: background,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapOriginPin extends StatelessWidget {
  const _MapOriginPin({
    required this.background,
    required this.foreground,
    required this.border,
  });

  final Color background;
  final Color foreground;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Farm location marker',
      child: Center(
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: background,
            shape: BoxShape.circle,
            border: Border.all(color: border, width: 3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(Icons.agriculture_rounded, size: 17, color: foreground),
        ),
      ),
    );
  }
}

class _MapNotice extends StatelessWidget {
  const _MapNotice({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.glassSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.glassBorder),
        boxShadow: [
          BoxShadow(
            color: colors.shadowSoft,
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: colors.accentHarvest),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.textMain,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapActionButton extends StatelessWidget {
  const _MapActionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.glassSurface,
      elevation: 2,
      shadowColor: colors.shadowSoft,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.glassBorder),
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: colors.brandStrong),
      ),
    );
  }
}

class _LocationSheet extends StatelessWidget {
  const _LocationSheet({
    required this.title,
    required this.caption,
    required this.coordinates,
    required this.onCopy,
    this.distance,
  });

  final String? title;
  final String caption;
  final String coordinates;
  final String? distance;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final t = context.tr;
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.bgSurface,
        border: Border(top: BorderSide(color: colors.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
          child: Row(
            children: [
              FarmIconBadge(
                icon: Icons.location_on_outlined,
                size: 44,
                iconSize: 24,
                radius: 13,
                background: colors.brandTint,
                foreground: colors.brandStrong,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      caption,
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: colors.textMuted),
                    ),
                    const SizedBox(height: 2),
                    if (title != null)
                      Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    Text(
                      coordinates,
                      key: const ValueKey('market_map_coordinates'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: colors.textMain,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (distance != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.route_outlined,
                            size: 15,
                            color: colors.brandStrong,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              distance!,
                              key: const ValueKey('market_map_distance'),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colors.brandStrong,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: const ValueKey('market_map_copy_coordinates'),
                tooltip: t('Copy coordinates', 'ကိုဩဒိနိတ် ကူးယူရန်'),
                onPressed: onCopy,
                icon: Icon(Icons.copy_rounded, color: colors.brandStrong),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
