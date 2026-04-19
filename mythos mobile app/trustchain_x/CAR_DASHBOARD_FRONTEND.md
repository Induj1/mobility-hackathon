# Car dashboard integration — **Frontend / mobile** reference

Give this document to whoever builds the **car dashboard** (web/tablet presenter UI) so they can **mirror** the **TRUSTCHAIN X** Flutter app: **Vehicle controls**, **NFC** access / unlock, **OTA update check** (NFC-gated), and **WebSocket**-driven telemetry.

**Related specs:** [BACKEND.md](BACKEND.md) (core API + `car_door` WebSocket), [backend1.md](backend1.md) (OEM REST + extra WebSocket types), [CAR_DASHBOARD_BACKEND.md](CAR_DASHBOARD_BACKEND.md) (what the server must do so both UIs stay in sync), [MOBILITY_MOBILE_APP.md](MOBILITY_MOBILE_APP.md) (Mobility OTA/NFC reference vs Trustchain parity).

---

## 1. Shared configuration

| Item | Where it lives (mobile) | Dashboard should use |
|------|-------------------------|-------------------------|
| API base URL | `lib/core/constants.dart` → `kTrustchainBaseUrl` (override: `--dart-define=TRUSTCHAIN_BASE_URL=https://…`) | Same host (e.g. ngrok), **no trailing slash** |
| Optional path prefix | `kApiPathPrefix` | Same value if your server mounts under `api/` |
| WebSocket URL | `lib/core/car_doors.dart` → `kWebSocketUrl` | **`wss://<host>/ws`** — **same** endpoint as the phone |
| JSON headers | All REST from `TrustchainApiService` | `Accept: application/json`, `Content-Type: application/json`, `ngrok-skip-browser-warning: true`, `User-Agent: TrustchainX/1.0` |

Door preview images: `GET {base}/static/{door}.jpeg` — see BACKEND.md §8 (`door` ids: `normal`, `front-left`, …).

---

## 2. How the mobile app refreshes after a tap

1. User taps a control on **Home → Vehicle controls** (`VehicleTelemetryCard` in `lib/widgets/vehicle_telemetry_card.dart`).
2. The app calls `TrustchainController` OEM helpers (`lib/providers/trustchain_controller.dart`).
3. On success, **`refresh()`** runs: it re-fetches **`GET …/vehicle-status`** (or per-vehicle variant after NFC), **`GET` logs**, optional alerts, then **`_refreshOemFeeds`**, which:
   - Uses `telemetry` embedded in `vehicle-status` **if present**;
   - Else tries **`GET …/vehicles/{id}/snapshot`**;
   - Then tries optional **`GET …/charge/session`**, **`GET …/climate`**, **`GET …/location`** (each may 404).
4. A SnackBar shows **“OEM request completed — refreshing”**.

**Implication for the dashboard:** if the backend updates canonical vehicle state **before** returning HTTP 200, the dashboard can **poll the same GETs** right after it receives its own WS event (or on a timer) and stay aligned with the phone.

---

## 2.5 NFC and OTA (what the phone does — mirror or react on the server)

| Flow | Mobile behaviour | Dashboard / server |
|------|------------------|---------------------|
| **Vehicle NFC** (Home → scan) | Reads NDEF (text, JSON `vehicle_id`, or URI — `nfc_vehicle_id_parser.dart`) → **`POST /nfc/scan`** → `applyNfcPayload` → optional **`POST /session/vehicle`** → **`lock.set` unlocked** unless a **pending OTA package** is queued → **result** screen. | **Phone:** `POST /nfc/scan` per BACKEND.md §15.1. **Dashboard:** poll **`GET /nfc/scan?vehicle_id=…`** (~2s) so the UI moves when the server marks the gate `ready` after that `POST` (BACKEND.md §15.2). Also broadcast **`vehicle_telemetry`** / WS if you use them. |
| **Pending OTA + NFC** | If **`update_available`** (WS) or **`POST …/updates/check`** response queued a **`package`**, the next **vehicle NFC** scan calls **`installPendingOta`** → optional **`POST …/updates/verify-pq`**, then **`POST …/updates/report`** with `installed: true`. | After **`updates/report`**, persist job state and emit **`update_available`** / **`vehicle_telemetry`** / pollable **`ota`** field (see [CAR_DASHBOARD_BACKEND.md](CAR_DASHBOARD_BACKEND.md) §3.5). |
| **Check for updates (NFC-only)** | Home **“Check for updates”** opens **`NfcScanScreen(purpose: installUpdate)`** — no direct **`POST …/updates/check`** without NFC. After scan: **`checkForUpdates(nfcAuthorized: true)`** → Mobility-style **`POST …/updates/check`** body (`device_id`, `current_version`, `device_type: "infotainment"`, `vehicle_id`). | On success, **broadcast `update_available`** (or expose OTA on GET) so the dashboard starts the same OTA UI the phone would show. |

---

## 3. Mobile → HTTP (what each button does)

All paths also try `api/` and `api/v1/` prefixes where applicable — see **`TrustchainApiService`** (`lib/services/trustchain_api_service.dart`) for exact fallback order.

| UI label | HTTP | Body / notes |
|----------|------|----------------|
| **Lock** | `POST /vehicles/{vehicle_id}/commands` | `{ "type": "lock.set", "payload": { "locked": true } }` + header **`X-Sensitive-Confirmed: true`** (demo bypass per backend1.md §9) |
| **Unlock** | **Button:** `POST …/vehicles/{id}/commands` directly. **NFC:** `POST /nfc/scan` then same `lock.set` + `X-Sensitive-Confirmed: true` after handshake (tag id drives `{id}`; see `applyNfcPayload` + `oemPostCommandForVehicle`). |
| **AC on** | same | `{ "type": "climate.set", "payload": { "on": true, "target_temp_c": 21.0 } }` |
| **AC off** | same | `{ "type": "climate.set", "payload": { "on": false } }` |
| **Flash lights** | same | `{ "type": "lights.flash", "payload": {} }` |
| **Charge 80%** | `POST /vehicles/{vehicle_id}/charge/limit` | `{ "limit_percent": 80 }` |
| **Load garage** | `GET /vehicles` | — |
| **Garage → Select** | `POST /session/vehicle` | `{ "vehicle_id": "<id>" }` then full **`refresh()`** |
| **NFC vehicle access** (Home NFC, not shortcuts) | `POST /nfc/scan` → … | Same as §2.5; then **`lock.set`** or **`installPendingOta`** per app logic (`nfc_validation_screen.dart`). |
| **Check for updates** | **`POST …/updates/check`** only after NFC (`installUpdate` purpose) | Body tries Mobility shape first: `device_id`, `current_version`, `device_type: "infotainment"`, `vehicle_id` — then legacy fallbacks (`TrustchainApiService.triggerUpdateCheck`). |
| **OTA report / PQ** (after NFC install gate) | `POST …/updates/verify-pq` (optional), `POST …/updates/report` | Called from `TrustchainController.installPendingOta`; paths may **404** on minimal backends. |

`{vehicle_id}` is the active vehicle (NFC session id if set, else dashboard `vehicle_id` from status).

---

## 4. WebSocket — what the phone listens for (dashboard should too)

Connect to **`kWebSocketUrl`** (`wss://<host>/ws`). Server sends **JSON text** frames.

| `type` | Purpose | Dashboard UI suggestion |
|--------|---------|-------------------------|
| **`update_available`** | `{ "type": "update_available", "vehicle_id", "package": { … } }` — emit after **`POST …/updates/check`** or when OTA is queued. | Instant OTA UI refresh. **Alternatively / additionally:** poll **`GET /nfc/scan`** (§15.2) for `update_ready` / `ota` (see [CAR_DASHBOARD_BACKEND.md](CAR_DASHBOARD_BACKEND.md) §3.5). |
| **`car_door`** | `{ "type": "car_door", "door": "front-left" }` | Update door diagram + swap hero image to `/static/{door}.jpeg` (same as mobile Home “Live vehicle”). |
| **`vehicle_telemetry`** | `{ "type": "vehicle_telemetry", "vehicle_id": "VH-001", "patch": { … } }` | **Merge** `patch` into your local `telemetry` object (same keys as backend1.md §1.1: `battery`, `climate`, `locks`, `location`, `online`, …). |
| **`command_result`** | `{ "type": "command_result", "vehicle_id", "command_id", "status" }` | Show toast / “last command” line (mobile shows e.g. `cmd_… → succeeded`). |
| **`vehicle_location`** | `{ "type": "vehicle_location", "vehicle_id", "lat", "lng", "updated_at", … }` | Update map pin / “Parked at” label. |
| **`security_alert`** *(if server emits)* | `{ "type": "security_alert", … }` | Mobile **Alerts** tab is primarily fed by **`GET /alerts`**; handle this type on the dashboard if your WS sends it. |

**Filtering:** ignore messages for a different `vehicle_id` than the vehicle your dashboard is presenting.

Full JSON shapes: **backend1.md §8**.

---

## 5. REST read model (for dashboard polling or initial load)

Use the **same** responses the mobile app parses so labels match pixel-for-logic:

| Data | Endpoints (try in order — see mobile code) |
|------|---------------------------------------------|
| **NFC / OTA gate (dashboard poll)** | **`GET nfc/scan`**, **`GET api/nfc/scan`** with `?vehicle_id=` — **read-only**; updates after phone **`POST /nfc/scan`** (and optional **`POST …/updates/check`**) — **BACKEND.md §15.2** |
| Security + optional `telemetry` (+ optional **`ota`** / pending-update blob if backend adds it) | `GET api/vehicle-status`, `vehicle-status`, `api/v1/vehicle-status` (+ per-id variants) |
| Full snapshot | `GET api/vehicles/{id}/snapshot`, `vehicles/{id}/snapshot`, … |
| Charge card | `GET …/vehicles/{id}/charge/session` |
| Climate | `GET …/vehicles/{id}/climate` |
| Parked location | `GET …/vehicles/{id}/location` |
| Garage | `GET …/vehicles` |

`telemetry` object shape: **backend1.md §1.1**.

---

## 6. Optional dev / “hacker dashboard” parity

The repo includes **`lib/screens/api_explorer_page.dart`** for manual route probes (`TrustchainController.apiExplorer*` methods). It is **not** mounted on the default **Home / Alerts / Logs** tab shell (`root_shell.dart`) — wire it behind a debug route or reuse its call list in your own tooling.

Optional dashboard HTTP the Explorer can mirror:

- `GET {base}dashboard/api/events`
- `GET {base}dashboard/api/stats`

If you implement these, document **event schema** in CAR_DASHBOARD_BACKEND.md so the dashboard can append rows when OEM commands land (see BACKEND.md §6.6).

---

## 7. Flutter source map (for code spelunking)

| Topic | File |
|-------|------|
| Vehicle control buttons | `lib/widgets/vehicle_telemetry_card.dart` |
| OEM refresh + WS + OTA pending | `lib/providers/trustchain_controller.dart` (`refresh`, `_refreshOemFeeds`, `onCarSocketJson`, `checkForUpdates`, `installPendingOta`, `applyNfcPayload`, …) |
| HTTP paths + headers + `updates/check` / report / verify-pq | `lib/services/trustchain_api_service.dart` |
| Door WebSocket + forward OEM frames | `lib/providers/car_door_controller.dart` |
| WS URL + static image URL | `lib/core/car_doors.dart` |
| Base URL + mock flag | `lib/core/constants.dart` |
| NFC scan UI + purposes | `lib/screens/nfc_scan_screen.dart`, `lib/nfc/nfc_scan_purpose.dart` |
| NFC handshake + unlock / update / OTA install branch | `lib/screens/nfc_validation_screen.dart` |
| NFC result UI | `lib/screens/nfc_result_screen.dart` |
| NDEF → vehicle id | `lib/nfc/nfc_ndef_reader.dart`, `lib/nfc/nfc_vehicle_id_parser.dart` |
| NFC / DNS user-facing errors | `lib/utils/nfc_backend_errors.dart` |
| Dev route probes (optional) | `lib/screens/api_explorer_page.dart` |

---

*End of frontend handoff — pair with [CAR_DASHBOARD_BACKEND.md](CAR_DASHBOARD_BACKEND.md).*
