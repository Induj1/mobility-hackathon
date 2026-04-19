# TRUSTCHAIN X

## 🚗 Problem Context

Modern vehicles are no longer mechanical systems — they are **software-defined platforms** that rely on Over-the-Air (OTA) updates for features, patches, and performance improvements.

However, OTA pipelines introduce a critical cybersecurity risk:

- Malicious firmware injection  
- Rogue update servers  
- Downgrade attacks to vulnerable versions  

A single compromised update can impact **entire fleets of vehicles**.

---

## 🛡️ Our Approach — Zero-Trust OTA

TRUSTCHAIN X implements a **zero-trust verification model directly on the vehicle**.

Instead of trusting the update source, the system enforces:

- Cryptographic verification (SHA-256 + Ed25519)
- Integrity validation
- Anti-rollback protection
- Real-time threat detection

> “The vehicle does not trust the update — it verifies it.”

---

## 😈 Attack & Defense Model

This system is designed to simulate and defend against real-world OTA threats.

### Simulated Attacks

- **Tampered Firmware**  
  Binary modified after signing → detected via hash mismatch  

- **Rogue Signature**  
  Firmware signed by attacker → signature verification fails  

- **Downgrade Attack**  
  Older vulnerable firmware pushed → blocked by version checks  

---

## 🛡️ Defense Mechanism

The mobile app reflects the vehicle’s decision:

- Update received  
- Validation pipeline executed  
- Any failure → immediate rejection  
- User notified in real-time  

This ensures **malicious updates are never executed**.

---

## 🎬 Live Demo Experience

The system is designed for a **multi-device interactive demo**:

1. A secure OTA update is pushed → system installs successfully  
2. An attacker injects a malicious update  
3. The vehicle detects tampering and blocks it  
4. The mobile app instantly receives:
   - 🚨 Alert notification  
   - Updated vehicle status  
   - Detailed verification logs  

---

## 💥 Key Moment

When an attack is triggered:

- UI switches to threat mode  
- Logs show exact failure step  
- Trust score drops  
- User is notified instantly  

---

> “Even when the backend is compromised, the vehicle refuses to trust the update.”

---

## 🔐 Security Architecture Summary

The system follows a layered verification model:

1. **Integrity (SHA-256)**  
   Ensures firmware is not modified

2. **Authenticity (Ed25519)**  
   Ensures firmware is from a trusted source

3. **Freshness (Version Check)**  
   Prevents rollback to vulnerable versions

4. **Zero-Trust Execution**  
   Updates are rejected unless ALL checks pass

---

## 🧬 Trust Score (User-Friendly Security)

Each update is evaluated and visualized as a **trust score**, making complex cryptographic validation understandable to users.

---

## 🌍 Real-World Impact

This system applies to:

- Electric Vehicles (EVs)
- Autonomous Driving Systems
- Connected IoT Devices
- Smart Mobility Platforms

---

## 🚀 Why This Stands Out

- Combines real-time UI + cryptographic security  
- Demonstrates live attack + defense  
- Uses zero-trust principles in embedded systems  
- Provides multi-device visibility (vehicle + mobile)  

---

> This is not just a mobile app — it is a real-time cybersecurity control system for vehicles.

---

**TRUSTCHAIN X** (this repository) is the Flutter companion app: it polls (and optionally mocks) a backend aligned with a tablet vehicle simulator, surfaces live status, verification framing, alerts, logs, and **real-time car door imagery** over WebSocket. The sections below document how the implementation maps to that story.

---

## Features

### Home — vehicle security dashboard

- **NFC vehicle access**: **Scan vehicle (NFC)** opens full-screen scan → animated validation pipeline → **result** view with trust score, logs, **simulate attack / safe update** (when not in mock mode), then return to tabs.
- **Vehicle identity**: vehicle ID, firmware version, last-update time (from API when provided).
- **Security posture**: status chip with color + label — **SECURE**, **THREAT DETECTED**, **VERIFYING**, or **LINKING…** while unknown.
- **Trust score card**: animated percentage bar plus breakdown rows (**Signature**, **Integrity**, **Version**) derived from status + score.
- **Quick actions**
  - **Check for updates** — `POST` to the configured update-check route(s).
  - **Refresh status** — immediate pull of vehicle + logs (+ optional alerts).
  - **Safe mode** — local UI toggle with a **SAFE MODE** badge (companion “restriction” state for demos).
- **Pull-to-refresh** on the home scroll view.
- **Data source banner** when using **compile-time mock**, **404-based demo fallback**, or **offline / network-error demo fallback** (explains why you are not on live API).

### Alerts

- Merged list from **optional `GET /alerts`** plus **client-derived** items on status transitions and “hot” log lines (blocked / failed / tamper / success patterns).
- **Color-coded** rows by severity (threat, warning, success, info).
- **Tap** an alert to open a **glass-style bottom sheet** with title, vehicle id, relative time, and optional detail.
- **Pull-to-refresh**.

### Activity / logs

- **Timeline** of verification-style events with **[HH:mm]** timestamps and **icons** (success / error / info) inferred from message text.
- Chronological ordering after fetch.
- **Pull-to-refresh**.

### Live vehicle — car door sync (WebSocket)

- Subscribes to **`wss://…/ws`** and handles messages shaped like `{ "type": "car_door", "door": "<id>" }`.
- Supported door ids: `normal`, `front-left`, `front-right`, `back-left`, `back-right`, `boot`, `engine`.
- **Image** loaded from **`{base}/static/{door}.jpeg`** with **ngrok skip-browser-warning** headers on `Image.network` (HTTP).
- **Reconnect** with a **3 second** delay after socket **done** or **error** (resilient to tunnel restarts).
- **Platform note**: on **Android / iOS / desktop**, the WebSocket handshake adds the ngrok header via `IOWebSocketChannel`. **Web** uses the browser WebSocket (custom headers are not available on the handshake).
- **Widget tests** use `CarDoorController(autoConnect: false)` so tests do not open real sockets.

### Networking & resilience

- **Base URL** and paths are centralized; HTTP client sends **`ngrok-skip-browser-warning: true`** and **`User-Agent: TrustchainX/1.0`**.
- **Route fallbacks** (on **HTTP 404** only) for common layouts, e.g. `api/vehicle-status` then `vehicle-status`, and similarly for **logs**, **alerts**, and **update check** `POST`.
- Optional **`kApiPathPrefix`** in `lib/core/constants.dart` for a global prefix (e.g. `api/`).
- **Polling** every **3 seconds** for vehicle + logs when on live API (or per-vehicle status after NFC).
- **Concurrent refresh guard** (mutex) to avoid overlapping polls / duplicate requests.
- **Demo / mock modes**
  - **`--dart-define=TRUSTCHAIN_MOCK_API=true`**: no TRUSTCHAIN HTTP traffic; embedded snapshot only.
  - **Automatic demo snapshot** if the vehicle API returns **404** for all probed paths, or if the client detects **offline / transport-style** failures — then polling stops hitting the network until app restart.

### UX & presentation

- **Consumer-friendly dark theme**: near-black background, white type, **red** accent, muted green/amber for status (minimal “glass” cards, no neon cyber look).
- **Glassmorphism** cards (`BackdropFilter` + translucent surfaces + borders).
- **Neon-styled** primary actions with subtle **press scale** feedback.
- **Animated trust** bar (`TweenAnimationBuilder`).
- **Threat feedback** when posture becomes threatening: **red border pulse**, **heavy haptic**, **system alert sound** (skipped in mock/demo-only paths where appropriate).
- **Typography** via **Google Fonts** (Inter) in theme.

### Architecture

- **State**: `ChangeNotifier` + **Provider** (`TrustchainController`, `CarDoorController`).
- **API**: `TrustchainApiService` — HTTP JSON, typed parsing, custom exceptions.
- **Models**: `AppState`, `VehicleStatusPayload`, `LogEntry`, `SecurityAlert`, enums for status / severity / log level.
- **Screens**: `RootShell` (bottom **NavigationBar**), `HomePage`, `AlertsPage`, `LogsPage`.
- **Widgets**: reusable glass card, neon button, animated trust bar, trust breakdown list.
- **Data**: `DemoTrustchainSnapshot` for mock / fallback content.
- **Sockets**: `car_socket.dart` + platform-specific `openCarWebSocket` implementation.

---

## Backend integration

**Full specification for API / WebSocket / static / CORS / ngrok:** **[BACKEND.md](BACKEND.md)** — send that file to anyone implementing or changing the server.

### Server-side features the backend should expose

| Feature | What to build | Mobile use |
|--------|----------------|------------|
| **Vehicle status API** | `GET` JSON: id, `status`, firmware, `trust_score`, optional `last_update` | Home dashboard, threat pulse, trust card |
| **Verification logs API** | `GET` JSON array or `{ logs \| events \| timeline }` | Activity timeline + derived alerts |
| **Update check API** | `POST` (2xx); body includes Mobility-style `device_id`, `current_version`, `device_type: "infotainment"`, plus `vehicle_id` | “Check for updates” **only after NFC**; response may queue `package` |
| **OTA report / PQ** *(optional)* | `POST …/updates/report`, `POST …/updates/verify-pq` | After NFC install gate, client reports `installed` |
| **Security alerts API** *(optional)* | `GET` list of `{ title, vehicle_id, timestamp, severity, detail? }` | Alerts tab (404 = app uses derived alerts only) |
| **Car door WebSocket** | `wss://…/ws` broadcast `{ "type": "car_door", "door": "<id>" }` | Live vehicle image + “door open” banner |
| **OTA WebSocket** | `{ "type": "update_available", "package": { … } }` | Home banner; install only after NFC scan (see `TrustchainController`) |
| **Car static images** | `GET /static/<door>.jpeg` for seven `door` ids | `Image.network` with ngrok header |
| **NFC scan** | `POST /nfc/scan` with `{ "vehicle_id": "…" }` | Scan → validation → result; then polls `GET …/vehicle-status/{id}` every **3s** |
| **Simulate attack / safe** | `POST /simulate-attack/{id}`, `POST /simulate-safe-update/{id}` | Buttons on NFC **result** screen for live demos |
| **Ngrok compatibility** | Honor `ngrok-skip-browser-warning: true` on REST + image; WS headers on native | Avoid interstitial HTML / failed upgrades |
| **CORS (Flutter web)** | Allow methods + headers used by the app | Browser can call REST and load images |
| **Attack / defense demo** | Flip `status` to `THREAT`, append failure logs, lower trust on bad OTA | Multi-device “attack moment” |

### Route summary (app probe order on 404)

| Action | Method | Paths tried (404 → next) |
|--------|--------|---------------------------|
| Vehicle status | GET | `api/vehicle-status`, `vehicle-status`, `api/v1/vehicle-status` |
| Logs | GET | `api/logs`, `logs`, `api/v1/logs` |
| Alerts (optional) | GET | `api/alerts`, `alerts`, `api/v1/alerts` |
| Update check | POST | `api/updates/check`, `updates/check`, `api/v1/updates/check` |
| NFC handshake | POST | `nfc/scan`, `api/nfc/scan` |
| Vehicle status (NFC session) | GET | `api/vehicle-status/{id}`, `vehicle-status/{id}`, `api/v1/vehicle-status/{id}` |
| Simulate attack | POST | `simulate-attack/{id}`, `api/simulate-attack/{id}` |
| Simulate safe update | POST | `simulate-safe-update/{id}`, `api/simulate-safe-update/{id}` |
| Car door stream | WebSocket | `wss://<host>/ws` |
| Car images | GET | `https://<host>/static/<door>.jpeg` |

Example vehicle JSON:

```json
{
  "vehicle_id": "VH-001",
  "status": "SECURE",
  "current_version": "1.0.0",
  "trust_score": 92,
  "last_update": "2026-04-18T12:00:00.000Z"
}
```

Flutter URL constants:

- `lib/core/constants.dart` — TRUSTCHAIN HTTP base (trailing `/`), `kApiPathPrefix`, mock define, poll interval.
- `lib/core/car_doors.dart` — image base (no trailing slash), `kWebSocketUrl`.

---

## Configuration

| Constant / flag | Location | Purpose |
|-----------------|----------|---------|
| `kTrustchainBaseUrl` | `lib/core/constants.dart` | HTTPS base for TRUSTCHAIN REST (trailing `/`). |
| `kApiPathPrefix` | same | Prefix prepended to REST path candidates. |
| `TRUSTCHAIN_MOCK_API` | compile-time `--dart-define` | Skips all TRUSTCHAIN HTTP; uses demo snapshot only. |
| `kBackendBaseUrl`, `kWebSocketUrl` | `lib/core/car_doors.dart` | Car images + door WebSocket. |

---

## Run

```bash
cd trustchain_x
flutter pub get
flutter run
```

**Web (Chrome)** — if you want **no** TRUSTCHAIN HTTP calls (cleaner console during backend work):

```bash
flutter run -d chrome --dart-define=TRUSTCHAIN_MOCK_API=true
```

**Windows desktop** target needs the **Visual Studio** “Desktop development with C++” workload for `flutter run -d windows`.

**Android**: `INTERNET` is declared in `AndroidManifest.xml`; launcher label is **TRUSTCHAIN X**.

---

## Tests

```bash
flutter test
```

Widget test provisions **`CarDoorController(autoConnect: false)`** so no live WebSocket is opened under `flutter_test`.

---

## Dependencies (high level)

- `http` — REST client.
- `provider` — app + feature controllers.
- `google_fonts` — Inter text theme.
- `intl` — date / time formatting on home.
- `web_socket_channel` — car door WebSocket stream.
- `nfc_manager` — NFC tag read (Android / iOS; web shows “use a phone” message).

---

## Project layout (lib)

```
lib/
  app.dart                 # MultiProvider + MaterialApp
  main.dart
  core/
    constants.dart         # REST base, prefix, mock define, poll interval
    car_doors.dart         # Car base URL, WS URL, image URL helper, ngrok map
    theme_tokens.dart
  data/
    demo_trustchain_snapshot.dart
  models/
    app_state.dart
    log_entry.dart
    security_alert.dart
    vehicle_status.dart
  providers/
    trustchain_controller.dart
    car_door_controller.dart
  services/
    trustchain_api_service.dart
    car_socket.dart        # conditional WebSocket factory
    car_socket_open_*.dart
  screens/
    root_shell.dart
    home_page.dart
    alerts_page.dart
    logs_page.dart
  theme/
    trustchain_theme.dart
  widgets/
    glass_card.dart
    neon_button.dart
    animated_trust_bar.dart
    trust_breakdown_row.dart
```

At repo root:

- **[BACKEND.md](BACKEND.md)** — full HTTP / WebSocket / static / CORS / ngrok spec for backend engineers (copy or attach when opening server-side tickets).

---

## License / status

Private demo project (`publish_to: 'none'` in `pubspec.yaml`). Adjust backend URLs and routes to match your deployed simulator and API.
