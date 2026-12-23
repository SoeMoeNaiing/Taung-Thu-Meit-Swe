import '../../models/weather_snapshot.dart';

enum WeatherTipTone { storm, rain, heat, cloudy, clear, watch }

class WeatherTip {
  const WeatherTip({required this.en, required this.my, required this.tone});

  final String en;
  final String my;
  final WeatherTipTone tone;
}

/// Builds one or two short, actionable farm tips from the current weather.
List<WeatherTip> weatherTipsFor(WeatherSnapshot snapshot, {DateTime? now}) {
  final code = snapshot.weatherCode;
  final rainChance = snapshot.rainChancePercent;
  final temp = snapshot.temperatureCelsius;
  final tips = <WeatherTip>[];

  final storm = code >= 95;
  final rainy = !storm && code >= 51;
  final wetRisk = rainy || (rainChance != null && rainChance >= 60);

  if (storm) {
    tips.add(
      const WeatherTip(
        en: 'Thunderstorm risk — stay indoors, secure farm gear and avoid open fields.',
        my: 'မိုးကြိုးမုန်တိုင်း ဖြစ်နိုင်သည် — အိမ်တွင်နေပြီး လယ်ယာပစ္စည်း လုံခြုံအောင် ထားကာ ကွင်းပြင်ကို ရှောင်ပါ။',
        tone: WeatherTipTone.storm,
      ),
    );
  } else if (wetRisk) {
    tips.add(
      const WeatherTip(
        en: 'Rain likely — delay spraying and fertilizer, and clear field drainage.',
        my: 'မိုးရွာနိုင်သည် — ဆေးဖျန်းခြင်းနှင့် မြေဩဇာထည့်ခြင်းကို ရွှေ့ဆိုင်းပြီး ကွင်းပြင်ရေစီးရေလာ ရှင်းပါ။',
        tone: WeatherTipTone.rain,
      ),
    );
  } else if (rainChance != null && rainChance >= 35) {
    tips.add(
      const WeatherTip(
        en: 'Showers possible — keep drying grain covered and carry rain gear.',
        my: 'မိုးလေးရွာနိုင်သည် — နှစ်ထားသော သီးနှံကို ဖုံးထားပြီး မိုးကာအင်္ကျီ ဆောင်ထားပါ။',
        tone: WeatherTipTone.watch,
      ),
    );
  } else if (code >= 2) {
    tips.add(
      const WeatherTip(
        en: 'Cloudy and mild — a good time for weeding and checking for pests.',
        my: 'တိမ်ထူပြီး ရာသီဥတုသင့်တင့်သည် — ပေါင်းသုတ်ခြင်းနှင့် ပိုးမွှားစစ်ဆေးရန် ကောင်းသည်။',
        tone: WeatherTipTone.cloudy,
      ),
    );
  } else {
    tips.add(
      const WeatherTip(
        en: 'Clear and dry — a good window for spraying and drying harvested crops.',
        my: 'ရာသီဥတုကြည်လင် ခြောက်သွေ့သည် — ဆေးဖျန်းခြင်းနှင့် ရိတ်သိမ်းသီးနှံ နှစ်ခြင်းအတွက် ကောင်းသည်။',
        tone: WeatherTipTone.clear,
      ),
    );
  }

  if (temp >= 34) {
    tips.add(
      const WeatherTip(
        en: 'Very hot — irrigate early morning or evening and watch young seedlings.',
        my: 'အလွန်ပူပြင်းသည် — မနက်စော သို့မဟုတ် ညနေ ရေလောင်းပြီး ပျိုးပင်များကို ဂရုစိုက်ပါ။',
        tone: WeatherTipTone.heat,
      ),
    );
  } else if (temp <= 16 && tips.length < 2) {
    tips.add(
      const WeatherTip(
        en: 'Cool morning — protect sensitive seedlings and delay early spraying.',
        my: 'မနက်ပိုင်း အေးသည် — နုနယ်သော ပျိုးပင်များကို ကာကွယ်ပြီး စောစောဆေးဖျန်းခြင်းကို ရွှေ့ဆိုင်းပါ။',
        tone: WeatherTipTone.cloudy,
      ),
    );
  } else if (tips.length < 2 && rainChance != null && rainChance >= 20) {
    tips.add(
      const WeatherTip(
        en: 'Check the sky before spraying — keep the sprayer ready for a dry window.',
        my: 'ဆေးမဖျန်းမီ ကောင်းကင်ကို ကြည့်ပါ — ခြောက်သွေ့သည့် အချိန်အတွက် ဆေးဖျန်းစက်ကို အသင့်ထားပါ။',
        tone: WeatherTipTone.watch,
      ),
    );
  }

  return tips.take(2).toList(growable: false);
}

/// One short shopping-focused action for the current weather, used on the
/// Shops tab so farmers know what supplies are useful right now.
WeatherTip shoppingTipForWeather(WeatherSnapshot snapshot) {
  final code = snapshot.weatherCode;
  final rainChance = snapshot.rainChancePercent;
  final temp = snapshot.temperatureCelsius;

  if (code >= 95) {
    return const WeatherTip(
      en: 'Storm coming — get crop protection and secure supplies before it hits.',
      my: 'မုန်တိုင်းလာနိုင်သည် — သီးနှံကာကွယ်ရေးပစ္စည်းနှင့် လိုအပ်သည်များကို ကြိုဝယ်ထားပါ။',
      tone: WeatherTipTone.storm,
    );
  }
  if (code >= 51 || (rainChance != null && rainChance >= 60)) {
    return const WeatherTip(
      en: 'Rain likely — buy fungicide and drainage supplies before it rains.',
      my: 'မိုးရွာနိုင်သည် — မှိုသတ်ဆေးနှင့် ရေစီးရေလာ ရှင်းလင်းရေးပစ္စည်းများကို မိုးမရွာမီ ဝယ်ထားပါ။',
      tone: WeatherTipTone.rain,
    );
  }
  if (temp >= 34) {
    return const WeatherTip(
      en: 'Very hot — stock up on water and seedling care supplies.',
      my: 'အလွန်ပူပြင်းသည် — ရေနှင့် ပျိုးပင်စောင့်ရှောက်ရေးပစ္စည်းများကို ကြိုဝယ်ထားပါ။',
      tone: WeatherTipTone.heat,
    );
  }
  if (code >= 2) {
    return const WeatherTip(
      en: 'Cloudy and mild — a good time to shop for weeding and pest-check supplies.',
      my: 'တိမ်ထူပြီး ရာသီဥတုသင့်တင့်သည် — ပေါင်းသုတ်ခြင်းနှင့် ပိုးမွှားစစ်ဆေးရေး ပစ္စည်းများအတွက် ကောင်းသည်။',
      tone: WeatherTipTone.cloudy,
    );
  }
  return const WeatherTip(
    en: 'Clear and dry — a good time to buy spraying and drying supplies.',
    my: 'ရာသီဥတုကြည်လင် ခြောက်သွေ့သည် — ဆေးဖျန်းခြင်းနှင့် နှစ်ခြင်းပစ္စည်းများအတွက် ကောင်းသည်။',
    tone: WeatherTipTone.clear,
  );
}

/// Neutral advice when weather cannot be loaded offline.
const WeatherTip kNeutralWeatherTip = WeatherTip(
  en: 'Check your crops and ask a nearby shop for advice today.',
  my: 'ယနေ့ သီးနှံများကို စစ်ဆေးပြီး အနီးဆိုင်တွင် အကြံဉာဏ် မေးပါ။',
  tone: WeatherTipTone.clear,
);
