import 'dart:convert';

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperatureCelsius,
    required this.weatherCode,
    required this.fetchedAt,
    this.isFromCache = false,
  });

  final double temperatureCelsius;
  final int weatherCode;
  final DateTime fetchedAt;
  final bool isFromCache;

  WeatherSnapshot copyWith({
    double? temperatureCelsius,
    int? weatherCode,
    DateTime? fetchedAt,
    bool? isFromCache,
  }) {
    return WeatherSnapshot(
      temperatureCelsius: temperatureCelsius ?? this.temperatureCelsius,
      weatherCode: weatherCode ?? this.weatherCode,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      isFromCache: isFromCache ?? this.isFromCache,
    );
  }

  factory WeatherSnapshot.fromOpenMeteo(Map<String, dynamic> json) {
    final current = (json['current'] as Map<String, dynamic>? ?? const {});
    final temp = (current['temperature_2m'] as num?)?.toDouble() ?? 0.0;
    final code = (current['weather_code'] as num?)?.toInt() ?? 0;
    return WeatherSnapshot(
      temperatureCelsius: temp,
      weatherCode: code,
      fetchedAt: DateTime.now().toUtc(),
      isFromCache: false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'temperatureCelsius': temperatureCelsius,
    'weatherCode': weatherCode,
    'fetchedAt': fetchedAt.toIso8601String(),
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
