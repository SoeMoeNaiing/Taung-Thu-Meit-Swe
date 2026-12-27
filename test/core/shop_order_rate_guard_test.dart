import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_rate_guard.dart';

Future<SharedPreferences> _prefs([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  test(
    'allows up to the minute limit then blocks until the oldest expires',
    () async {
      var now = DateTime.utc(2026, 12, 27, 10);
      final guard = ShopOrderRateGuard(prefs: await _prefs(), clock: () => now);
      for (var i = 0; i < 5; i++) {
        final decision = await guard.reserve('farmer-1');
        expect(decision.allowed, isTrue);
      }
      expect(guard.check('farmer-1').allowed, isFalse);

      final blocked = await guard.reserve('farmer-1');
      expect(blocked.allowed, isFalse);
      expect(blocked.scope, 'minute');
      expect(blocked.retryAfter, ShopOrderRateGuard.minuteWindow);

      now = now.add(const Duration(seconds: 30));
      final stillBlocked = guard.check('farmer-1');
      expect(stillBlocked.allowed, isFalse);
      expect(stillBlocked.retryAfter, const Duration(seconds: 30));

      now = now.add(const Duration(seconds: 31));
      expect(guard.check('farmer-1').allowed, isTrue);
      expect((await guard.reserve('farmer-1')).allowed, isTrue);
    },
  );

  test('blocks by hour window after earlier minute attempts expire', () async {
    var now = DateTime.utc(2026, 12, 27, 10);
    final guard = ShopOrderRateGuard(
      prefs: await _prefs(),
      clock: () => now,
      maxPerMinute: 5,
      maxPerHour: 7,
    );
    for (var i = 0; i < 7; i++) {
      if (i == 5) now = now.add(const Duration(minutes: 2));
      final decision = await guard.reserve('farmer-1');
      expect(decision.allowed, isTrue);
    }

    final blocked = await guard.reserve('farmer-1');
    expect(blocked.allowed, isFalse);
    expect(blocked.scope, 'hour');
    expect(blocked.retryAfter, const Duration(minutes: 58));

    now = now.add(const Duration(minutes: 58));
    expect(guard.check('farmer-1').allowed, isTrue);
  });

  test('windows are tracked per farmer', () async {
    var now = DateTime.utc(2026, 12, 27, 10);
    final guard = ShopOrderRateGuard(
      prefs: await _prefs(),
      clock: () => now,
      maxPerMinute: 2,
    );
    await guard.reserve('farmer-1');
    await guard.reserve('farmer-1');
    expect(guard.check('farmer-1').allowed, isFalse);
    expect(guard.check('farmer-2').allowed, isTrue);
    expect((await guard.reserve('farmer-2')).allowed, isTrue);
    expect(guard.check('farmer-1').allowed, isFalse);
  });

  test('check never records an attempt', () async {
    final prefs = await _prefs();
    final guard = ShopOrderRateGuard(
      prefs: prefs,
      clock: () => DateTime.utc(2026, 12, 27),
      maxPerMinute: 1,
    );
    for (var i = 0; i < 5; i++) {
      expect(guard.check('farmer-1').allowed, isTrue);
    }
    expect(prefs.getString(ShopOrderRateGuard.storageKey), isNull);
  });

  test('malformed or unexpected storage fails open', () async {
    for (final raw in [
      'not json',
      '[]',
      '{"farmer-1":"bad"}',
      '{"farmer-1":["x",1]}',
    ]) {
      final guard = ShopOrderRateGuard(
        prefs: await _prefs({ShopOrderRateGuard.storageKey: raw}),
      );
      expect(guard.check('farmer-1').allowed, isTrue, reason: raw);
      expect((await guard.reserve('farmer-1')).allowed, isTrue, reason: raw);
    }
  });
}
