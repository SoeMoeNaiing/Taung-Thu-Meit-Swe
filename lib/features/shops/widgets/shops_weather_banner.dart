import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/l10n_ext.dart';
import '../../../core/services/weather/weather_advice_service.dart';
import '../../../core/services/weather/weather_provider.dart';
import '../../../core/theme/app_theme.dart';

/// Short, single-line weather action shown above the Shops catalog so farmers
/// know what supplies are useful right now. Hidden when weather is unavailable.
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

    return Container(
      key: const Key('shops_weather_tip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: toneColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: toneColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Today’s farm tip', 'ယနေ့ လယ်ယာအကြံဉာဏ်'),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.isMyanmar ? tip.my : tip.en,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textMain,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
