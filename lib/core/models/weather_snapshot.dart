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

  factory WeatherSnapshot.fromOpenMeteo(Map<String, dynamic> json) {
    final current = (json['current'] as Map<String, dynamic>? ?? const {});
    final temp = (current['temperature_2m'] as num?)?.toDouble() ?? 0.0;
    final code = (current['weather_code'] as num?)?.toInt() ?? 0;
    return WeatherSnapshot(
      temperatureCelsius: temp,
      weatherCode: code,
      fetchedAt: DateTime.now().toUtc(),
    );
  }
}
