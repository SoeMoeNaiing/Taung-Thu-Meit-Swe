import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/services/backend/announcements_repository.dart';
import '../../core/services/backend/public_api_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/farm_ui_kit.dart';

/// Official agriculture department announcements (published, active only).
class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(announcementsProvider);
    try {
      await ref.read(announcementsProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(announcementsProvider);
    return Scaffold(
      key: const Key('announcements_screen'),
      appBar: AppBar(
        leading: Navigator.of(context).canPop() ? const FarmBackButton() : null,
        title: Text(context.tr('Announcements', 'ကြေညာချက်များ')),
      ),
      body: FarmAmbientBackground(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => _AnnouncementsMessage(
            icon: Icons.cloud_off_outlined,
            title: context.tr(
              'Could not load announcements.',
              'ကြေညာချက်များကို မရယူနိုင်ပါ။',
            ),
            subtitle: context.tr(
              'Check your connection and try again.',
              'အင်တာနက် စစ်ဆေးပြီး ထပ်ကြိုးစားပါ။',
            ),
            actionLabel: context.tr('Try again', 'ထပ်စမ်းပါ'),
            onAction: () => _refresh(ref),
          ),
          data: (items) {
            if (items.isEmpty) {
              return RefreshIndicator(
                onRefresh: () => _refresh(ref),
                child: LayoutBuilder(
                  builder: (context, constraints) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      const SizedBox(height: 32),
                      _AnnouncementsMessage(
                        icon: Icons.campaign_outlined,
                        title: context.tr(
                          'No announcements right now',
                          'လက်ရှိ ကြေညာချက် မရှိသေးပါ',
                        ),
                        subtitle: context.tr(
                          'Official notices from the agriculture department will appear here.',
                          'စိုက်ပျိုးရေးဌာန၏ တရားဝင် အသိပေးချက်များကို ဤနေရာတွင် တွေ့နိုင်ပါသည်။',
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return RefreshIndicator(
              onRefresh: () => _refresh(ref),
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                addAutomaticKeepAlives: false,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 16),
                itemBuilder: (context, index) =>
                    _AnnouncementCard(announcement: items[index]),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AnnouncementsMessage extends StatelessWidget {
  const _AnnouncementsMessage({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return FarmCard(
      padding: EdgeInsets.zero,
      child: FarmEmptyState(
        icon: icon,
        title: title,
        subtitle: subtitle,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final publish = announcement.publishAt?.toLocal();
    final dateLabel = publish == null
        ? null
        : MaterialLocalizations.of(context).formatMediumDate(publish);
    return FarmCard(
      key: Key('announcement_card_${announcement.id}'),
      padding: const EdgeInsets.all(16),
      blur: 0,
      glow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FarmIconBadge(
                icon: Icons.campaign_outlined,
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
                      announcement.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.textMain,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if ((announcement.category ?? '').trim().isNotEmpty)
                          FarmPill(
                            label: announcement.category!.trim(),
                            foreground: colors.accentHarvest,
                            background: colors.accentHarvestTint,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                          ),
                        if (dateLabel != null)
                          Text(
                            dateLabel,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: colors.textMuted),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (announcement.body.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              announcement.body.trim(),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.textMain, height: 1.5),
            ),
          ],
          if (announcement.townships.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final township in announcement.townships)
                  FarmPill(
                    label: township,
                    icon: Icons.location_on_outlined,
                    foreground: colors.brandStrong,
                    background: colors.brandTint,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
