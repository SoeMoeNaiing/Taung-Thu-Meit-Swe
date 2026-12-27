import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taung_thu_meit_swe/features/market/market_listing_rate_guard.dart';

Future<SharedPreferences> _prefs([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  test('minute window blocks and recovers after the oldest expires', () async {
    var now = DateTime.utc(2026, 12, 27, 10);
    final guard = MarketListingRateGuard(
      prefs: await _prefs(),
      clock: () => now,
      maxPerMinute: 2,
    );
    expect((await guard.reserve('farmer-1')).allowed, isTrue);
    expect((await guard.reserve('farmer-1')).allowed, isTrue);

    final blocked = await guard.reserve('farmer-1');
    expect(blocked.allowed, isFalse);
    expect(blocked.scope, 'minute');
    expect(blocked.retryAfter, MarketListingRateGuard.minuteWindow);

    now = now.add(const Duration(minutes: 1, seconds: 1));
    expect((await guard.reserve('farmer-1')).allowed, isTrue);
  });

  test('hour window blocks after minute attempts clear', () async {
    var now = DateTime.utc(2026, 12, 27, 10);
    final guard = MarketListingRateGuard(
      prefs: await _prefs(),
      clock: () => now,
      maxPerMinute: 5,
      maxPerHour: 7,
    );
    for (var i = 0; i < 7; i++) {
      if (i == 5) now = now.add(const Duration(minutes: 2));
      expect((await guard.reserve('farmer-1')).allowed, isTrue);
    }
    final blocked = guard.check('farmer-1');
    expect(blocked.allowed, isFalse);
    expect(blocked.scope, 'hour');
    expect(blocked.retryAfter, const Duration(minutes: 58));

    now = now.add(const Duration(minutes: 58));
    expect(guard.check('farmer-1').allowed, isTrue);
  });

  test('sellers are isolated and malformed storage fails open', () async {
    final prefs = await _prefs({
      MarketListingRateGuard.storageKey: '{"farmer-2":"broken"}',
    });
    final guard = MarketListingRateGuard(
      prefs: prefs,
      clock: () => DateTime.utc(2026, 12, 27, 10),
      maxPerMinute: 1,
    );
    expect((await guard.reserve('farmer-1')).allowed, isTrue);
    expect(guard.check('farmer-1').allowed, isFalse);
    expect((await guard.reserve('farmer-2')).allowed, isTrue);
  });
}
