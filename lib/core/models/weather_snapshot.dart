import 'dart:convert';

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperatureCelsius,
    required this.weatherCode,
    required this.fetchedAt,
    this.isFromCache = false,
    this.rainChancePercent,
  });

  final double temperatureCelsius;
  final int weatherCode;
  final DateTime fetchedAt;
  final bool isFromCache;
  final int? rainChancePercent;

  WeatherSnapshot copyWith({
    double? temperatureCelsius,
    int? weatherCode,
    DateTime? fetchedAt,
    bool? isFromCache,
    int? rainChancePercent,
  }) {
    return WeatherSnapshot(
      temperatureCelsius: temperatureCelsius ?? this.temperatureCelsius,
      weatherCode: weatherCode ?? this.weatherCode,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      isFromCache: isFromCache ?? this.isFromCache,
      rainChancePercent: rainChancePercent ?? this.rainChancePercent,
    );
  }

  factory WeatherSnapshot.fromOpenMeteo(Map<String, dynamic> json) {
    final current = (json['current'] as Map<String, dynamic>? ?? const {});
    final temp = (current['temperature_2m'] as num?)?.toDouble() ?? 0.0;
    final code = (current['weather_code'] as num?)?.toInt() ?? 0;
    final daily = json['daily'] as Map<String, dynamic>?;
    final chances = daily?['precipitation_probability_max'] as List?;
    final rainChance = chances?.isNotEmpty == true
        ? (chances!.first as num?)?.toInt()
        : null;
    return WeatherSnapshot(
      temperatureCelsius: temp,
      weatherCode: code,
      fetchedAt: DateTime.now().toUtc(),
      isFromCache: false,
      rainChancePercent: rainChance,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'temperatureCelsius': temperatureCelsius,
    'weatherCode': weatherCode,
    'fetchedAt': fetchedAt.toIso8601String(),
    'rainChancePercent': rainChancePercent,
  };

  factory WeatherSnapshot.fromJson(
    Map<String, dynamic> json, {
    bool isFromCache = true,
  }) {
    return WeatherSnapshot(
      temperatureCelsius:
          (json['temperatureCelsius'] as num?)?.toDouble() ?? 0.0,
      weatherCode: (json['weatherCode'] as num?)?.toInt() ?? 0,
      fetchedAt:
          DateTime.tryParse(json['fetchedAt'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      isFromCache: isFromCache,
      rainChancePercent: (json['rainChancePercent'] as num?)?.toInt(),
    );
  }

  String encode() => jsonEncode(toJson());

  static WeatherSnapshot? tryDecode(String? raw, {bool isFromCache = true}) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return WeatherSnapshot.fromJson(decoded, isFromCache: isFromCache);
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
