# ADR-005: Open-Meteo for weather
- Status: Accepted
- Context: Need Myanmar weather coverage without API keys or paid tiers.
- Decision: Use Open-Meteo (`https://api.open-meteo.com/v1/forecast`) behind `WeatherService` with `FakeWeatherService` and `CacheWeatherService` fallback.
