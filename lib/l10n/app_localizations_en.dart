// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Taung Thu Meit Swe';

  @override
  String get languageToggle => 'မြန်မာ';

  @override
  String get navAssistant => 'Assistant';

  @override
  String get navRecords => 'Records';

  @override
  String get syncStatusSynced => 'Synced';

  @override
  String syncStatusPending(int count) {
    return '$count offline';
  }

  @override
  String get syncNowButton => 'Sync pending notes';

  @override
  String get syncFailedMessage =>
      'Could not sync. Your notes are saved on this device. Please try again.';

  @override
  String syncCompletedMessage(int count) {
    return 'Synced $count note(s).';
  }

  @override
  String get weatherCachedBadge => 'Offline cached';

  @override
  String get weatherUnavailable => 'Weather unavailable offline.';

  @override
  String get weatherClear => 'Clear sky';

  @override
  String get weatherCloudy => 'Partly cloudy';

  @override
  String get weatherRain => 'Rain / showers';

  @override
  String get weatherStorm => 'Thunderstorm';

  @override
  String get weatherAdviceClear => 'Good window for spraying and sun-drying.';

  @override
  String get weatherAdviceCloudy =>
      'Mild weather — good for weeding and scouting.';

  @override
  String get weatherAdviceRain =>
      'Rain expected — hold fertilizer and check drainage.';

  @override
  String get weatherAdviceStorm => 'Storm alert — secure gear and stay safe.';

  @override
  String get voiceTitle => 'AI Voice Talker';

  @override
  String get voicePromptHint => 'Tap to speak about crops, pests, or weather.';

  @override
  String get voiceListeningLabel => 'Listening... tap again to stop';

  @override
  String get voiceSpeakingLabel => 'AI Speaking...';

  @override
  String get voiceStopLabel => 'Stop';

  @override
  String get voiceSpeakReplyLabel => 'Speak Reply';

  @override
  String get voiceInitializing => 'Initializing AI models...';

  @override
  String get voiceInitAsr => 'Loading speech recognition (Narasar)...';

  @override
  String get voiceInitLlm => 'Loading Gemma 3 4B...';

  @override
  String get voiceInitTts => 'Loading voice synthesis (Nara Mini - shoon)...';

  @override
  String get voiceSamplePrompt => 'Why are my paddy leaves turning yellow?';

  @override
  String get voiceSampleReply =>
      'Check water drainage and nitrogen levels first; inspect stems for pests.';

  @override
  String voiceLatencyLabel(int ms) {
    return 'Response time: $ms ms';
  }

  @override
  String get diseaseTitle => 'AI Disease Scan';

  @override
  String get diseaseScanButton => 'Scan crop leaf';

  @override
  String get diseaseSampleCondition => 'Leaf Blast Risk (Sample)';

  @override
  String get diseaseSampleConfidence => 'Confidence: 84%';

  @override
  String get diseaseSampleAction =>
      'Avoid excess nitrogen and check moisture on upper leaves.';

  @override
  String get saveScanToRecords => 'Save scan to records';

  @override
  String get scanSavedMessage => 'Saved scan to records.';

  @override
  String get observationsTitle => 'Field observations';

  @override
  String get noObservationsYet => 'No records saved yet.';

  @override
  String get featureDisabled => 'This feature is currently disabled.';

  @override
  String get badgeSynced => 'Synced';

  @override
  String get badgeOffline => 'Offline';

  @override
  String get recoverySectionTitle => 'Recovery code';

  @override
  String get recoveryCodeLabel => 'Your 6-char code';

  @override
  String get copyCodeButton => 'Copy';

  @override
  String get codeCopiedMessage => 'Code copied.';

  @override
  String get restoreCodeHint => 'Enter 6-char code';

  @override
  String get restoreCodeButton => 'Restore';

  @override
  String get restoreCodeNotFound => 'Code not found.';

  @override
  String get restoreCodeSuccess => 'Restored.';

  @override
  String get locationSectionTitle => 'Field GPS';

  @override
  String get locationGrantedLabel => 'GPS ready for field records';

  @override
  String get locationNeededLabel => 'Enable GPS for plot location';

  @override
  String get checkLocationPermission => 'Allow GPS';

  @override
  String get onboardingTitle => 'Set your farm location';

  @override
  String get onboardingSubtitle =>
      'Use GPS or pick your region and town — works offline too.';

  @override
  String get useGpsButton => 'Use GPS location';

  @override
  String get regionLabel => 'Region / State';

  @override
  String get townLabel => 'Town / Township';

  @override
  String get saveLocationButton => 'Save location';

  @override
  String get skipLocationButton => 'Later';

  @override
  String get changeLocationButton => 'Change location';

  @override
  String get gpsFallbackNote =>
      'GPS unavailable offline — pick region & town below.';

  @override
  String get navShops => 'Shops';

  @override
  String get recommendedMedicationsTitle => 'Recommended medications';

  @override
  String get nearbyShopsTitle => 'Shops in your area';

  @override
  String get orderFromShopButton => 'Order from shop';

  @override
  String get viewAllShopsButton => 'See all local shops';

  @override
  String shopFilterRegionBadge(String location) {
    return 'Showing shops for $location';
  }

  @override
  String get shopInStockBadge => 'In stock';

  @override
  String shopOrderSuccess(String shop) {
    return 'Order saved ($shop) — will sync when online.';
  }

  @override
  String get myOrdersTitle => 'Your medication orders';

  @override
  String get noShopsInArea => 'Showing nearest regional shops for your area.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsRecoveryHelp =>
      'Use this code on another phone to bring your records, scans, orders and posts.';

  @override
  String get settingsRestoreHelp =>
      'Enter the 6-char code shown on your other phone.';

  @override
  String get settingsSyncTitle => 'Sync & data';

  @override
  String get settingsLocationTitle => 'Location';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String get settingsAboutTitle => 'About';

  @override
  String get settingsAboutSubtitle =>
      'Taung Thu Meit Swe — offline farm companion';

  @override
  String get settingsChangeLanguage => 'Change language';

  @override
  String settingsVersionLabel(String version, String build) {
    return 'Version $version ($build)';
  }
}
