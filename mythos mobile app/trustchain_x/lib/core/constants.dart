/// Backend HTTP origin (ngrok). **No trailing slash** — paths are joined with `/`.
///
/// Override: `--dart-define=TRUSTCHAIN_BASE_URL=https://YOUR-subdomain.ngrok-free.dev`
const String kBackendBaseUrl = String.fromEnvironment(
  'TRUSTCHAIN_BASE_URL',
  defaultValue: 'https://vividly-unaccountable-naomi.ngrok-free.dev',
);

/// Realtime WebSocket URL (companion + vehicle sync).
///
/// Override: `--dart-define=TRUSTCHAIN_WS_URL=wss://YOUR-subdomain.ngrok-free.dev/ws`
const String kWebSocketUrl = String.fromEnvironment(
  'TRUSTCHAIN_WS_URL',
  defaultValue: 'wss://vividly-unaccountable-naomi.ngrok-free.dev/ws',
);

/// Alias for legacy HTTP client naming.
const String kTrustchainBaseUrl = kBackendBaseUrl;

/// If your server mounts routes under a prefix, set it here (e.g. `api/`).
const String kApiPathPrefix = '';

/// Compile-time mock: `flutter run --dart-define=TRUSTCHAIN_MOCK_API=true`
const bool kTrustchainUseMockApi = bool.fromEnvironment(
  'TRUSTCHAIN_MOCK_API',
  defaultValue: false,
);

/// Logical mobile device id sent on OTA check / report requests.
const String kTrustchainDeviceId = String.fromEnvironment(
  'TRUSTCHAIN_DEVICE_ID',
  defaultValue: 'tablet-demo-001',
);

/// Live polling interval for vehicle + logs when connected to backend.
const Duration kPollInterval = Duration(seconds: 3);
