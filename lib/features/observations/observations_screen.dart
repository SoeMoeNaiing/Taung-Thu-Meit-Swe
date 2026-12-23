import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/flags/feature_flags.dart';
import '../../core/theme/app_theme.dart';
import '../../core/services/disease/scan_history.dart';
import '../disease/disease_screen.dart';
import 'observations_controller.dart';

class ObservationsScreen extends ConsumerWidget {
  const ObservationsScreen({super.key, this.showAppBar = true});

  final bool showAppBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;

    if (!FeatureFlags.observations) {
      return Scaffold(
        appBar: showAppBar ? AppBar(title: Text(l10n.observationsTitle)) : null,
        body: Center(child: Text(l10n.featureDisabled)),
      );
    }

    final observationsAsync = ref.watch(userObservationsStreamProvider);

    final my = Localizations.localeOf(context).languageCode == 'my';
    final local = ref.watch(localScansProvider);
    final remote = ref.watch(cloudScansProvider);
    final scans = combineScans(
      local.asData?.value ?? [],
      remote.asData?.value ?? [],
    );
    final items = observationsAsync.value ?? [];
    final content = ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: 1 + scans.length + items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                my ? 'AI သီးနှံစစ်ဆေးမှု မှတ်တမ်း' : 'AI scan history',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (local.isLoading || remote.isLoading)
                const LinearProgressIndicator(),
              if (local.hasError ||
                  remote.hasError ||
                  observationsAsync.hasError)
                TextButton.icon(
                  onPressed: () {
                    ref.invalidate(localScansProvider);
                    ref.invalidate(cloudScansProvider);
                    ref.invalidate(userObservationsStreamProvider);
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    my
                        ? 'မှတ်တမ်းအချို့ မရနိုင်ပါ။ ထပ်ကြိုးစားပါ'
                        : 'Some records could not load. Retry',
                  ),
                )
              else if (scans.isEmpty && !local.isLoading && !remote.isLoading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    my
                        ? 'သီးနှံဓာတ်ပုံ စစ်ဆေးပြီးပါက ရလဒ်များကို ဤနေရာတွင် တွေ့နိုင်ပါသည်။'
                        : 'Scan a crop photo to see the result here.',
                    style: TextStyle(color: colors.textMuted),
                  ),
                ),
            ],
          );
        }
        if (index <= scans.length) return _ScanCard(scan: scans[index - 1]);
        final item = items[index - 1 - scans.length];
        final isSynced = item.remoteId != null;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.brandTint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.cropType,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: colors.brandPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSynced
                            ? colors.brandTint
                            : colors.accentHarvestTint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isSynced
                                ? Icons.cloud_done_outlined
                                : Icons.cloud_off_outlined,
                            size: 14,
                            color: isSynced
                                ? colors.brandPrimary
                                : colors.accentHarvest,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isSynced ? l10n.badgeSynced : l10n.badgeOffline,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: isSynced
                                      ? colors.brandPrimary
                                      : colors.accentHarvest,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  item.body,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!showAppBar) {
      return content;
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.observationsTitle)),
      body: content,
    );
  }
}

class _ScanCard extends StatelessWidget {
  const _ScanCard({required this.scan});
  final ScanRecord scan;

  @override
  Widget build(BuildContext context) {
    final result = scan.result;
    final my = Localizations.localeOf(context).languageCode == 'my';
    final date = result.createdAt.toLocal();
    final material = MaterialLocalizations.of(context);
    final title = result.isHealthy
        ? (my ? 'ကျန်းမာသောအပင်' : 'Healthy plant')
        : result.disease.isNotEmpty
        ? result.disease
        : (my ? 'စစ်ဆေးမှုရလဒ်' : 'Scan result');
    final label = [
      if (result.plant.isNotEmpty) result.plant,
      title,
    ].join(' · ');
    final stamp =
        '${material.formatMediumDate(date)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
    final photo = scan.photo;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              appBar: AppBar(title: Text(my ? 'စစ်ဆေးမှုရလဒ်' : 'Scan result')),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (photo != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.file(
                        photo,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(stamp),
                  ),
                  DiseaseResultCard(result: result),
                ],
              ),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox.square(
                  dimension: 74,
                  child: photo != null
                      ? Image.file(
                          photo,
                          fit: BoxFit.cover,
                          cacheWidth: 200,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.broken_image_outlined),
                        )
                      : ColoredBox(
                          color: context.appColors.brandTint,
                          child: const Icon(Icons.biotech),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(stamp, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
