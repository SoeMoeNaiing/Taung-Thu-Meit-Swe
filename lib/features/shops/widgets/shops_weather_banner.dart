import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/l10n_ext.dart';
import '../../../core/services/weather/weather_advice_service.dart';
import '../../../core/services/weather/weather_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/farm_ui_kit.dart';

/// Slim glass weather hint shown above the Shops catalog so farmers know what
/// supplies are useful right now. Hidden when weather is unavailable.
class ShopsWeatherBanner extends ConsumerWidget {
  const ShopsWeatherBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(currentWeatherProvider).value;
    if (snapshot == null) return const SizedBox.shrink();

    final colors = context.appColors;
    final tip = shoppingTipForWeather(snapshot);
    final toneColor = switch (tip.tone) {
      WeatherTipTone.storm => Theme.of(context).colorScheme.error,
      WeatherTipTone.rain ||
      WeatherTipTone.cloudy ||
      WeatherTipTone.watch => colors.accentInfo,
      WeatherTipTone.heat => colors.accentHarvest,
      WeatherTipTone.clear => colors.brandPrimary,
    };
    final icon = switch (tip.tone) {
      WeatherTipTone.storm => Icons.thunderstorm_outlined,
      WeatherTipTone.rain => Icons.umbrella_outlined,
      WeatherTipTone.heat || WeatherTipTone.clear => Icons.wb_sunny_outlined,
      WeatherTipTone.cloudy => Icons.cloud_outlined,
      WeatherTipTone.watch => Icons.visibility_outlined,
    };

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: FarmGlassSurface(
        key: const Key('shops_weather_tip'),
        radius: 16,
        blur: 14,
        shadow: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(
            children: [
              FarmIconBadge(
                icon: icon,
                size: 28,
                iconSize: 15,
                radius: 8,
                background: toneColor.withValues(alpha: 0.13),
                foreground: toneColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.isMyanmar ? tip.my : tip.en,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textMain,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
