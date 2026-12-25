import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_my.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('my'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Taung Thu Meit Swe'**
  String get appTitle;

  /// No description provided for @languageToggle.
  ///
  /// In en, this message translates to:
  /// **'မြန်မာ'**
  String get languageToggle;

  /// No description provided for @navAssistant.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get navAssistant;

  /// No description provided for @navRecords.
  ///
  /// In en, this message translates to:
  /// **'Records'**
  String get navRecords;

  /// No description provided for @syncStatusSynced.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get syncStatusSynced;

  /// No description provided for @syncStatusPending.
  ///
  /// In en, this message translates to:
  /// **'{count} offline'**
  String syncStatusPending(int count);

  /// No description provided for @syncNowButton.
  ///
  /// In en, this message translates to:
  /// **'Sync pending notes'**
  String get syncNowButton;

  /// No description provided for @syncFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'Could not sync. Your notes are saved on this device. Please try again.'**
  String get syncFailedMessage;

  /// No description provided for @syncCompletedMessage.
  ///
  /// In en, this message translates to:
  /// **'Synced {count} note(s).'**
  String syncCompletedMessage(int count);

  /// No description provided for @weatherCachedBadge.
  ///
  /// In en, this message translates to:
  /// **'Offline cached'**
  String get weatherCachedBadge;

  /// No description provided for @weatherUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Weather unavailable offline.'**
  String get weatherUnavailable;

  /// No description provided for @weatherClear.
  ///
  /// In en, this message translates to:
  /// **'Clear sky'**
  String get weatherClear;

  /// No description provided for @weatherCloudy.
  ///
  /// In en, this message translates to:
  /// **'Partly cloudy'**
  String get weatherCloudy;

  /// No description provided for @weatherRain.
  ///
  /// In en, this message translates to:
  /// **'Rain / showers'**
  String get weatherRain;

  /// No description provided for @weatherStorm.
  ///
  /// In en, this message translates to:
  /// **'Thunderstorm'**
  String get weatherStorm;

  /// No description provided for @weatherAdviceClear.
  ///
  /// In en, this message translates to:
  /// **'Good window for spraying and sun-drying.'**
  String get weatherAdviceClear;

  /// No description provided for @weatherAdviceCloudy.
  ///
  /// In en, this message translates to:
  /// **'Mild weather — good for weeding and scouting.'**
  String get weatherAdviceCloudy;

  /// No description provided for @weatherAdviceRain.
  ///
  /// In en, this message translates to:
  /// **'Rain expected — hold fertilizer and check drainage.'**
  String get weatherAdviceRain;

  /// No description provided for @weatherAdviceStorm.
  ///
  /// In en, this message translates to:
  /// **'Storm alert — secure gear and stay safe.'**
  String get weatherAdviceStorm;

  /// No description provided for @voiceTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Voice Talker'**
  String get voiceTitle;

  /// No description provided for @voicePromptHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to speak about crops, pests, or weather.'**
  String get voicePromptHint;

  /// No description provided for @voiceListeningLabel.
  ///
  /// In en, this message translates to:
  /// **'Listening... tap again to stop'**
  String get voiceListeningLabel;

  /// No description provided for @voiceSpeakingLabel.
  ///
  /// In en, this message translates to:
  /// **'AI Speaking...'**
  String get voiceSpeakingLabel;

  /// No description provided for @voiceStopLabel.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get voiceStopLabel;

  /// No description provided for @voiceSpeakReplyLabel.
  ///
  /// In en, this message translates to:
  /// **'Speak Reply'**
  String get voiceSpeakReplyLabel;

  /// No description provided for @voiceInitializing.
  ///
  /// In en, this message translates to:
  /// **'Initializing AI models...'**
  String get voiceInitializing;

  /// No description provided for @voiceInitAsr.
  ///
  /// In en, this message translates to:
  /// **'Loading speech recognition (Narasar)...'**
  String get voiceInitAsr;

  /// No description provided for @voiceInitLlm.
  ///
  /// In en, this message translates to:
  /// **'Loading Gemma 3 4B...'**
  String get voiceInitLlm;

  /// No description provided for @voiceInitTts.
  ///
  /// In en, this message translates to:
  /// **'Loading voice synthesis (Nara Mini - shoon)...'**
  String get voiceInitTts;

  /// No description provided for @voiceSamplePrompt.
  ///
  /// In en, this message translates to:
  /// **'Why are my paddy leaves turning yellow?'**
  String get voiceSamplePrompt;

  /// No description provided for @voiceSampleReply.
  ///
  /// In en, this message translates to:
  /// **'Check water drainage and nitrogen levels first; inspect stems for pests.'**
  String get voiceSampleReply;

  /// No description provided for @voiceLatencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Response time: {ms} ms'**
  String voiceLatencyLabel(int ms);

  /// No description provided for @diseaseTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Disease Scan'**
  String get diseaseTitle;

  /// No description provided for @diseaseScanButton.
  ///
  /// In en, this message translates to:
  /// **'Scan crop leaf'**
  String get diseaseScanButton;

  /// No description provided for @diseaseSampleCondition.
  ///
  /// In en, this message translates to:
  /// **'Leaf Blast Risk (Sample)'**
  String get diseaseSampleCondition;

  /// No description provided for @diseaseSampleConfidence.
  ///
  /// In en, this message translates to:
  /// **'Confidence: 84%'**
  String get diseaseSampleConfidence;

  /// No description provided for @diseaseSampleAction.
  ///
  /// In en, this message translates to:
  /// **'Avoid excess nitrogen and check moisture on upper leaves.'**
  String get diseaseSampleAction;

  /// No description provided for @saveScanToRecords.
  ///
  /// In en, this message translates to:
  /// **'Save scan to records'**
  String get saveScanToRecords;

  /// No description provided for @scanSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Saved scan to records.'**
  String get scanSavedMessage;

  /// No description provided for @observationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Field observations'**
  String get observationsTitle;

  /// No description provided for @noObservationsYet.
  ///
  /// In en, this message translates to:
  /// **'No records saved yet.'**
  String get noObservationsYet;

  /// No description provided for @featureDisabled.
  ///
  /// In en, this message translates to:
  /// **'This feature is currently disabled.'**
  String get featureDisabled;

  /// No description provided for @badgeSynced.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get badgeSynced;

  /// No description provided for @badgeOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get badgeOffline;

  /// No description provided for @recoverySectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Recovery code'**
  String get recoverySectionTitle;

  /// No description provided for @recoveryCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Your 6-char code'**
  String get recoveryCodeLabel;

  /// No description provided for @copyCodeButton.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copyCodeButton;

  /// No description provided for @codeCopiedMessage.
  ///
  /// In en, this message translates to:
  /// **'Code copied.'**
  String get codeCopiedMessage;

  /// No description provided for @restoreCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Enter 6-char code'**
  String get restoreCodeHint;

  /// No description provided for @restoreCodeButton.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreCodeButton;

  /// No description provided for @restoreCodeNotFound.
  ///
  /// In en, this message translates to:
  /// **'Code not found.'**
  String get restoreCodeNotFound;

  /// No description provided for @restoreCodeSuccess.
  ///
  /// In en, this message translates to:
  /// **'Restored.'**
  String get restoreCodeSuccess;

  /// No description provided for @locationSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Field GPS'**
  String get locationSectionTitle;

  /// No description provided for @locationGrantedLabel.
  ///
  /// In en, this message translates to:
  /// **'GPS ready for field records'**
  String get locationGrantedLabel;

  /// No description provided for @locationNeededLabel.
  ///
  /// In en, this message translates to:
  /// **'Enable GPS for plot location'**
  String get locationNeededLabel;

  /// No description provided for @checkLocationPermission.
  ///
  /// In en, this message translates to:
  /// **'Allow GPS'**
  String get checkLocationPermission;

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Set your farm location'**
  String get onboardingTitle;

  /// No description provided for @onboardingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use GPS or pick your region and town — works offline too.'**
  String get onboardingSubtitle;

  /// No description provided for @useGpsButton.
  ///
  /// In en, this message translates to:
  /// **'Use GPS location'**
  String get useGpsButton;

  /// No description provided for @regionLabel.
  ///
  /// In en, this message translates to:
  /// **'Region / State'**
  String get regionLabel;

  /// No description provided for @townLabel.
  ///
  /// In en, this message translates to:
  /// **'Town / Township'**
  String get townLabel;

  /// No description provided for @saveLocationButton.
  ///
  /// In en, this message translates to:
  /// **'Save location'**
  String get saveLocationButton;

  /// No description provided for @skipLocationButton.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get skipLocationButton;

  /// No description provided for @changeLocationButton.
  ///
  /// In en, this message translates to:
  /// **'Change location'**
  String get changeLocationButton;

  /// No description provided for @gpsFallbackNote.
  ///
  /// In en, this message translates to:
  /// **'GPS unavailable offline — pick region & town below.'**
  String get gpsFallbackNote;

  /// No description provided for @navShops.
  ///
  /// In en, this message translates to:
  /// **'Shops'**
  String get navShops;

  /// No description provided for @recommendedMedicationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recommended medications'**
  String get recommendedMedicationsTitle;

  /// No description provided for @nearbyShopsTitle.
  ///
  /// In en, this message translates to:
  /// **'Shops in your area'**
  String get nearbyShopsTitle;

  /// No description provided for @orderFromShopButton.
  ///
  /// In en, this message translates to:
  /// **'Order from shop'**
  String get orderFromShopButton;

  /// No description provided for @viewAllShopsButton.
  ///
  /// In en, this message translates to:
  /// **'See all local shops'**
  String get viewAllShopsButton;

  /// No description provided for @shopFilterRegionBadge.
  ///
  /// In en, this message translates to:
  /// **'Showing shops for {location}'**
  String shopFilterRegionBadge(String location);

  /// No description provided for @shopInStockBadge.
  ///
  /// In en, this message translates to:
  /// **'In stock'**
  String get shopInStockBadge;

  /// No description provided for @shopOrderSuccess.
  ///
  /// In en, this message translates to:
  /// **'Order saved ({shop}) — will sync when online.'**
  String shopOrderSuccess(String shop);

  /// No description provided for @myOrdersTitle.
  ///
  /// In en, this message translates to:
  /// **'Your medication orders'**
  String get myOrdersTitle;

  /// No description provided for @noShopsInArea.
  ///
  /// In en, this message translates to:
  /// **'Showing nearest regional shops for your area.'**
  String get noShopsInArea;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsRecoveryHelp.
  ///
  /// In en, this message translates to:
  /// **'Use this code on another phone to bring your records, scans, orders and posts.'**
  String get settingsRecoveryHelp;

  /// No description provided for @settingsRestoreHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-char code shown on your other phone.'**
  String get settingsRestoreHelp;

  /// No description provided for @settingsSyncTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync & data'**
  String get settingsSyncTitle;

  /// No description provided for @settingsLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get settingsLocationTitle;

  /// No description provided for @settingsLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageTitle;

  /// No description provided for @settingsAboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAboutTitle;

  /// No description provided for @settingsAboutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Taung Thu Meit Swe — offline farm companion'**
  String get settingsAboutSubtitle;

  /// No description provided for @settingsChangeLanguage.
  ///
  /// In en, this message translates to:
  /// **'Change language'**
  String get settingsChangeLanguage;

  /// No description provided for @settingsVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Version {version} ({build})'**
  String settingsVersionLabel(String version, String build);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'my'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'my':
      return AppLocalizationsMy();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
