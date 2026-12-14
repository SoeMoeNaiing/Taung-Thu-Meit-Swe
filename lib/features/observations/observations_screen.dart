import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/flags/feature_flags.dart';
import '../../core/theme/app_theme.dart';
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

    final content = observationsAsync.when(
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Text(
              l10n.noObservationsYet,
              style: TextStyle(color: colors.textMuted),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final item = items[index];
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
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('$err')),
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
