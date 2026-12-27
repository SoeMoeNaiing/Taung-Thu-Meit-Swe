import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Raised when a seller cannot publish or queue a listing right now.
class MarketListingException implements Exception {
  const MarketListingException(this.code, this.message);

  /// One of `rate_limited` or `queue_full`.
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Result of checking a seller's local listing rate windows.
class MarketListingRateDecision {
  const MarketListingRateDecision.allowed()
    : allowed = true,
      scope = null,
      retryAfter = Duration.zero;

  const MarketListingRateDecision.limited({
    required this.scope,
    required this.retryAfter,
  }) : allowed = false;

  final bool allowed;

  /// Which window rejected the change: `minute` or `hour`.
  final String? scope;

  /// How long until the oldest blocking attempt leaves the window.
  final Duration retryAfter;
}

/// Local sliding-window guard for selling actions (publish/edit listings).
///
/// Prevents a seller from flooding the market or the offline queue. Storage is
/// best effort: malformed or unavailable prefs fail open so legitimate saves
/// are never blocked by local cache state.
class MarketListingRateGuard {
  MarketListingRateGuard({
    required this.prefs,
    DateTime Function()? clock,
    this.maxPerMinute = defaultMaxPerMinute,
    this.maxPerHour = defaultMaxPerHour,
    this.maxQueuedListings = defaultMaxQueuedListings,
  }) : _clock = clock ?? DateTime.now;

  static const String storageKey = 'market_listings_rate_v1';
  static const int defaultMaxPerMinute = 5;
  static const int defaultMaxPerHour = 20;
  static const int defaultMaxQueuedListings = 10;
  static const Duration minuteWindow = Duration(minutes: 1);
  static const Duration hourWindow = Duration(hours: 1);

  final SharedPreferences prefs;
  final DateTime Function() _clock;
  final int maxPerMinute;
  final int maxPerHour;
  final int maxQueuedListings;

  /// Checks the windows without recording an attempt.
  MarketListingRateDecision check(String sellerId) {
    final now = _clock().toUtc();
    final recentHour = _pruned(sellerId, now);
    final recentMinute = recentHour
        .where((stamp) => now.difference(stamp) < minuteWindow)
        .toList(growable: false);

    if (recentMinute.length >= maxPerMinute) {
      return MarketListingRateDecision.limited(
        scope: 'minute',
        retryAfter: _remaining(minuteWindow, now, recentMinute.first),
      );
    }
    if (recentHour.length >= maxPerHour) {
      return MarketListingRateDecision.limited(
        scope: 'hour',
        retryAfter: _remaining(hourWindow, now, recentHour.first),
      );
    }
    return const MarketListingRateDecision.allowed();
  }

  /// Checks the windows and records this attempt when allowed.
  Future<MarketListingRateDecision> reserve(String sellerId) async {
    final decision = check(sellerId);
    if (!decision.allowed) return decision;
    final now = _clock().toUtc();
    final stamps = _pruned(sellerId, now)..add(now);
    stamps.sort();
    await _write(sellerId, stamps);
    return decision;
  }

  List<DateTime> _pruned(String sellerId, DateTime now) {
    final stamps = _read(sellerId)
        .where((stamp) => now.difference(stamp) < hourWindow)
        .toList();
    stamps.sort();
    return stamps;
  }

  Duration _remaining(Duration window, DateTime now, DateTime oldest) {
    final remaining = window - now.difference(oldest);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  List<DateTime> _read(String sellerId) {
    try {
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return const <DateTime>[];
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const <DateTime>[];
      final entries = decoded[sellerId];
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

  Future<void> _write(String sellerId, List<DateTime> stamps) async {
    try {
      final map = <String, dynamic>{};
      final raw = prefs.getString(storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) map.addAll(Map<String, dynamic>.from(decoded));
      }
      map[sellerId] = [
        for (final stamp in stamps) stamp.millisecondsSinceEpoch,
      ];
      await prefs.setString(storageKey, jsonEncode(map));
    } catch (_) {
      // Rate limiting is a local best-effort guard; never block on storage.
    }
  }
}
