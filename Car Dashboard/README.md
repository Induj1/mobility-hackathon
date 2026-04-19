# Mobility — Secure OTA infotainment demo

Flutter app that combines a **dark, car-style infotainment dashboard** with a **secure over-the-air (OTA) firmware update simulator**: WebSocket-driven updates, cryptographic validation (SHA-256, Ed25519, semantic version checks), optional **live weather**, a **map** pane, and **presenter-controlled car door** visuals synced from the backend.

**Backend REST/WebSocket contract + mobile NFC:** see **`BACKEND_MOBILE_NFC.md`**. **Who calls what:** **`MOBILE_APP_ENDPOINTS.md`** (Android/iOS Mobility app) · **`CAR_DASHBOARD_ENDPOINTS.md`** (separate presenter web dashboard).

---

## Features

| Area | Description |
|------|-------------|
| **Dashboard** | Large vehicle card, map with overlays, OTA status strip, Spotify-style now-playing card, weather card, bottom navigation, top status bar. |
| **OTA pipeline** | Push notification flow: download → hash check → signature verify → version check → success or threat UI; validation results can be reported to the backend. |
| **WebSocket** | Persistent connection with auto-reconnect; handles server message types (see below). |
| **Car door sync** | `car_door` messages update the vehicle image from `{backend}/static/{door}.jpeg` and show an orange **DOOR OPEN** state when any door is not `normal`. |
| **Weather** | OpenWeatherMap current conditions when `OPENWEATHER_API_KEY` is configured (`assets/env`, `.env`, or `--dart-define`). |
| **Map** | `flutter_map` + OSM tiles; custom user-agent for tile policy compliance. |
| **Feedback** | Optional UI sounds and haptics during connect / validation / success / block (see `ui_feedback.dart`). |
| **Apps tray** | Bottom **Apps** button opens a sheet; each shortcut opens an **in-app WebView** (e.g. Spotify, YouTube, Maps, TuneIn, Google Podcasts, Voice). Uses `webview_flutter` (+ web registration via `webview_platform_registrar*.dart` on **Flutter Web**). On **web**, only `loadRequest` is supported (no `setJavaScriptMode` / navigation delegate); some sites may refuse to render inside an iframe (`X-Frame-Options`). |

---

## Requirements

- **Flutter** SDK matching `pubspec.yaml` (`environment.sdk`, currently **Dart ^3.11**).
- **Network** access for WebSocket, firmware download, map tiles, OpenWeather (if enabled), and car static images from your backend.

---

## Quick start

```bash
cd mobility
flutter pub get
flutter run
```

For **web**:

```bash
flutter run -d chrome
```

After changing **assets** (e.g. `assets/env`), use a **full restart** so the asset bundle is refreshed.

---

## Configuration

### Backend and WebSocket

Compile-time defaults live in **`lib/ota_config.dart`** (`kBackendBaseUrl`, `kWebSocketUrl`). At startup, **`applyOtaEndpointsFromMergedEnv`** may replace them from (priority: **`--dart-define`** first, then merged env files):

- **`BACKEND_BASE_URL`** or **`BACKEND_URL`** — HTTPS (or HTTP) API base, no trailing slash.
- **`WEBSOCKET_URL`** or **`WS_URL`** — optional; if omitted, the app uses `wss://<host>/ws` (or `ws://` for `http://`).

Put these in **`assets/env`** (see **`assets/env.example`**) so **Android/iOS builds** pick up your live tunnel without editing Dart. The in-app **Backend settings** dialog can still override the HTTP base at runtime (`OtaAppController.backendUrl`); the **car door images** use that same base:

```text
{backendUrl}/static/normal.jpeg
{backendUrl}/static/front-left.jpeg
{backendUrl}/static/front-right.jpeg
{backendUrl}/static/back-left.jpeg
{backendUrl}/static/back-right.jpeg
{backendUrl}/static/boot.jpeg
{backendUrl}/static/engine.jpeg
```

HTTP requests that hit ngrok free tier should send headers from **`kNgrokJsonHeaders`** (includes `ngrok-skip-browser-warning`, `Accept`, and a `User-Agent` compatible with presenter/OEM expectations). The vehicle `Image.network` uses these headers.

For a **Trustchain X** presenter / car dashboard (web or tablet), see **`CAR_DASHBOARD_FRONTEND.md`**. To mirror **this Mobility** app only, use **`CAR_DASHBOARD_ENDPOINTS.md`** and **`BACKEND_MOBILE_NFC.md`**.

### NFC (Android / iOS builds only)

With the app in the **foreground**, an NFC tag discovery updates **`activeVehicleId`**. If an update is **waiting**, the same NFC tap **`POST`s `/nfc/scan`** with the scanned `vehicle_id`, then starts the phone-side download path. **Web / Flutter web** uses **`GET /nfc/status`** (or **`/api/nfc/status`**) on startup for a **vehicle locked** overlay, WebSocket **`update_pending_approval`** → awaiting NFC screen, then **`update_available`** to auto-install (with **Direct install** on the Update Available screen as a fallback). Otherwise a tap opens the live vehicle screen.

Write an **NDEF** tag with one of:

- Plain **Text** record: e.g. `VH-001` (matches `LETTER-DIGITS` style ids).
- **URI** with `?vehicle_id=VH-001` (or path segment that looks like a vehicle id).
- **JSON** text: `{"vehicle_id":"VH-001"}`.

Requires NFC hardware and NFC enabled in system settings.

### OpenWeather API key

Resolution order for **`kOpenWeatherApiKey`** (see `ota_config.dart`):

1. **`--dart-define=OPENWEATHER_API_KEY=…`** (compile-time; highest priority).
2. **`cacheOpenWeatherApiKeyFromBootstrap`** — filled at startup from merged env files (see `main.dart`).
3. **`flutter_dotenv`** — `OPENWEATHER_API_KEY` after `dotenv.testLoad`.

**Bundled env files** (see `pubspec.yaml` `assets:`):

| Asset | Role |
|-------|------|
| **`assets/env`** | Primary file for **web** and for merged keys on all platforms. Copy from `assets/env.example` and set `OPENWEATHER_API_KEY=`. |
| **`.env`** | Optional; merged on **non-web** after `assets/env` so local overrides work. |

**Important:** Do **not** add `assets/env` to `.gitignore`. If Flutter omits it from the asset bundle, the weather card will not see a key on web. `.env` remains gitignored for secrets you only keep locally.

Example run with define only:

```bash
flutter run --dart-define=OPENWEATHER_API_KEY=your_key_here
```

### Ed25519 public key (firmware trust)

The expected device public key hex is in **`lib/main.dart`** as `kPublicKeyHex` (used with `cryptography` for signature verification).

---

## WebSocket protocol (client)

The client listens for JSON messages. Supported types:

### `update_available`

Queues the firmware package and opens the **Update Available** screen. On **Android/iOS**, install runs only after an **NFC tag tap** (no automatic install). On **web/desktop**, the client **auto-installs** from this message (or use **Direct install** on Update Available); the tablet UI does not poll **Check for updates** (phones only).

Example shape (fields may match your backend):

```json
{
  "type": "update_available",
  "scenario_id": "optional-string",
  "reset_version_to": "1.0.0",
  "package": { }
}
```

`package` is parsed with **`FirmwarePackage.fromJson`** (`ota_models.dart`). Optional `reset_version_to` resets the simulated **current version** before processing. Optional top-level **`update_job_id`** is merged into the package model.

### `update_pending_approval` (web / desktop tablet only)

Opens **Awaiting NFC approval** with the same **`package`** shape as `update_available`, plus optional **`scenario_name`** / **`scenario`** / **`scenario_id`**. Download starts when **`update_available`** arrives next.

### `nfc_scan` (web / desktop tablet only)

Optional **`event`**, **`status`**, or **`result`** string: **`car_unlocked`** dismisses the vehicle lock overlay; **`update_approved`** is logged only ( **`update_available`** should follow).

### `car_door`

Drives the presenter / attacker dashboard → tablet **door visual**.

```json
{
  "type": "car_door",
  "door": "normal"
}
```

Allowed **`door`** values (invalid values fall back to `normal`):

- `normal`
- `front-left`
- `front-right`
- `back-left`
- `back-right`
- `boot`
- `engine`

When `door` is not `normal`, the vehicle card shows an **orange border** and **DOOR OPEN** banner and loads the matching **`/static/{door}.jpeg`** (including `boot` and `engine`).

### `security_alert`

Mythos / presenter security cue (e.g. PQ forgery demo).

```json
{
  "type": "security_alert",
  "reason": "Invalid post-quantum signature - potential forgery detected",
  "scenario": "pq_signature_forged"
}
```

Drives **`securityAlertTick`**, **`lastSecurityAlertReason`**, and the Mia / Mythos WebView (`/avatar/live`) plus a short warning tone. Mia is a **small top-right** panel (~180×220) so WebRTC and taps stay **inside** the WebView; **mic/camera** prompts are auto-granted on Android/iOS. **Web / `webview_flutter_web`:** Mia loads with **no custom request headers** so the iframe uses a normal `https://…` document (with headers, the plugin XHRs the HTML into a `data:` URL and root-relative `fetch('/avatar/ice-token')` fails). A post-load JS shim rewrites root-relative **`fetch`** / **`XMLHttpRequest`** to the real backend origin and merges **`ngrok-skip-browser-warning`**, **`Accept`**, and (where allowed) **`User-Agent`** on same-origin API calls so Mythos does not receive an HTML interstitial when parsing JSON (e.g. `Unexpected token '<', "<!DOCTYPE …"`). No `setJavaScriptMode` / `NavigationDelegate` / permission callback on web; Mythos readiness polling stops after the first error to avoid retry loops. **Ngrok + web iframe:** the shim cannot always fix free-tier interstitials inside the iframe; use a non-ngrok URL, paid ngrok, or click through once if Mia still shows HTML. **Mic / camera on web:** `webview_flutter_web` iframes need `allow="microphone *; …"` — `web/index.html` sets a permissive **Permissions-Policy** meta and a **MutationObserver** that patches `iframe[id^="webView"]` when Flutter inserts the WebView; keep that script if you customize `index.html`.

### `vehicle_telemetry`

Merge telemetry for the active vehicle (`OtaAppController.activeVehicleId`, default `VH-001`). Other `vehicle_id` values are ignored.

```json
{
  "type": "vehicle_telemetry",
  "vehicle_id": "VH-001",
  "patch": { "battery": { "percent": 82 }, "online": true }
}
```

### `command_result`

```json
{
  "type": "command_result",
  "vehicle_id": "VH-001",
  "command_id": "cmd_abc",
  "status": "succeeded"
}
```

Logged as `command_id → status`. If the frame includes **`patch`** or **`telemetry_patch`** (same shape as `vehicle_telemetry.patch`), those keys are **merged** into `vehicleTelemetry` so the vehicle hero can update lock/climate visuals immediately.

The vehicle card **HUD line** uses human-readable telemetry (battery, online, locked/unlocked, AC, location) — not the raw command id.

### `vehicle_location`

```json
{
  "type": "vehicle_location",
  "vehicle_id": "VH-001",
  "lat": 12.97,
  "lng": 77.59,
  "updated_at": "2026-04-18T12:00:00Z"
}
```

Updates parked coordinates shown on the vehicle card line when present.

---

## Project layout (main pieces)

| Path | Purpose |
|------|---------|
| `lib/main.dart` | App entry, dotenv bootstrap, `OtaAppController`, dashboard UI, OTA stage screens, vehicle/map/nav widgets. |
| `lib/ota_config.dart` | Backend URLs, ngrok headers, map user-agent, OpenWeather key getter, weather lat/lon. |
| `lib/ota_service.dart` | WebSocket client, reconnect, `onUpdateReceived`, `onCarDoorChanged`, `onConnectionChanged`. |
| `lib/ota_ws_connect.dart` | Platform-specific WebSocket open (IO vs web stub). |
| `lib/ota_models.dart` | `FirmwarePackage` and related models. |
| `lib/dashboard_weather_card.dart` | Weather card UI + fetch. |
| `lib/weather_service.dart` | OpenWeatherMap HTTP client. |
| `lib/ui_feedback.dart` | Sounds / haptics toggles. |
| `assets/env.example` | Template for `assets/env`. |

---

## OTA stages (`AppStage`)

The UI switches between:

- **dashboard** — main infotainment grid.
- **downloading** / **validating** — progress and check steps.
- **success** / **threatDetected** — outcome screens.

`OtaAppController` coordinates downloads via **`ApiService`** (`http`), computes **SHA-256** (`crypto`), verifies **Ed25519** signatures (`cryptography`), and compares **semver-style** versions.

---

## Tests

```bash
flutter test
```

Widget tests use `dotenv.testLoad` in `setUpAll`; they do not hit your real `main()` bootstrap. Map tile requests in tests may log `ClientException` (fake HTTP) — that is expected.

---

## Troubleshooting

| Issue | What to try |
|-------|-------------|
| Weather shows “set your API key” | Ensure `assets/env` exists, contains `OPENWEATHER_API_KEY=…`, is **not** gitignored, then full restart; or use `--dart-define`. |
| **`assets/.env` 404 on web** | This project uses **`assets/env`** (no leading dot in path) for reliable web bundling. |
| Map tiles fail / 400 | OSM requires a proper **User-Agent** (`kMapTileUserAgent`). On web, ad blockers or offline runs can block tiles. |
| WebSocket / OTA “Offline” on a real phone | The app ships a **demo** host in `ota_config.dart`; ngrok URLs die when the tunnel stops. Set **`BACKEND_BASE_URL`** in `assets/env` (see `assets/env.example`) to your live `https://…` base, rebuild the app, or use `flutter run --dart-define=BACKEND_BASE_URL=https://…`. WebSocket uses `wss://…/ws` derived from that base unless you set **`WEBSOCKET_URL`**. When the socket fails, the **OTA strip** shows a short **red** error (exception text). |
| Car images broken | Confirm `{backendUrl}/static/*.jpeg` exist and ngrok headers are sent (`kNgrokJsonHeaders`). |
| ngrok browser warning on HTTP | Headers in `kNgrokJsonHeaders` are applied where the app uses them; add the same to any new raw `http` calls if needed. |

---

## Security and secrets

- **Do not commit** real API keys or private keys. Use `assets/env` locally (unignored), `.env` locally (gitignored), or CI secrets with `--dart-define`.
- This repo is a **simulator / demo**; production ECU OTA would add secure boot, attestation, staged rollouts, and key rotation beyond this UI.

---

## License / publish

`publish_to: 'none'` in `pubspec.yaml` — adjust if you publish the package.

---

## Further reading

- [OpenStreetMap tile usage policy](https://operations.osmfoundation.org/policies/tiles/) (`kMapTileUserAgent`).
- [OpenWeather Current Weather API](https://openweathermap.org/api) (used by `weather_service.dart`).
