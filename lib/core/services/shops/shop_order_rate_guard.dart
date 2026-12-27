import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Result of checking a farmer's local checkout rate windows.
class ShopOrderRateDecision {
  const ShopOrderRateDecision.allowed()
    : allowed = true,
      scope = null,
      retryAfter = Duration.zero;

  const ShopOrderRateDecision.limited({
    required this.scope,
    required this.retryAfter,
  }) : allowed = false;

  final bool allowed;

  /// Which window rejected the order: `minute` or `hour`.
  final String? scope;

  /// How long until the oldest blocking attempt leaves the window.
  final Duration retryAfter;
}

/// Local sliding-window guard for shop checkout attempts.
///
/// Mirrors the server-side `orders:global` limiter so a farmer gets immediate
/// feedback and cannot flood the offline queue. Storage is best effort: cache
/// failures fail open so legitimate checkouts are never blocked by prefs.
class ShopOrderRateGuard {
  ShopOrderRateGuard({
    required this.prefs,
    DateTime Function()? clock,
    this.maxPerMinute = defaultMaxPerMinute,
    this.maxPerHour = defaultMaxPerHour,
    this.maxQueuedOrders = defaultMaxQueuedOrders,
  }) : _clock = clock ?? DateTime.now;

  static const String storageKey = 'shop_orders_rate_v1';
  static const int defaultMaxPerMinute = 5;
  static const int defaultMaxPerHour = 30;
  static const int defaultMaxQueuedOrders = 10;
  static const Duration minuteWindow = Duration(minutes: 1);
  static const Duration hourWindow = Duration(hours: 1);

  final SharedPreferences prefs;
  final DateTime Function() _clock;
  final int maxPerMinute;
  final int maxPerHour;
  final int maxQueuedOrders;

  /// Checks the windows without recording an attempt.
  ShopOrderRateDecision check(String userId) {
    final now = _clock().toUtc();
    final recentHour = _pruned(userId, now);
    final recentMinute = recentHour
        .where((stamp) => now.difference(stamp) < minuteWindow)
        .toList(growable: false);

    if (recentMinute.length >= maxPerMinute) {
      return ShopOrderRateDecision.limited(
        scope: 'minute',
        retryAfter: _remaining(minuteWindow, now, recentMinute.first),
      );
    }
    if (recentHour.length >= maxPerHour) {
      return ShopOrderRateDecision.limited(
        scope: 'hour',
        retryAfter: _remaining(hourWindow, now, recentHour.first),
      );
    }
    return const ShopOrderRateDecision.allowed();
  }

  /// Checks the windows and records this attempt when allowed.
  Future<ShopOrderRateDecision> reserve(String userId) async {
    final decision = check(userId);
    if (!decision.allowed) return decision;
    final now = _clock().toUtc();
    final stamps = _pruned(userId, now)..add(now);
    stamps.sort();
    await _write(userId, stamps);
    return decision;
  }

  List<DateTime> _pruned(String userId, DateTime now) {
    final stamps = _read(userId)
        .where((stamp) => now.difference(stamp) < hourWindow)
        .toList();
    stamps.sort();
    return stamps;
  }

  Duration _remaining(Duration window, DateTime now, DateTime oldest) {
    final remaining = window - now.difference(oldest);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  List<DateTime> _read(String userId) {
    try {
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return const <DateTime>[];
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const <DateTime>[];
      final entries = decoded[userId];
      if (entries is! List) return const <DateTime>[];
      return [
        for (final entry in entries)
          if (entry is num)
            DateTime.fromMillisecondsSinceEpoch(entry.toInt(), isUtc: true),
      ];
    } catch (_) {
      return const <DateTime>[];
    }
  }

  Future<void> _write(String userId, List<DateTime> stamps) async {
    try {
      final map = <String, dynamic>{};
      final raw = prefs.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) map.addAll(Map<String, dynamic>.from(decoded));
      }
      map[userId] = [for (final stamp in stamps) stamp.millisecondsSinceEpoch];
      await prefs.setString(storageKey, jsonEncode(map));
    } catch (_) {
      // Rate limiting is a local best-effort guard; never block on storage.
    }
  }
}
