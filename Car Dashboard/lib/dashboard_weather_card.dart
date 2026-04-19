import 'dart:async';

import 'package:flutter/material.dart';

import 'ota_config.dart';
import 'weather_service.dart';

/// Bottom-right glass card: live weather from OpenWeatherMap (requires API key).
class DashboardWeatherCard extends StatefulWidget {
  const DashboardWeatherCard({super.key});

  @override
  State<DashboardWeatherCard> createState() => _DashboardWeatherCardState();
}

class _DashboardWeatherCardState extends State<DashboardWeatherCard> {
  final _service = WeatherService();
  CurrentWeather? _data;
  String? _error;
  bool _loading = true;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _refreshTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      if (mounted) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (kOpenWeatherApiKey.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _data = null;
        _error = null;
      });
      return;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final result = await _service.fetchCurrent();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _data = result;
        _error = result == null ? 'Weather unavailable' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _data = null;
        _error = 'Network error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 28,
            spreadRadius: 0,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              decoration: BoxDecoration(
                color: const Color(0xFF0E1C31).withValues(alpha: 0.72),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.08),
                    const Color(0xFF0E1C31).withValues(alpha: 0.35),
                  ],
                ),
              ),
              child: _buildBody(context),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.white.withValues(alpha: 0.35),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (kOpenWeatherApiKey.trim().isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.wb_cloudy_outlined, color: Colors.blueGrey.shade200),
              const SizedBox(width: 8),
              const Text(
                'Weather',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Set your OpenWeather API key to show live conditions:',
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.65),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            'flutter run --dart-define=OPENWEATHER_API_KEY=…',
            style: TextStyle(
              fontSize: 10,
              color: Colors.lightBlueAccent.withValues(alpha: 0.9),
              fontFamily: 'monospace',
            ),
          ),
        ],
      );
    }

    if (_loading && _data == null) {
      return const SizedBox(
        height: 96,
        child: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    final d = _data;
    if (d == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Weather',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Text(
            _error ?? 'Could not load weather.',
            style: const TextStyle(fontSize: 12, color: Colors.white60),
          ),
          TextButton(
            onPressed: () => unawaited(_load()),
            child: const Text('Retry'),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Image.network(
                      d.iconUrl,
                      width: 52,
                      height: 52,
                      errorBuilder: (context, error, _) => Icon(
                        Icons.wb_sunny_outlined,
                        size: 44,
                        color: Colors.amber.shade200,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${d.tempC.round()}°C',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w300,
                              height: 1.0,
                            ),
                          ),
                          Text(
                            'Feels ${d.feelsLikeC.round()}°C',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  d.summary,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                Text(
                  _capitalizeWords(d.description),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    _miniStat(
                      Icons.water_drop_outlined,
                      '${d.humidityPct}% humidity',
                    ),
                    _miniStat(
                      Icons.air,
                      '${d.windMs.toStringAsFixed(1)} m/s wind',
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  d.locationName,
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _miniStat(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white54),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70)),
      ],
    );
  }

  static String _capitalizeWords(String s) {
    if (s.isEmpty) return s;
    return s.split(' ').map((w) {
      if (w.isEmpty) return w;
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    }).join(' ');
  }
}
