import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/models/weather_snapshot.dart';
import 'package:taung_thu_meit_swe/core/services/weather/weather_advice_service.dart';

WeatherSnapshot _snap({double temp = 29, int code = 0, int? rain}) {
  return WeatherSnapshot(
    temperatureCelsius: temp,
    weatherCode: code,
    fetchedAt: DateTime.utc(2026, 12, 23),
    rainChancePercent: rain,
  );
}

void main() {
  test('storm gives a thunderstorm tip and adds heat advice when very hot', () {
    final tips = weatherTipsFor(_snap(code: 95, temp: 35));
    expect(tips, hasLength(2));
    expect(tips.map((t) => t.tone), [
      WeatherTipTone.storm,
      WeatherTipTone.heat,
    ]);
    expect(tips[0].en, contains('Thunderstorm'));
    expect(tips[0].my, contains('မိုးကြိုးမုန်တိုင်း'));
    expect(tips[1].en, contains('Very hot'));
    expect(tips[1].my, isNotEmpty);
  });

  test('storm in cool weather pairs with cool-morning advice', () {
    final tips = weatherTipsFor(_snap(code: 95, temp: 10));
    expect(tips, hasLength(2));
    expect(tips.map((t) => t.tone), [
      WeatherTipTone.storm,
      WeatherTipTone.cloudy,
    ]);
    expect(tips[1].en, contains('Cool morning'));
  });

  test('rain code and high rain chance both trigger the rain tip', () {
    final byCode = weatherTipsFor(_snap(code: 61, temp: 29));
    expect(byCode, hasLength(1));
    expect(byCode.single.tone, WeatherTipTone.rain);
    expect(byCode.single.en, contains('Rain likely'));
    expect(byCode.single.my, contains('မိုးရွာနိုင်သည်'));

    final byChance = weatherTipsFor(_snap(code: 0, temp: 29, rain: 65));
    expect(byChance, hasLength(2));
    expect(byChance.map((t) => t.tone), [
      WeatherTipTone.rain,
      WeatherTipTone.watch,
    ]);
    expect(byChance.first.en, contains('Rain likely'));
    expect(byChance.last.en, contains('Check the sky'));
  });

  test('moderate rain chance gives watch tips', () {
    final tips = weatherTipsFor(_snap(code: 0, temp: 29, rain: 45));
    expect(tips, hasLength(2));
    expect(tips.map((t) => t.tone), [
      WeatherTipTone.watch,
      WeatherTipTone.watch,
    ]);
    expect(tips.first.en, contains('Showers possible'));
    expect(tips.last.en, contains('Check the sky'));
  });

  test('low rain chance gives clear or cloudy tips', () {
    final clear = weatherTipsFor(_snap(code: 0, temp: 29, rain: 10));
    expect(clear, hasLength(1));
    expect(clear.single.tone, WeatherTipTone.clear);
    expect(clear.single.en, contains('Clear and dry'));
    expect(clear.single.my, contains('ရာသီဥတုကြည်လင်'));

    final cloudy = weatherTipsFor(_snap(code: 3, temp: 29));
    expect(cloudy, hasLength(1));
    expect(cloudy.single.tone, WeatherTipTone.cloudy);
    expect(cloudy.single.en, contains('Cloudy and mild'));
  });

  test('clear weather adds heat or cool advice as appropriate', () {
    final hot = weatherTipsFor(_snap(code: 1, temp: 35));
    expect(hot.map((t) => t.tone), [WeatherTipTone.clear, WeatherTipTone.heat]);
    expect(hot, hasLength(2));

    final cool = weatherTipsFor(_snap(code: 1, temp: 10));
    expect(cool.map((t) => t.tone), [
      WeatherTipTone.clear,
      WeatherTipTone.cloudy,
    ]);
    expect(cool.last.en, contains('Cool morning'));
  });

  test('every snapshot returns one or two bilingual deterministic tips', () {
    final samples = [
      _snap(code: 0, temp: 29, rain: 10),
      _snap(code: 0, temp: 35, rain: 65),
      _snap(code: 2, temp: 15, rain: 25),
      _snap(code: 61, temp: 40, rain: null),
      _snap(code: 95, temp: 5, rain: 90),
    ];
    for (final snapshot in samples) {
      final first = weatherTipsFor(snapshot);
      final second = weatherTipsFor(snapshot);
      expect(first.length, inInclusiveRange(1, 2));
      expect(first.map((t) => t.en).toList(), second.map((t) => t.en).toList());
      expect(first.map((t) => t.my).toList(), second.map((t) => t.my).toList());
      for (final tip in first) {
        expect(tip.en.trim(), isNotEmpty);
        expect(tip.my.trim(), isNotEmpty);
        expect(tip.en, isNot(tip.my));
      }
    }
  });

  test(
    'shopping weather tip maps conditions to actionable supplies advice',
    () {
      final storm = shoppingTipForWeather(_snap(code: 95, temp: 29));
      expect(storm.tone, WeatherTipTone.storm);
      expect(storm.en, contains('Storm coming'));
      expect(storm.my, contains('မုန်တိုင်း'));

      final rainByCode = shoppingTipForWeather(_snap(code: 61, temp: 29));
      expect(rainByCode.tone, WeatherTipTone.rain);
      expect(rainByCode.en, contains('fungicide'));
      expect(rainByCode.en, contains('drainage'));

      final rainByChance = shoppingTipForWeather(
        _snap(code: 0, temp: 29, rain: 70),
      );
      expect(rainByChance.tone, WeatherTipTone.rain);

      final hot = shoppingTipForWeather(_snap(code: 0, temp: 35));
      expect(hot.tone, WeatherTipTone.heat);
      expect(hot.en, contains('stock up on water'));
      expect(hot.my, isNotEmpty);

      final cloudy = shoppingTipForWeather(_snap(code: 3, temp: 29));
      expect(cloudy.tone, WeatherTipTone.cloudy);
      expect(cloudy.en, contains('weeding'));

      final clear = shoppingTipForWeather(_snap(code: 0, temp: 29, rain: 10));
      expect(clear.tone, WeatherTipTone.clear);
      expect(clear.en, contains('spraying'));
      expect(clear.en, isNot(clear.my));

      expect(kNeutralWeatherTip.en, contains('Check your crops'));
      expect(kNeutralWeatherTip.my, contains('သီးနှံများ'));
    },
  );
}
