import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/l10n_ext.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/farm_ui_kit.dart';
import '../voice_assistant_controller.dart';

/// Compact, static offline-AI download section embedded in the Home voice
/// card. It is never floating over other tabs.
///
/// States:
/// - not downloaded: explains the one-time download and offers a Download CTA,
/// - downloading / paused / failed / partial: shows progress details and the
///   matching Pause, Continue, or Retry action,
/// - ready: renders nothing, leaving no visible or keyed trace.
class OfflineDownloadSection extends ConsumerWidget {
  const OfflineDownloadSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(voiceAssistantControllerProvider);
    if (!state.downloadStatusLoaded || state.isDownloaded) {
      return const SizedBox.shrink();
    }

    final colors = context.appColors;
    final isMyanmar = context.isMyanmar;
    final isDownloading = state.isDownloading;
    final failed = state.hasDownloadError;
    final pausing = isDownloading && state.isDownloadPaused;
    final paused = state.isDownloadPaused && !isDownloading;
    final resumable = state.hasPartialDownload || paused || failed;
    final notStarted = !isDownloading && !resumable;
    final totalBytes = state.totalModelBytes > 0
        ? state.totalModelBytes
        : state.downloadTotalBytes;
    final downloadedBytes = state.totalModelBytes > 0
        ? state.totalDownloadedBytes
        : state.downloadedBytes;
    final fraction = totalBytes > 0
        ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
        : 0.0;
    final percent = (fraction * 100).round();
    final bytesLabel =
        '${formatVoiceBytes(downloadedBytes)} / ${formatVoiceBytes(totalBytes)}';

    final title = failed
        ? context.tr('Download failed', 'ဒေါင်းလုဒ် မအောင်မြင်ပါ')
        : isDownloading
        ? context.tr('Downloading offline AI', 'အော့ဖ်လိုင်း AI သိမ်းနေသည်')
        : paused
        ? context.tr('Download paused', 'ဒေါင်းလုဒ် ရပ်ထားသည်')
        : notStarted
        ? context.tr(
            'Offline AI not downloaded',
            'အော့ဖ်လိုင်း AI မသိမ်းရသေးပါ',
          )
        : context.tr(
            'Continue offline AI download',
            'အော့ဖ်လိုင်း AI ဒေါင်းလုဒ် ဆက်လုပ်ပါ',
          );
    final subtitle = failed
        ? state.downloadErrorText!
        : isDownloading
        ? '$percent% · $bytesLabel'
        : notStarted
        ? (isMyanmar
              ? 'တစ်ကြိမ်သိမ်းပါ (${formatVoiceBytes(totalBytes)})။ အင်တာနက်မလိုဘဲ အသံအကူအညီ သုံးနိုင်ပါသည်။'
              : 'Download once (${formatVoiceBytes(totalBytes)}) to use voice help offline.')
        : downloadedBytes > 0
        ? (isMyanmar
              ? '$percent% · $bytesLabel သိမ်းပြီး'
              : '$percent% · $bytesLabel saved')
        : (isMyanmar
              ? 'သိမ်းထားသည့်နေရာမှ ဆက်လုပ်ပါ'
              : 'Resumes where it stopped');
    final badgeIcon = failed
        ? Icons.error_outline_rounded
        : isDownloading
        ? Icons.downloading_rounded
        : paused
        ? Icons.pause_circle_outline_rounded
        : notStarted
        ? Icons.download_for_offline_outlined
        : Icons.play_circle_outline_rounded;

    return Container(
      key: const Key('offline_download_section'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.leafSurfaceAlt,
            Color.lerp(colors.leafSurfaceAlt, colors.brandTint, 0.5)!,
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.borderSubtle),
        boxShadow: [
          BoxShadow(
            color: colors.glassGlow,
            blurRadius: 12,
            spreadRadius: 0.25,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FarmIconBadge(
                icon: badgeIcon,
                size: 32,
                iconSize: 18,
                radius: 10,
                foreground: failed ? colors.accentHarvest : colors.brandStrong,
                background: failed
                    ? colors.accentHarvestTint
                    : colors.brandTint,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.textMain,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      key: const Key('offline_download_status'),
                      maxLines: failed || notStarted ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: failed ? colors.accentHarvest : colors.textMuted,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (totalBytes > 0 && !notStarted) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                key: const Key('offline_download_progress'),
                minHeight: 6,
                value: fraction,
                backgroundColor: colors.brandTint,
                color: failed || paused
                    ? colors.accentHarvest
                    : colors.brandStrong,
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (isDownloading)
            FarmActionButton(
              buttonKey: const Key('offline_download_pause_button'),
              label: pausing
                  ? context.tr('Pausing…', 'ခေတ္တရပ်နေသည်…')
                  : context.tr('Pause download', 'ဒေါင်းလုဒ် ခေတ္တရပ်မည်'),
              icon: Icons.pause_rounded,
              variant: FarmButtonVariant.outline,
              height: 42,
              labelStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              onPressed: pausing
                  ? null
                  : () => ref
                        .read(voiceAssistantControllerProvider.notifier)
                        .pauseDownload(),
            )
          else if (failed)
            FarmActionButton(
              buttonKey: const Key('offline_download_retry_button'),
              label: context.tr('Retry', 'ထပ်စမ်းပါ'),
              icon: Icons.refresh_rounded,
              height: 42,
              labelStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              onPressed: () => ref
                  .read(voiceAssistantControllerProvider.notifier)
                  .retryDownload(),
            )
          else if (resumable)
            FarmActionButton(
              buttonKey: const Key('offline_download_continue_button'),
              label: context.tr('Continue', 'ဆက်လုပ်မည်'),
              icon: Icons.play_arrow_rounded,
              height: 42,
              labelStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              onPressed: () => ref
                  .read(voiceAssistantControllerProvider.notifier)
                  .continueDownload(),
            )
          else
            FarmActionButton(
              buttonKey: const Key('offline_download_download_button'),
              label: context.tr(
                'Download offline AI',
                'အော့ဖ်လိုင်း AI သိမ်းမည်',
              ),
              icon: Icons.download_rounded,
              height: 42,
              labelStyle: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              onPressed: () => ref
                  .read(voiceAssistantControllerProvider.notifier)
                  .startDownload(),
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet explaining the one-time offline AI download and starting,
/// continuing, or retrying it from the current saved progress.
Future<void> showOfflineDownloadPrompt(BuildContext context, WidgetRef ref) {
  final state = ref.read(voiceAssistantControllerProvider);
  final failed = state.hasDownloadError;
  final resumable = state.hasPartialDownload || state.isDownloadPaused;
  final totalBytes = state.totalModelBytes > 0
      ? state.totalModelBytes
      : state.downloadTotalBytes;
  final sizeLabel = formatVoiceBytes(totalBytes);
  final actionLabel = failed
      ? context.tr('Retry', 'ထပ်စမ်းပါ')
      : resumable
      ? context.tr('Continue', 'ဆက်လုပ်မည်')
      : context.tr('Download', 'သိမ်းမည်');

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final colors = sheetContext.appColors;
      return Padding(
        key: const Key('offline_download_prompt'),
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FarmIconBadge(
                  icon: Icons.download_for_offline_outlined,
                  size: 44,
                  iconSize: 24,
                  radius: 13,
                  foreground: colors.brandStrong,
                  background: colors.brandTint,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sheetContext.tr(
                          'Download offline AI?',
                          'အော့ဖ်လိုင်း AI ဒေါင်းလုဒ်လုပ်မလား?',
                        ),
                        style: Theme.of(sheetContext).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        resumable
                            ? sheetContext.tr(
                                'Continue from saved progress. Already saved files are reused.',
                                'သိမ်းထားသည့် တိုးတက်မှုမှ ဆက်လုပ်ပါ။ သိမ်းပြီးဖိုင်များကို ထပ်မသိမ်းပါ။',
                              )
                            : sheetContext.tr(
                                'Voice help and crop checks need $sizeLabel of AI models. Download once on Wi-Fi, then use them offline.',
                                'အသံအကူအညီနှင့် သီးနှံစစ်ဆေးမှုအတွက် AI မော်ဒယ် $sizeLabel လိုအပ်ပါသည်။ Wi-Fi ဖြင့် တစ်ကြိမ်သိမ်းပြီးနောက် အော့ဖ်လိုင်းတွင် သုံးနိုင်ပါသည်။',
                              ),
                        style: Theme.of(sheetContext).textTheme.bodySmall
                            ?.copyWith(color: colors.textMuted, height: 1.45),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (failed && state.downloadErrorText != null) ...[
              const SizedBox(height: 10),
              Text(
                state.downloadErrorText!,
                style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                  color: colors.accentHarvest,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: FarmActionButton(
                    buttonKey: const Key('offline_download_prompt_cancel'),
                    label: sheetContext.tr('Cancel', 'မလုပ်တော့ပါ'),
                    variant: FarmButtonVariant.outline,
                    height: 48,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FarmActionButton(
                    buttonKey: const Key('offline_download_prompt_confirm'),
                    label: actionLabel,
                    icon: failed
                        ? Icons.refresh_rounded
                        : resumable
                        ? Icons.play_arrow_rounded
                        : Icons.download_rounded,
                    height: 48,
                    onPressed: () {
                      final controller = ref.read(
                        voiceAssistantControllerProvider.notifier,
                      );
                      Navigator.of(sheetContext).pop();
                      if (failed) {
                        unawaited(controller.retryDownload());
                      } else if (resumable) {
                        unawaited(controller.continueDownload());
                      } else {
                        unawaited(controller.startDownload());
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

/// Result of checking whether offline AI models are ready before an action
/// that needs them (crop scanning or voice help).
enum OfflineModelReadiness { ready, downloading, notReady }

/// Checks offline model readiness, refreshing on-device status once when
/// needed. Missing models open the download prompt. Unlike the boolean
/// wrapper below, this distinguishes an in-progress download so callers can
/// show a clear message instead of silently stopping.
Future<OfflineModelReadiness> checkOfflineModelsReadyOrPrompt(
  BuildContext context,
  WidgetRef ref,
) async {
  final controller = ref.read(voiceAssistantControllerProvider.notifier);
  var state = ref.read(voiceAssistantControllerProvider);
  if (state.isDownloaded) return OfflineModelReadiness.ready;
  if (!state.downloadStatusLoaded) {
    await controller.refreshDownloadStatus();
    if (!context.mounted) return OfflineModelReadiness.notReady;
    state = ref.read(voiceAssistantControllerProvider);
    if (state.isDownloaded) return OfflineModelReadiness.ready;
  }
  if (state.isDownloading) return OfflineModelReadiness.downloading;
  await showOfflineDownloadPrompt(context, ref);
  if (!context.mounted) return OfflineModelReadiness.notReady;
  final latest = ref.read(voiceAssistantControllerProvider);
  if (latest.isDownloaded) return OfflineModelReadiness.ready;
  if (latest.isDownloading) return OfflineModelReadiness.downloading;
  return OfflineModelReadiness.notReady;
}

/// Returns true when the offline models are ready. Otherwise refreshes the
/// on-device status once and shows the download prompt for missing models.
Future<bool> ensureOfflineModelsReadyOrPrompt(
  BuildContext context,
  WidgetRef ref,
) async {
  final readiness = await checkOfflineModelsReadyOrPrompt(context, ref);
  return readiness == OfflineModelReadiness.ready;
}
