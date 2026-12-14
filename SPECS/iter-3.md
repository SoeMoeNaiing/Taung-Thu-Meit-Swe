# Iteration 3 Spec — Real Weather (Open-Meteo + Cache Fallback)

## Goal
Fetch live weather from Open-Meteo (`https://api.open-meteo.com/v1/forecast`) for a given latitude and longitude, cache the latest snapshot locally, and fall back gracefully to cached data when offline or when a request fails.

## Gate Checklist
- [ ] `OpenMeteoWeatherService` queries Open-Meteo with `temperature_2m,weather_code` and `timezone=Asia/Yangon`
- [ ] `CacheWeatherService` returns cached snapshot when offline or when `OpenMeteoWeatherService` throws
- [ ] Contract and fallback unit tests pass
- [ ] `flutter analyze` and `dart format` pass cleanly
