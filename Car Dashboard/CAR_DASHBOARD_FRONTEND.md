# Car dashboard integration — **Frontend / mobile** reference

Give this document to whoever builds the **car dashboard** (web/tablet presenter UI) so they can **mirror** what the **TRUSTCHAIN X** Flutter app shows when users tap **Vehicle controls** on the phone.

**Related specs:** [BACKEND.md](BACKEND.md) (core API + `car_door` WebSocket), [backend1.md](backend1.md) (OEM REST + extra WebSocket types), [CAR_DASHBOARD_BACKEND.md](CAR_DASHBOARD_BACKEND.md) (what the server must do so both UIs stay in sync).

---

## 1. Shared configuration

| Item | Where it lives (mobile) | Dashboard should use |
|------|-------------------------|-------------------------|
| API base URL | `lib/core/constants.dart` → `kTrustchainBaseUrl` | Same host (e.g. ngrok), **no trailing slash** |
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

`{vehicle_id}` is the active vehicle (NFC session id if set, else dashboard `vehicle_id` from status).

---

## 4. WebSocket — what the phone listens for (dashboard should too)

Connect to **`kWebSocketUrl`** (`wss://<host>/ws`). Server sends **JSON text** frames.

| `type` | Purpose | Dashboard UI suggestion |
|--------|---------|-------------------------|
| **`update_available`** | `{ "type": "update_available", "vehicle_id", "package": { … } }` — server should emit after **`POST …/updates/check`** (phone NFC flow) or when an OTA job is queued. | Start / refresh OTA UI from `package`; there is **no** separate “NFC approval GET” — sync via WS or embedded **`ota`** on vehicle GETs (see [CAR_DASHBOARD_BACKEND.md](CAR_DASHBOARD_BACKEND.md) §3.5). |
| **`car_door`** | `{ "type": "car_door", "door": "front-left" }` | Update door diagram + swap hero image to `/static/{door}.jpeg` (same as mobile Home “Live vehicle”). |
| **`vehicle_telemetry`** | `{ "type": "vehicle_telemetry", "vehicle_id": "VH-001", "patch": { … } }` | **Merge** `patch` into your local `telemetry` object (same keys as backend1.md §1.1: `battery`, `climate`, `locks`, `location`, `online`, …). |
| **`command_result`** | `{ "type": "command_result", "vehicle_id", "command_id", "status" }` | Show toast / “last command” line (mobile shows e.g. `cmd_… → succeeded`). |
| **`vehicle_location`** | `{ "type": "vehicle_location", "vehicle_id", "lat", "lng", "updated_at", … }` | Update map pin / “Parked at” label. |

**Filtering:** ignore messages for a different `vehicle_id` than the vehicle your dashboard is presenting.

Full JSON shapes: **backend1.md §8**.

---

## 5. REST read model (for dashboard polling or initial load)

Use the **same** responses the mobile app parses so labels match pixel-for-logic:

| Data | Endpoints (try in order — see mobile code) |
|------|---------------------------------------------|
| Security + optional `telemetry` (+ optional **`ota`** / pending-update blob if backend adds it) | `GET api/vehicle-status`, `vehicle-status`, `api/v1/vehicle-status` (+ per-id variants) |
| Full snapshot | `GET api/vehicles/{id}/snapshot`, `vehicles/{id}/snapshot`, … |
| Charge card | `GET …/vehicles/{id}/charge/session` |
| Climate | `GET …/vehicles/{id}/climate` |
| Parked location | `GET …/vehicles/{id}/location` |
| Garage | `GET …/vehicles` |

`telemetry` object shape: **backend1.md §1.1**.

---

## 6. Optional “hacker dashboard” parity

The mobile **API Explorer** tab can call:

- `GET {base}dashboard/api/events`
- `GET {base}dashboard/api/stats`

If you implement these, document **event schema** in CAR_DASHBOARD_BACKEND.md so the dashboard can append rows when OEM commands land (see BACKEND.md §6.6).

---

## 7. Flutter source map (for code spelunking)

| Topic | File |
|-------|------|
| Vehicle control buttons | `lib/widgets/vehicle_telemetry_card.dart` |
| OEM refresh + WS handler | `lib/providers/trustchain_controller.dart` (`_refreshOemFeeds`, `onCarSocketJson`, `oemPostCommand`, …) |
| HTTP paths + headers | `lib/services/trustchain_api_service.dart` |
| Door WebSocket + forward OEM frames | `lib/providers/car_door_controller.dart` |
| WS URL + static image URL | `lib/core/car_doors.dart` |
| API Explorer OEM section | `lib/screens/api_explorer_page.dart` |

---

*End of frontend handoff — pair with [CAR_DASHBOARD_BACKEND.md](CAR_DASHBOARD_BACKEND.md).*
