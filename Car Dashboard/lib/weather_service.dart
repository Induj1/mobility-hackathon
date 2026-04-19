import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ota_config.dart';

/// Parsed snapshot from OpenWeather Current Weather API 2.5.
class CurrentWeather {
  const CurrentWeather({
    required this.summary,
    required this.description,
    required this.iconCode,
    required this.tempC,
    required this.feelsLikeC,
    required this.humidityPct,
    required this.windMs,
    required this.locationName,
  });

  final String summary;
  final String description;
  final String iconCode;
  final double tempC;
  final double feelsLikeC;
  final int humidityPct;
  final double windMs;
  final String locationName;

  String get iconUrl =>
      'https://openweathermap.org/img/wn/$iconCode@2x.png';
}

/// Fetches current conditions from https://openweathermap.org/api/current-weather-data
class WeatherService {
  Future<CurrentWeather?> fetchCurrent({
    double lat = kWeatherLat,
    double lon = kWeatherLon,
  }) async {
    final key = kOpenWeatherApiKey.trim();
    if (key.isEmpty) return null;

    final uri = Uri.https(
      'api.openweathermap.org',
      '/data/2.5/weather',
      <String, String>{
        'lat': lat.toString(),
        'lon': lon.toString(),
        'appid': key,
        'units': 'metric',
      },
    );

    final response = await http.get(uri);
    if (response.statusCode != 200) {
      return null;
    }

    try {
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      final weatherList = map['weather'] as List<dynamic>?;
      if (weatherList == null || weatherList.isEmpty) return null;
      final w = weatherList.first as Map<String, dynamic>;
      final main = map['main'] as Map<String, dynamic>?;
      final wind = map['wind'] as Map<String, dynamic>? ?? const {};
      if (main == null) return null;

      return CurrentWeather(
        summary: w['main'] as String? ?? '—',
        description: w['description'] as String? ?? '',
        iconCode: w['icon'] as String? ?? '02d',
        tempC: (main['temp'] as num).toDouble(),
        feelsLikeC: (main['feels_like'] as num?)?.toDouble() ??
            (main['temp'] as num).toDouble(),
        humidityPct: (main['humidity'] as num?)?.round() ?? 0,
        windMs: (wind['speed'] as num?)?.toDouble() ?? 0,
        locationName: map['name'] as String? ?? 'Location',
      );
    } catch (_) {
      return null;
    }
  }
}
