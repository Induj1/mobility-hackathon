# Mobility **mobile app** (Android / iOS) — endpoints and NFC

This document describes what the **Mobility Flutter app** calls when built for **Android** or **iOS**. It is the mobile-specific companion to **`BACKEND_MOBILE_NFC.md`** (full request/response shapes and `package` fields).

**Source code:** `lib/main.dart` (`ApiService`, `OtaAppController`), `lib/ota_service.dart`, `lib/ota_config.dart`, `lib/ota_models.dart`, `lib/nfc_host_io.dart`, `lib/ota_ws_channel_io.dart`.

---

## Configuration

| Input | Purpose |
|-------|---------|
| `BACKEND_BASE_URL` / `BACKEND_URL` (env or `--dart-define`) | REST origin for OTA, static images, avatar. |
| `WEBSOCKET_URL` / `WS_URL` | WebSocket URL; if omitted, derived as `wss://<host>/ws` from the REST base. |

See `applyOtaEndpointsFromMergedEnv` in `lib/ota_config.dart`.

---

## REST — your OEM / OTA backend

All paths are resolved under **`{BACKEND_BASE_URL}`**. JSON requests use **`kNgrokJsonHeaders`** (`lib/ota_config.dart`) where applicable.

| Action | Method | Path(s) | Notes |
|--------|--------|-----------|--------|
| Check for updates | POST | `/api/updates/check` → `/updates/check` → `/api/v1/updates/check` | Tried **in order** until `2xx` + JSON. Body: `device_id`, **`vehicle_id`**, `current_version`, `device_type: "infotainment"`. |
| Download firmware | GET | `{download_url}` from package | Concatenated with backend base; binary body. |
| Verify PQ (optional) | POST | `/updates/verify-pq` | Only if package includes PQ metadata. |
| Report validation | POST | `/updates/report` | After validation flow; includes `installed`. |
| NFC scan registration | POST | `/api/nfc/scan` → `/nfc/scan` → `/api/v1/nfc/scan` | Mobile posts `{ "vehicle_id": "VH-001" }` when NFC is tapped for OTA authorization. |

**Details:** `BACKEND_MOBILE_NFC.md` § REST + §5 NFC + `FirmwarePackage` field table.

---

## WebSocket

| Item | Value |
|------|--------|
| URL | `otaResolvedWebSocketUrl` (e.g. `wss://host/ws`) |
| Transport | JSON text frames; `type` field routes handlers (`lib/ota_service.dart`). |

| `type` | Purpose |
|--------|---------|
| `update_available` | Queue package → **Update Available**; **phone** install runs only after NFC + **`POST /nfc/scan`**. **Web** auto-installs from this message (no NFC scan HTTP). |
| `update_pending_approval` | **Web / tablet:** **Awaiting NFC approval** screen until **`update_available`**. |
| `nfc_scan` | **Web / tablet:** `car_unlocked` dismisses lock overlay; `update_approved` is informational. |
| `car_door` | Door id for UI + `GET …/static/{door}.jpeg`. |
| `security_alert` | Mia + alert UI. |
| `vehicle_telemetry` | Merge `patch` when `vehicle_id` == `activeVehicleId`. |
| `command_result` | Command line + optional telemetry merge. |
| `vehicle_location` | Park coordinates when `vehicle_id` matches. |

**Examples:** `README.md` (WebSocket protocol).

---

## NFC + **`POST /nfc/scan`** (phone OTA gate)

| Behaviour | When |
|-----------|------|
| Sets **`activeVehicleId`** from NDEF | Every successful tag read. |
| Calls **`POST /nfc/scan`**, then **`installPendingPackage`** | Tag read while **`AppStage.updateAvailable`** and **`pendingPackage`** set. |
| Opens **full-screen live vehicle** | Tag read when no pending OTA install gate. |

**Tag formats** (NDEF): plain text vehicle id; URI with `vehicle_id` / `vehicleId` / `vehicle` query or path segment; JSON `{"vehicle_id":"VH-001"}` (see `_looksLikeVehicleId` in `lib/nfc_host_io.dart`).

**Web / desktop:** NFC host is a stub. No **`GET …/nfc/scan`** — OTA starts from **`update_pending_approval`** (awaiting NFC UI) then **`update_available`**, from **`update_available`** alone, or **Direct install** on Update Available; no in-app **Check for updates** on tablet (see **`CAR_DASHBOARD_ENDPOINTS.md`**).

---

## Other network calls (not your OEM server)

| Service | URL / usage |
|---------|----------------|
| OpenWeather | `GET https://api.openweathermap.org/data/2.5/weather` when `OPENWEATHER_API_KEY` is set (`lib/weather_service.dart`). |
| Map tiles | OSM via `flutter_map` (policy user-agent in `ota_config.dart`). |
| Apps tray | In-app WebViews to third-party HTTPS sites (Spotify, YouTube, etc.). |

---

## Related documents

| File | Use |
|------|-----|
| **`BACKEND_MOBILE_NFC.md`** | Full payloads, checklist, Mia/static URLs. |
| **`CAR_DASHBOARD_ENDPOINTS.md`** | Separate **presenter dashboard** (web) mirroring this backend. |
| **`CAR_DASHBOARD_FRONTEND.md`** | Trustchain X presenter / car dashboard handoff (separate codebase). |

---

## Optional: LLM / engineer prompt (copy-paste)

```
You are documenting or implementing the Mobility Flutter app on Android/iOS (lib/main.dart, lib/ota_service.dart, lib/ota_config.dart, lib/nfc_host_io.dart).

REST (ApiService) — all against BACKEND_BASE_URL:
1) POST update check — try in order until 2xx JSON: /api/updates/check, /updates/check, /api/v1/updates/check
   Body: { "device_id", "vehicle_id", "current_version", "device_type": "infotainment" }
   If update_available true, parse package per FirmwarePackage.fromJson (ota_models.dart).
2) On phone + Update Available + NFC tap: POST /nfc/scan paths with JSON { vehicle_id }.
3) GET {base}{download_url} — raw firmware; headers kNgrokJsonHeaders on HTTP client.
4) POST /updates/verify-pq — when package has pq_algorithm, pq_public_key, pq_signature; body { package_id, pq_public_key, pq_signature }; response valid: true.
5) POST /updates/report — after validation; includes validation_result map and installed boolean.

WebSocket — connect to otaResolvedWebSocketUrl; parse JSON by type: update_available, car_door, security_alert, vehicle_telemetry, command_result, vehicle_location (see ota_service.dart).

OTA UX on phone:
- update_available (WS or manual check) sets stage to Update Available; phone download starts only after NFC tap + POST /nfc/scan.
- NFC scan sets activeVehicleId from NDEF; if Update Available + pending package, POST /nfc/scan then download; else NFC opens full-screen vehicle view.

OTA UX on web (same repo, chrome): GET /nfc/status for lock overlay; update_pending_approval → awaiting NFC UI; update_available auto-starts install; nfc_scan car_unlocked dismisses overlay; no NFC scan POST; no Check for updates button on tablet.

Other client calls (not your OEM server):
- OpenWeather GET api.openweathermap.org/data/2.5/weather when OPENWEATHER_API_KEY is set
- Apps tray WebViews load third-party HTTPS URLs (Spotify, YouTube, etc.)

NFC read is device-local on phones only; **`POST /nfc/scan`** authorizes the phone download. Dashboard/web builds do not call NFC scan HTTP (see CAR_DASHBOARD_ENDPOINTS.md).
```
