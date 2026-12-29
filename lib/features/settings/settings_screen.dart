import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:taung_thu_meit_swe/l10n/app_localizations.dart';

import '../../core/i18n/l10n_ext.dart';
import '../../core/i18n/locale_controller.dart';
import '../../core/services/auth/session_provider.dart';
import '../../core/services/disease/scan_history.dart';
import '../../core/services/location/location_provider.dart';
import '../../core/services/recovery/recovery_code_provider.dart';
import '../../core/services/sync/pending_sync_provider.dart';
import '../../core/services/sync/sync_hooks.dart';
import '../../core/services/sync/sync_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/farm_ui_kit.dart';
import '../market/market_repository.dart';
import '../observations/observations_controller.dart';
import '../voice/voice_assistant_controller.dart';

/// Dedicated settings screen: recovery code, sync, location, language and
/// app version live here instead of inside the Records tab.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _restoreController = TextEditingController();
  String? _restoreFeedback;
  bool _restoreSuccess = false;
  bool _restoring = false;
  bool _locationGranted = false;

  late final Future<PackageInfo?> _packageInfo = PackageInfo.fromPlatform()
      .then<PackageInfo?>((info) => info, onError: (_) => null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_syncProfileQuietly());
    });
  }

  @override
  void dispose() {
    _restoreController.dispose();
    super.dispose();
  }

  /// Uploads the latest location/phone/locale/code when Settings opens so the
  /// code shown here can restore this farmer on another phone. Failures are
  /// ignored because the app stays usable offline.
  Future<void> _syncProfileQuietly() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId.isEmpty || userId == kFallbackGuestUserId) return;
    final prefs = ref.read(sharedPreferencesProvider);
    try {
      await ref.read(farmerCloudSyncServiceProvider).syncProfile(userId);
      await setProfileSyncDirty(prefs, false);
      if (mounted) {
        try {
          ref.read(syncRevisionProvider.notifier).bump();
        } catch (_) {}
      }
    } catch (_) {
      // Best-effort profile sync; never block Settings on connectivity.
    }
  }

  Future<void> _copyCode(String code, AppLocalizations l10n) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.codeCopiedMessage)));
  }

  Future<void> _handleRestore(AppLocalizations l10n) async {
    if (_restoring) return;
    final code = _restoreController.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(() {
        _restoreSuccess = false;
        _restoreFeedback = l10n.restoreCodeNotFound;
      });
      return;
    }

    setState(() => _restoring = true);
    try {
      final service = ref.read(recoveryCodeServiceProvider);
      final userId = await service.restoreUserIdFromCode(code);
      if (userId == null || userId.isEmpty) {
        throw StateError('Recovery code not found.');
      }
      await ref.read(currentUserIdProvider.notifier).setUserId(userId);
      try {
        await ref.read(farmerCloudSyncServiceProvider).restoreFromCloud(userId);
      } catch (_) {
        // Offline restore still switches identity using the cached mapping.
      }
      if (!mounted) return;
      ref.invalidate(currentRecoveryCodeProvider);
      ref.invalidate(userObservationsStreamProvider);
      ref.invalidate(localScansProvider);
      ref.invalidate(cloudScansProvider);
      ref.invalidate(listingsProvider);
      setState(() {
        _restoring = false;
        _restoreSuccess = true;
        _restoreFeedback = l10n.restoreCodeSuccess;
      });
      _restoreController.clear();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _restoreSuccess = false;
        _restoreFeedback = l10n.restoreCodeNotFound;
      });
    }
  }

  Future<void> _syncNow(AppLocalizations l10n) async {
    final synced = await ref
        .read(syncActionControllerProvider.notifier)
        .syncNow();
    if (!mounted) return;
    final hasError = ref.read(syncActionControllerProvider).hasError;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          hasError ? l10n.syncFailedMessage : l10n.syncCompletedMessage(synced),
        ),
      ),
    );
  }

  Future<void> _requestLocationPermission() async {
    final status = await Permission.locationWhenInUse.request();
    if (!mounted) return;
    setState(() => _locationGranted = status.isGranted);
  }

  void _setThemeMode(ThemeMode mode) {
    unawaited(ref.read(themeModeControllerProvider.notifier).setMode(mode));
  }

  Future<void> _changeLocation() async {
    await ref.read(farmLocationControllerProvider.notifier).reopenSetup();
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.appColors;
    final codeAsync = ref.watch(currentRecoveryCodeProvider);
    final syncState = ref.watch(syncActionControllerProvider);
    final locale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeModeControllerProvider);
    final observationsAsync = ref.watch(userObservationsStreamProvider);
    final extraPendingAsync = ref.watch(extraPendingSyncCountProvider);
    final pendingNotes =
        observationsAsync.value?.where((o) => o.remoteId == null).length ?? 0;
    final pendingTotal = pendingNotes + (extraPendingAsync.value ?? 0);
    final voiceState = ref.watch(voiceAssistantControllerProvider);

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.of(context).canPop()
            ? const FarmBackButton(key: Key('settings_back_button'))
            : null,
        title: Text(l10n.settingsTitle),
      ),
      body: FarmAmbientBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _buildRecoveryCard(context, l10n, colors, codeAsync),
            const SizedBox(height: 16),
            _buildSyncCard(context, l10n, colors, syncState, pendingTotal),
            const SizedBox(height: 16),
            _buildLocationCard(context, l10n, colors),
            const SizedBox(height: 16),
            _buildOfflineAiCard(context, l10n, colors, voiceState),
            const SizedBox(height: 16),
            _buildLanguageCard(context, l10n, colors, locale),
            const SizedBox(height: 16),
            _buildAppearanceCard(context, colors, themeMode),
            const SizedBox(height: 16),
            _buildAboutCard(context, l10n, colors),
          ],
        ),
      ),
    );
  }

  Widget _buildRecoveryCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    AsyncValue<String> codeAsync,
  ) {
    return FarmGlassSurface(
      radius: FarmLayout.radiusHero,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.key_rounded,
            title: l10n.recoverySectionTitle,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.settingsRecoveryHelp,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: 12),
          codeAsync.when(
            data: (code) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.leafMist50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.borderSubtle),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.recoveryCodeLabel,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: colors.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            code,
                            key: const Key('recovery_code_value'),
                            maxLines: 1,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: colors.brandStrong,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 3,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: () => _copyCode(code, l10n),
                    icon: const Icon(Icons.copy, size: 16),
                    label: Text(l10n.copyCodeButton),
                  ),
                ],
              ),
            ),
            loading: () => const LinearProgressIndicator(minHeight: 3),
            error: (_, _) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 18),
          Text(
            l10n.settingsRestoreHelp,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('restore_code_input'),
            controller: _restoreController,
            textCapitalization: TextCapitalization.characters,
            maxLength: 6,
            decoration: InputDecoration(
              labelText: l10n.restoreCodeHint,
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          FarmActionButton(
            buttonKey: const Key('restore_code_button'),
            label: l10n.restoreCodeButton,
            icon: Icons.restore_rounded,
            height: 50,
            onPressed: _restoring ? null : () => _handleRestore(l10n),
          ),
          if (_restoreFeedback != null) ...[
            const SizedBox(height: 8),
            Text(
              _restoreFeedback!,
              style: TextStyle(
                color: _restoreSuccess
                    ? colors.brandStrong
                    : colors.accentHarvest,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSyncCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    AsyncValue<int?> syncState,
    int pendingTotal,
  ) {
    final hasPending = pendingTotal > 0;
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.cloud_sync_outlined,
            title: l10n.settingsSyncTitle,
            trailing: FarmPill(
              label: hasPending
                  ? l10n.syncStatusPending(pendingTotal)
                  : l10n.syncStatusSynced,
              icon: hasPending
                  ? Icons.cloud_off_outlined
                  : Icons.cloud_done_outlined,
              foreground: hasPending
                  ? colors.accentHarvest
                  : colors.brandStrong,
              background: hasPending
                  ? colors.accentHarvestTint
                  : colors.brandTint,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr(
              'Saved on this phone first, then backed up automatically when online.',
              'ဤဖုန်းတွင် ဦးစွာသိမ်းပြီး အင်တာနက်ရသောအခါ အလိုအလျောက် အရန်သိမ်းပါမည်။',
            ),
            key: const Key('settings_sync_status_text'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: 12),
          FarmActionButton(
            buttonKey: const Key('sync_now_button'),
            label: l10n.syncNowButton,
            icon: Icons.sync,
            variant: FarmButtonVariant.outline,
            height: 50,
            onPressed: syncState.isLoading ? null : () => _syncNow(l10n),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
  ) {
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.my_location_rounded,
            title: l10n.settingsLocationTitle,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                _locationGranted
                    ? Icons.gps_fixed
                    : Icons.location_searching_rounded,
                size: 18,
                color: _locationGranted
                    ? colors.brandStrong
                    : colors.accentInfo,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _locationGranted
                      ? l10n.locationGrantedLabel
                      : l10n.locationNeededLabel,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FarmActionButton(
            label: l10n.checkLocationPermission,
            icon: Icons.gps_not_fixed_rounded,
            variant: FarmButtonVariant.outline,
            height: 50,
            onPressed: _requestLocationPermission,
          ),
          const SizedBox(height: 8),
          FarmActionButton(
            buttonKey: const Key('change_location_button'),
            label: l10n.changeLocationButton,
            icon: Icons.edit_location_alt_outlined,
            variant: FarmButtonVariant.soft,
            height: 48,
            onPressed: _changeLocation,
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineAiCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    VoiceAssistantState voiceState,
  ) {
    final ready = voiceState.allModelsDownloaded || voiceState.isInitialized;
    final isDownloading = voiceState.isDownloading;
    final failed = voiceState.hasDownloadError;
    final paused = voiceState.isDownloadPaused && !isDownloading;
    final resumable = voiceState.hasPartialDownload || paused;
    final totalBytes = voiceState.totalModelBytes > 0
        ? voiceState.totalModelBytes
        : voiceState.downloadTotalBytes;
    final downloadedBytes = voiceState.totalModelBytes > 0
        ? voiceState.totalDownloadedBytes
        : voiceState.downloadedBytes;
    final fraction = totalBytes > 0
        ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
        : 0.0;
    final percent = (fraction * 100).round();

    final statusLabel = ready
        ? context.tr('Ready', 'အသင့်')
        : isDownloading
        ? '$percent%'
        : failed
        ? context.tr('Failed', 'မအောင်မြင်')
        : resumable
        ? context.tr('Paused', 'ရပ်ထားသည်')
        : context.tr('Not installed', 'မထည့်ရသေးပါ');
    final statusForeground = ready || isDownloading
        ? colors.brandStrong
        : failed || resumable
        ? colors.accentHarvest
        : colors.textMuted;
    final statusBackground = ready || isDownloading
        ? colors.brandTint
        : failed || resumable
        ? colors.accentHarvestTint
        : colors.leafMist50;

    return FarmCard(
      key: const Key('settings_offline_ai_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.offline_bolt_outlined,
            title: context.tr('Offline AI', 'အော့ဖ်လိုင်း AI'),
            trailing: FarmPill(
              label: statusLabel,
              icon: ready
                  ? Icons.offline_pin_rounded
                  : isDownloading
                  ? Icons.downloading_rounded
                  : failed
                  ? Icons.error_outline_rounded
                  : null,
              foreground: statusForeground,
              background: statusBackground,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            ready
                ? context.tr(
                    'Voice help and crop checks run offline on this phone.',
                    'အသံအကူအညီနှင့် သီးနှံစစ်ဆေးမှုကို ဤဖုန်းတွင် အော့ဖ်လိုင်းသုံးနိုင်ပါပြီ။',
                  )
                : context.tr(
                    'One-time download for offline voice help and crop checks. Wi-Fi is recommended.',
                    'အော့ဖ်လိုင်း အသံအကူအညီနှင့် သီးနှံစစ်ဆေးမှုအတွက် တစ်ကြိမ်သိမ်းပါ။ Wi-Fi အသုံးပြုရန် အကြံပြုပါသည်။',
                  ),
            key: const Key('settings_offline_ai_description'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
          if (failed && voiceState.downloadErrorText != null) ...[
            const SizedBox(height: 10),
            Container(
              key: const Key('settings_offline_ai_error'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.accentHarvestTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colors.accentHarvest.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                voiceState.downloadErrorText!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.accentHarvest,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (!ready &&
              (isDownloading || resumable || downloadedBytes > 0)) ...[
            const SizedBox(height: 12),
            Text(
              '$percent% · ${formatVoiceBytes(downloadedBytes)} / ${formatVoiceBytes(totalBytes)}',
              key: const Key('settings_offline_ai_progress_text'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                key: const Key('settings_offline_ai_progress'),
                minHeight: 6,
                value: fraction,
                backgroundColor: colors.brandTint,
                color: failed || paused
                    ? colors.accentHarvest
                    : colors.brandStrong,
              ),
            ),
          ],
          if (!ready) ...[
            const SizedBox(height: 12),
            if (isDownloading)
              FarmActionButton(
                buttonKey: const Key('settings_offline_ai_pause_button'),
                label: voiceState.isDownloadPaused
                    ? context.tr('Pausing…', 'ခေတ္တရပ်နေသည်…')
                    : context.tr('Pause download', 'ဒေါင်းလုဒ် ခေတ္တရပ်မည်'),
                icon: Icons.pause_rounded,
                variant: FarmButtonVariant.outline,
                height: 48,
                onPressed: voiceState.isDownloadPaused
                    ? null
                    : () => ref
                          .read(voiceAssistantControllerProvider.notifier)
                          .pauseDownload(),
              )
            else if (failed)
              FarmActionButton(
                buttonKey: const Key('settings_offline_ai_retry_button'),
                label: context.tr('Retry', 'ထပ်စမ်းပါ'),
                icon: Icons.refresh_rounded,
                height: 48,
                onPressed: () => ref
                    .read(voiceAssistantControllerProvider.notifier)
                    .retryDownload(),
              )
            else if (resumable)
              FarmActionButton(
                buttonKey: const Key('settings_offline_ai_continue_button'),
                label: context.tr('Continue', 'ဆက်လုပ်မည်'),
                icon: Icons.play_arrow_rounded,
                height: 48,
                onPressed: () => ref
                    .read(voiceAssistantControllerProvider.notifier)
                    .continueDownload(),
              )
            else
              FarmActionButton(
                buttonKey: const Key('settings_offline_ai_download_button'),
                label: context.tr(
                  'Download offline AI (${formatVoiceBytes(totalBytes)})',
                  'အော့ဖ်လိုင်း AI သိမ်းမည် (${formatVoiceBytes(totalBytes)})',
                ),
                icon: Icons.download_rounded,
                height: 50,
                onPressed: voiceState.downloadStatusLoaded
                    ? () => ref
                          .read(voiceAssistantControllerProvider.notifier)
                          .startDownload()
                    : null,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildLanguageCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
    Locale locale,
  ) {
    final currentLanguage = locale.languageCode == 'my'
        ? context.tr('Burmese', 'မြန်မာ')
        : context.tr('English', 'English');
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.translate_rounded,
            title: l10n.settingsLanguageTitle,
            trailing: FarmPill(
              label: currentLanguage,
              foreground: colors.brandStrong,
              background: colors.brandTint,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.settingsChangeLanguage,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FarmLanguageToggle(
                key: const Key('settings_locale_toggle'),
                localeCode: locale.languageCode,
                height: 48,
                onChanged: (code) => ref
                    .read(localeControllerProvider.notifier)
                    .setLocale(Locale(code)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceCard(
    BuildContext context,
    AppColors colors,
    ThemeMode themeMode,
  ) {
    final modeLabel = switch (themeMode) {
      ThemeMode.light => context.tr('Light', 'အလင်း'),
      ThemeMode.dark => context.tr('Dark', 'အမှောင်'),
      ThemeMode.system => context.tr('System', 'စနစ်'),
    };
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.contrast_rounded,
            title: context.tr('Appearance', 'ပုံပန်းသဏ္ဌာန်'),
            trailing: FarmPill(
              label: modeLabel,
              foreground: colors.brandStrong,
              background: colors.brandTint,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr(
              'Choose light or dark, or match your phone.',
              'အလင်း သို့မဟုတ် အမှောင် ရွေးပါ၊ သို့မဟုတ် ဖုန်းအပြင်အဆင်အတိုင်း ထားပါ။',
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: 12),
          Container(
            key: const Key('settings_theme_mode'),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: colors.leafSurfaceAlt,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.borderSubtle),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ThemeModeOption(
                    buttonKey: const Key('theme_mode_system'),
                    icon: Icons.brightness_auto_rounded,
                    label: context.tr('System', 'စနစ်'),
                    selected: themeMode == ThemeMode.system,
                    onTap: () => _setThemeMode(ThemeMode.system),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ThemeModeOption(
                    buttonKey: const Key('theme_mode_light'),
                    icon: Icons.light_mode_outlined,
                    label: context.tr('Light', 'အလင်း'),
                    selected: themeMode == ThemeMode.light,
                    onTap: () => _setThemeMode(ThemeMode.light),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ThemeModeOption(
                    buttonKey: const Key('theme_mode_dark'),
                    icon: Icons.dark_mode_outlined,
                    label: context.tr('Dark', 'အမှောင်'),
                    selected: themeMode == ThemeMode.dark,
                    onTap: () => _setThemeMode(ThemeMode.dark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutCard(
    BuildContext context,
    AppLocalizations l10n,
    AppColors colors,
  ) {
    return FarmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FarmSectionHeader(
            icon: Icons.info_outline_rounded,
            title: l10n.settingsAboutTitle,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Image.asset('assets/farmer.png', width: 40, height: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.appTitle,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.textMain,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.settingsAboutSubtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FutureBuilder<PackageInfo?>(
            future: _packageInfo,
            builder: (context, snapshot) {
              final info = snapshot.data;
              if (info == null) return const SizedBox.shrink();
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.leafSurfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.borderSubtle),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.verified_outlined,
                      size: 18,
                      color: colors.brandStrong,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.settingsVersionLabel(
                          info.version,
                          info.buildNumber,
                        ),
                        key: const Key('app_version_text'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.textMain,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ThemeModeOption extends StatelessWidget {
  const _ThemeModeOption({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final foreground = selected ? colors.onBrand : colors.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      child: FarmPressable(
        pressedScale: 0.96,
        child: Material(
          key: buttonKey,
          color: selected ? colors.brandPrimary : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 19, color: foreground),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: foreground,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
