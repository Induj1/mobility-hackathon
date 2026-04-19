import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Set from [main] after reading bundled env files (avoids dotenv-only edge cases).
String _openWeatherKeyFromBootstrap = '';

/// Called during startup with merged `OPENWEATHER_API_KEY` from assets.
void cacheOpenWeatherApiKeyFromBootstrap(String key) {
  _openWeatherKeyFromBootstrap = key.trim();
}

/// Static car render: `{base}/static/<door>.jpeg` (doors, boot, engine, …).
String carDoorStaticImageUrl(String backendUrl, String door) {
  final base = backendUrl.trim().replaceAll(RegExp(r'/+$'), '');
  return '$base/static/$door.jpeg';
}

/// Demo default when no `BACKEND_BASE_URL` / `--dart-define` override is set.
/// Ngrok URLs expire when the tunnel stops — set your own in `assets/env` (see README).
const String kBackendBaseUrl =
    'https://vividly-unaccountable-naomi.ngrok-free.dev';

/// Demo default WebSocket URL (must match a live backend).
const String kWebSocketUrl =
    'wss://vividly-unaccountable-naomi.ngrok-free.dev/ws';

String? _runtimeBackendUrl;
String? _runtimeWebSocketUrl;

String _trimTrailingSlashes(String s) => s.trim().replaceAll(RegExp(r'/+$'), '');

/// `https://host` → `wss://host/ws`; `http://host` → `ws://host/ws`.
String deriveWebSocketUrlFromBackend(String backendBase) {
  final u = Uri.parse(_trimTrailingSlashes(backendBase));
  final wsScheme = u.scheme == 'http' ? 'ws' : 'wss';
  return Uri(
    scheme: wsScheme,
    host: u.host,
    port: u.hasPort ? u.port : null,
    path: '/ws',
  ).toString();
}

/// `wss://host/ws` → `https://host` (REST base, no path).
String deriveHttpBaseFromWebSocketUrl(String wsUrl) {
  final u = Uri.parse(wsUrl.trim());
  final httpScheme = u.scheme == 'ws' ? 'http' : 'https';
  return Uri(
    scheme: httpScheme,
    host: u.host,
    port: u.hasPort ? u.port : null,
  ).toString();
}

/// Apply after loading `assets/env` / `.env`. `--dart-define=BACKEND_BASE_URL` /
/// `--dart-define=WEBSOCKET_URL` override file values when non-empty.
void applyOtaEndpointsFromMergedEnv(Map<String, String> merged) {
  const defineBackend =
      String.fromEnvironment('BACKEND_BASE_URL', defaultValue: '');
  const defineWs = String.fromEnvironment('WEBSOCKET_URL', defaultValue: '');

  String? fileBackend(String key) {
    final v = merged[key]?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  final backend = defineBackend.trim().isNotEmpty
      ? defineBackend.trim()
      : (fileBackend('BACKEND_BASE_URL') ?? fileBackend('BACKEND_URL'));
  final wsRaw = defineWs.trim().isNotEmpty
      ? defineWs.trim()
      : (fileBackend('WEBSOCKET_URL') ?? fileBackend('WS_URL'));

  if (backend != null && backend.isNotEmpty) {
    _runtimeBackendUrl = _trimTrailingSlashes(backend);
    _runtimeWebSocketUrl = (wsRaw != null && wsRaw.isNotEmpty)
        ? wsRaw.trim()
        : deriveWebSocketUrlFromBackend(_runtimeBackendUrl!);
  } else if (wsRaw != null && wsRaw.isNotEmpty) {
    _runtimeWebSocketUrl = wsRaw.trim();
    _runtimeBackendUrl = deriveHttpBaseFromWebSocketUrl(_runtimeWebSocketUrl!);
  } else {
    _runtimeBackendUrl = null;
    _runtimeWebSocketUrl = null;
  }
}

/// REST base URL for firmware checks, static car images, etc.
String get otaResolvedBackendBaseUrl =>
    (_runtimeBackendUrl != null && _runtimeBackendUrl!.isNotEmpty)
        ? _runtimeBackendUrl!
        : kBackendBaseUrl;

/// WebSocket URL (same host as backend in most deployments).
String get otaResolvedWebSocketUrl =>
    (_runtimeWebSocketUrl != null && _runtimeWebSocketUrl!.isNotEmpty)
        ? _runtimeWebSocketUrl!
        : kWebSocketUrl;

/// OpenStreetMap tile policy — identifiable app + contact URL.
/// https://operations.osmfoundation.org/policies/tiles/
const String kMapTileUserAgent =
    'Mobility/1.0 (+https://github.com; com.example.mobility OTA demo)';

/// Headers required for ngrok free tier (HTTP + browser-like clients).
/// Matches presenter / OEM REST expectations (see CAR_DASHBOARD_FRONTEND.md).
const Map<String, String> kNgrokJsonHeaders = {
  'ngrok-skip-browser-warning': 'true',
  'Content-Type': 'application/json',
  'Accept': 'application/json',
  'User-Agent': 'Mobility/1.0 (Trustchain-compatible)',
};

/// OpenWeatherMap API key: compile-time
/// `--dart-define=OPENWEATHER_API_KEY=...` overrides `.env`.
String get kOpenWeatherApiKey {
  const fromDefine = String.fromEnvironment(
    'OPENWEATHER_API_KEY',
    defaultValue: '',
  );
  if (fromDefine.isNotEmpty) return fromDefine;
  if (_openWeatherKeyFromBootstrap.isNotEmpty) {
    return _openWeatherKeyFromBootstrap;
  }
  if (!dotenv.isInitialized) return '';
  return dotenv.env['OPENWEATHER_API_KEY']?.trim() ?? '';
}

/// Default coordinates for weather (same region as dashboard map center).
const double kWeatherLat = 12.9716;
const double kWeatherLon = 77.5946;
