// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Burmese (`my`).
class AppLocalizationsMy extends AppLocalizations {
  AppLocalizationsMy([String locale = 'my']) : super(locale);

  @override
  String get appTitle => 'တောင်သူမိတ်ဆွေ';

  @override
  String get languageToggle => 'EN';

  @override
  String get navAssistant => 'မိတ်ဆွေ';

  @override
  String get navRecords => 'မှတ်တမ်း';

  @override
  String get syncStatusSynced => 'ချိတ်ဆက်ပြီး';

  @override
  String syncStatusPending(int count) {
    return 'အော့ဖ်လိုင်း $count ခု';
  }

  @override
  String get syncNowButton => 'ယခု ချိတ်ဆက်သိမ်းဆည်းမည်';

  @override
  String get syncFailedMessage =>
      'ချိတ်ဆက်သိမ်းဆည်း၍ မရပါ။ မှတ်တမ်းများကို ဤစက်တွင် သိမ်းထားပါသည်။ ပြန်လည်ကြိုးစားပါ။';

  @override
  String syncCompletedMessage(int count) {
    return 'မှတ်တမ်း $count ခု ချိတ်ဆက်ပြီးပါပြီ။';
  }

  @override
  String get weatherCachedBadge => 'အော့ဖ်လိုင်း သိမ်းဆည်းမှု';

  @override
  String get weatherUnavailable => 'အော့ဖ်လိုင်းဖြစ်နေသဖြင့် ရာသီဥတုမရနိုင်ပါ။';

  @override
  String get weatherClear => 'ကောင်းကင်ကြည်လင်';

  @override
  String get weatherCloudy => 'တိမ်အသင့်အတင့်';

  @override
  String get weatherRain => 'မိုးရွာနိုင်သည်';

  @override
  String get weatherStorm => 'မိုးကြိုးမုန်တိုင်း';

  @override
  String get weatherAdviceClear =>
      'ဆေးဖျန်းရန်နှင့် နေလှန်းရန် သင့်တော်သောအချိန်ဖြစ်သည်။';

  @override
  String get weatherAdviceCloudy =>
      'ရာသီဥတုမျှတသဖြင့် ပေါင်းရှင်းရန်နှင့် စိုက်ခင်းစစ်ဆေးရန် ကောင်းမွန်သည်။';

  @override
  String get weatherAdviceRain =>
      'မိုးရွာနိုင်သဖြင့် မြေဩဇာကျွေးခြင်း ခေတ္တဆိုင်းငံ့ပြီး ရေနုတ်မြောင်းစစ်ဆေးပါ။';

  @override
  String get weatherAdviceStorm =>
      'မိုးကြိုးမုန်တိုင်းသတိပြုပါ — ပစ္စည်းများလုံခြုံအောင်သိမ်းပြီး ဘေးကင်းရာနေပါ။';

  @override
  String get voiceTitle => 'အသံဖြင့် မေးမြန်းရန်';

  @override
  String get voicePromptHint =>
      'သီးနှံ၊ ပိုးမွှား သို့မဟုတ် ရာသီဥတုအကြောင်း နှိပ်၍မေးပါ။';

  @override
  String get voiceListeningLabel => 'နားထောင်နေပါသည်... ရပ်ရန် ထပ်နှိပ်ပါ';

  @override
  String get voiceSpeakingLabel => 'AI အသံဖြင့် ဖော်ပြနေပါသည်...';

  @override
  String get voiceStopLabel => 'ရပ်မည်';

  @override
  String get voiceSpeakReplyLabel => 'အသံဖြင့် နားထောင်မည်';

  @override
  String get voiceInitializing => 'AI မော်ဒောက်များ ＊ậလုပ်ဆောင်နေပါသည်...';

  @override
  String get voiceInitAsr =>
      'စကားလက်ခံမော်ဒောက် (Narasar) ＊ậလုပ်ဆောင်နေပါသည်...';

  @override
  String get voiceInitLlm => 'Gemma 3 4B မော်ဒယ်ကို စတင်နေသည်...';

  @override
  String get voiceInitTts =>
      'စကားဖန်တီးမော်ဒောက် (Nara Mini - shoon) ＊ậလုပ်ဆောင်နေပါသည်...';

  @override
  String get voiceSamplePrompt => 'စပါးရွက်များ အဘယ်ကြောင့် ဝါလာသနည်း။';

  @override
  String get voiceSampleReply =>
      'ရေထုတ်မြောင်းနှင့် နိုက်ထရိုဂျင်အခြေအနေကို ဦးစွာစစ်ဆေးပြီး ပင်စည်ပိုးမွှား ကြည့်ပါ။';

  @override
  String voiceLatencyLabel(int ms) {
    return 'တုံ့ပြန်ချိန် - $ms ms';
  }

  @override
  String get diseaseTitle => 'အရွက်ရောဂါ စစ်ဆေးရန်';

  @override
  String get diseaseScanButton => 'အရွက် ဓာတ်ပုံစစ်ဆေးမည်';

  @override
  String get diseaseSampleCondition => 'ရွက်ခြောက်ရောဂါ ဖြစ်နိုင်ခြေ (နမူနာ)';

  @override
  String get diseaseSampleConfidence => 'ယုံကြည်မှု - ၈၄%';

  @override
  String get diseaseSampleAction =>
      'နိုက်ထရိုဂျင်လွန်ကဲမှု လျှော့ချပြီး အပေါ်ရွက်စိုထိုင်းမှု စစ်ဆေးပါ။';

  @override
  String get saveScanToRecords => 'မှတ်တမ်းထဲ သိမ်းမည်';

  @override
  String get scanSavedMessage => 'မှတ်တမ်းထဲ သိမ်းပြီးပါပြီ။';

  @override
  String get observationsTitle => 'စိုက်ခင်းမှတ်တမ်းများ';

  @override
  String get noObservationsYet => 'သိမ်းထားသော မှတ်တမ်းမရှိသေးပါ။';

  @override
  String get featureDisabled => 'ဤလုပ်ဆောင်ချက်ကို လောလောဆယ် ပိတ်ထားပါသည်။';

  @override
  String get badgeSynced => 'ချိတ်ဆက်ပြီး';

  @override
  String get badgeOffline => 'အော့ဖ်လိုင်း';

  @override
  String get recoverySectionTitle => 'ပြန်လည်ရယူကုဒ်';

  @override
  String get recoveryCodeLabel => 'သင်၏ ၆ လုံးကုဒ်';

  @override
  String get copyCodeButton => 'ကူးယူရန်';

  @override
  String get codeCopiedMessage => 'ကုဒ်ကူးယူပြီးပါပြီ။';

  @override
  String get restoreCodeHint => '၆ လုံးကုဒ် ရိုက်ထည့်ပါ';

  @override
  String get restoreCodeButton => 'ပြန်ယူရန်';

  @override
  String get restoreCodeNotFound => 'ကုဒ်မတွေ့ပါ။';

  @override
  String get restoreCodeSuccess => 'ပြန်လည်ရရှိပါပြီ။';

  @override
  String get locationSectionTitle => 'စိုက်ခင်း GPS';

  @override
  String get locationGrantedLabel => 'စိုက်ခင်းတည်နေရာ မှတ်သားရန် အဆင်သင့်';

  @override
  String get locationNeededLabel => 'တည်နေရာမှတ်ရန် GPS ဖွင့်ပါ';

  @override
  String get checkLocationPermission => 'GPS ဖွင့်ရန်';

  @override
  String get onboardingTitle => 'စိုက်ခင်းတည်နေရာ ရွေးချယ်ရန်';

  @override
  String get onboardingSubtitle =>
      'GPS သုံးနိုင်သလို အော့ဖ်လိုင်းတွင်လည်း တိုင်း/ပြည်နယ်နှင့် မြို့ရွေးနိုင်ပါသည်။';

  @override
  String get useGpsButton => 'GPS တည်နေရာ သုံးမည်';

  @override
  String get regionLabel => 'တိုင်း / ပြည်နယ်';

  @override
  String get townLabel => 'မြို့ / မြို့နယ်';

  @override
  String get saveLocationButton => 'တည်နေရာ သိမ်းမည်';

  @override
  String get skipLocationButton => 'နောက်မှရွေးမည်';

  @override
  String get changeLocationButton => 'တည်နေရာပြောင်းရန်';

  @override
  String get gpsFallbackNote =>
      'အော့ဖ်လိုင်းဖြစ်နေပါက အောက်တွင် တိုင်းနှင့် မြို့ကို ရွေးပါ။';

  @override
  String get navShops => 'ဆိုင်များ';

  @override
  String get recommendedMedicationsTitle => 'အကြံပြု ဆေးဝါးများ';

  @override
  String get nearbyShopsTitle => 'သင့်ဒေသအနီးရှိ စိုက်ပျိုးရေးဆိုင်များ';

  @override
  String get orderFromShopButton => 'ဆိုင်မှ မှာယူမည်';

  @override
  String get viewAllShopsButton => 'ဒေသတွင်းဆိုင်အားလုံး ကြည့်မည်';

  @override
  String shopFilterRegionBadge(String location) {
    return '$location အနီးရှိ ဆိုင်များ';
  }

  @override
  String get shopInStockBadge => 'ပစ္စည်းရှိသည်';

  @override
  String shopOrderSuccess(String shop) {
    return '$shop သို့ အမှာစာသိမ်းပြီးပါပြီ — အွန်လိုင်းရောက်လျှင် ပေးပို့ပါမည်။';
  }

  @override
  String get myOrdersTitle => 'သင်မှာယူထားသော ဆေးဝါးများ';

  @override
  String get noShopsInArea =>
      'သင့်ဒေသနှင့် အနီးစပ်ဆုံး ဆိုင်များကို ပြသထားပါသည်။';

  @override
  String get settingsTitle => 'ဆက်တင်များ';

  @override
  String get settingsRecoveryHelp =>
      'ဤကုဒ်ကို အခြားဖုန်းတွင် ထည့်၍ မှတ်တမ်း၊ စစ်ဆေးမှု၊ အော်ဒါနှင့် ပို့စ်များကို ရယူနိုင်ပါသည်။';

  @override
  String get settingsRestoreHelp =>
      'အခြားဖုန်းတွင် ပြသထားသော ၆ လုံးကုဒ်ကို ရိုက်ထည့်ပါ။';

  @override
  String get settingsSyncTitle => 'ချိတ်ဆက်ခြင်းနှင့် ဒေတာ';

  @override
  String get settingsLocationTitle => 'တည်နေရာ';

  @override
  String get settingsLanguageTitle => 'ဘာသာစကား';

  @override
  String get settingsAboutTitle => 'အက်ပ်အကြောင်း';

  @override
  String get settingsAboutSubtitle => 'တောင်သူမိတ်ဆွေ — အော့ဖ်လိုင်းလယ်ယာအဖော်';

  @override
  String get settingsChangeLanguage => 'ဘာသာစကားပြောင်းရန်';

  @override
  String settingsVersionLabel(String version, String build) {
    return 'ဗားရှင်း $version ($build)';
  }
}
