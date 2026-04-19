# Backend endpoints and mobile / NFC integration

This document lists what the **Mobility** Flutter app expects from your backend and how **NFC** ties in on the phone. Implementation references: `lib/main.dart` (`ApiService`, `OtaAppController`), `lib/ota_service.dart`, `lib/ota_config.dart`, `lib/ota_models.dart`, `lib/nfc_host_io.dart`.

---

## “Mobility dashboard” vs “mobile app” (same codebase)

There is **one** Mobility Flutter project. **`flutter run -d chrome`** (tablet-style dashboard in the browser) and **`flutter run`** on **Android/iOS** use the **same** `ApiService`, WebSocket client, map, weather, Mia WebView, and car image URLs. Your backend sees **one** class of client, not two different apps.

| What | Web / tablet “dashboard” | Android / iOS phone |
|------|---------------------------|---------------------|
| **WebSocket** `{WS_URL}` (e.g. `wss://host/ws`) | Yes — always | Yes — always |
| **REST** update check (`/api/updates/check` → … fallbacks) | Yes — “Check for updates” | Yes — same |
| **REST** `GET` firmware `download_url` | Yes — after **`update_available`** (auto) or **Install** | Yes — after **NFC tap** + **POST `/nfc/scan`** on Update Available |
| **REST** `POST /updates/verify-pq` | If package has PQ fields | Same |
| **REST** `POST /updates/report` | After validation run | Same |
| **`GET {backend}/static/{door}.jpeg`** | Yes — vehicle card | Yes |
| **`GET {backend}/avatar/live`** (WebView) | Yes — Mia panel | Yes |
| **OpenWeather** `api.openweathermap.org` | Yes — weather card | Yes |
| **Third-party sites** (Spotify, Maps, … in Apps tray WebViews) | Yes | Yes |
| **NFC** | Not available (stub) | **Local only** — no HTTP endpoint; sets `vehicle_id` and authorizes OTA install |

So: **every backend path below applies to both** web dashboard and mobile, except **NFC**, which is **not** an endpoint — it only changes client state (`activeVehicleId`, OTA install gate) on phones.

---

## Base URLs and configuration

| Source | Purpose |
|--------|---------|
| `BACKEND_BASE_URL` or `BACKEND_URL` in `assets/env` / `.env`, or `--dart-define=BACKEND_BASE_URL` | HTTPS (or HTTP) **REST** origin, no trailing slash required. |
| `WEBSOCKET_URL` or `WS_URL`, or `--dart-define=WEBSOCKET_URL` | Full WebSocket URL (e.g. `wss://host/ws`). If omitted, client derives `wss://<host>/ws` from the REST base (`ota_config.dart` → `deriveWebSocketUrlFromBackend`). |

**Default demo** (when env is empty): see `kBackendBaseUrl` / `kWebSocketUrl` in `lib/ota_config.dart`.

---

## HTTP headers (especially ngrok)

Most REST calls use **`kNgrokJsonHeaders`** (`lib/ota_config.dart`): `ngrok-skip-browser-warning`, `Content-Type: application/json`, `Accept: application/json`, `User-Agent: Mobility/1.0 (Trustchain-compatible)`.

**IO WebSocket** (`lib/ota_ws_channel_io.dart`) also sends `ngrok-skip-browser-warning` on the upgrade.

---

## REST endpoints the app calls

All paths are resolved against **`{BACKEND_BASE_URL}`** (see `_buildUri` in `lib/main.dart`).

### 1. Update check (POST) — tries paths **in order** until one succeeds

| Order | Path |
|-------|------|
| 1 | `/api/updates/check` |
| 2 | `/updates/check` |
| 3 | `/api/v1/updates/check` |

**Request JSON:**

```json
{
  "device_id": "tablet-demo-001",
  "vehicle_id": "VH-001",
  "current_version": "1.0.0",
  "device_type": "infotainment"
}
```

- `device_id`, **`vehicle_id`** (`activeVehicleId`), and `current_version` come from `OtaAppController` (defaults shown; you can align with your fleet model).

**Response JSON (when no update):**

- `update_available` is **not** `true` → client treats as “already up to date”.

**Response JSON (when update exists):**

```json
{
  "update_available": true,
  "package": { }
}
```

**`package` object** — fields consumed by `FirmwarePackage.fromJson` (`lib/ota_models.dart`):

| Field | Type | Required | Notes |
|-------|------|----------|--------|
| `package_id` | string | yes | |
| `version` | string | yes | Must be **newer** than `current_version` for client-side “version” step to pass. |
| `release_date` | string | yes | |
| `download_url` | string | yes | Path (leading `/`) or relative URL; client GETs `{BACKEND}{download_url}`. |
| `file_hash_sha256` | string | yes | Lowercase hex compared to downloaded bytes. |
| `signature_ed25519` | string | yes | Base64 Ed25519 over firmware bytes; verified with `kPublicKeyHex` in `lib/main.dart`. |
| `changelog` | string | no | |
| `file_size_bytes` | int | no | |
| `pq_algorithm` | string | no | If PQ trio present, client calls verify-pq (below). |
| `pq_public_key` | string | no | |
| `pq_signature` | string | no | |
| `update_job_id` | string | no | Copied from WebSocket `update_job_id` when present; optional de-dupe hint for dashboards. |

---

### 2. Firmware download (GET)

- **URL:** `{BACKEND_BASE_URL}{download_url}` from the package (same headers as other HTTP calls).
- **Success:** `2xx` stream body is the raw firmware blob used for hash + signature checks.

---

### 3. Post-quantum verify (POST)

| Path | Method |
|------|--------|
| `/updates/verify-pq` | POST |

**Request JSON:**

```json
{
  "package_id": "…",
  "pq_public_key": "…",
  "pq_signature": "…"
}
```

**Response:** JSON map with `"valid": true` for the PQ step to pass (`verifyPqSignature` in `lib/main.dart`).

---

### 4. Validation report (POST)

| Path | Method |
|------|--------|
| `/updates/report` | POST |

**Request JSON** (after local validation / install outcome):

```json
{
  "device_id": "…",
  "package_id": "…",
  "package_version": "…",
  "validation_result": {
    "hash_valid": true,
    "signature_valid": true,
    "pq_signature_valid": true,
    "version_valid": true,
    "overall_valid": true,
    "rejection_reason": null
  },
  "installed": true,
  "timestamp": "2026-04-17T12:00:00.000Z",
  "scenario": "manual_check or scenario_id from WS"
}
```

- `installed` is `true` only when `overall_valid` is true in the success path.

---

### 5. NFC OTA authorization — **Android/iOS POST only** (Mobility)

| Order | Path |
|-------|------|
| 1 | `/api/nfc/scan` |
| 2 | `/nfc/scan` |
| 3 | `/api/v1/nfc/scan` |

#### POST — register the scan (phone NFC tap)

On **Android/iOS**, when the user holds a tag while an update is **queued**, Mobility **`POST`**s the first matching path with JSON:

```json
{
  "vehicle_id": "VH-001"
}
```

- `vehicle_id` is the scanned tag’s id (`activeVehicleId`).

**POST response:** HTTP **`2xx`**; empty body OK. JSON with **`"denied": true`** → client stops (no download).

**Web / Flutter web (`flutter run -d chrome`):** Mobility does **not** call NFC **scan** GET/POST routes. The tablet build starts OTA from WebSocket **`update_available`** (or **Direct install** on Update Available); it does **not** offer **Check for updates** on web/desktop. See **`CAR_DASHBOARD_ENDPOINTS.md`**.

Your backend may still expose NFC-related GET routes for **other** dashboard clients; this repo’s web build does not use them.

---

## WebSocket (`/ws` by convention)

- **URL:** `otaResolvedWebSocketUrl` (e.g. `wss://host/ws`).
- **Messages:** one JSON object per message; field **`type`** discriminates handlers (`lib/ota_service.dart`).

**Types the client handles:**

| `type` | Role |
|--------|------|
| `update_available` | Includes `package` (+ optional `scenario_id`, `reset_version_to`, `update_job_id`). **Phone:** **Update Available** then NFC + **POST** (§5). **Tablet/web:** auto-download after this message (also used to leave **Awaiting NFC** after `update_pending_approval`). |
| `update_pending_approval` | **Tablet/web:** `package` + optional `scenario_name` / `scenario` / `scenario_id`, `vehicle_id`, `update_job_id` → **Awaiting NFC approval** UI until `update_available`. |
| `nfc_scan` | **Tablet/web:** optional `vehicle_id`; `event` / `status` / `result` = `car_unlocked` dismisses lock overlay; `update_approved` is informational. |
| `car_door` | `door` string for dashboard imagery. |
| `security_alert` | Optional `reason`, `scenario` → Mia + UI alert. |
| `vehicle_telemetry` | `vehicle_id` + `patch` object merged when `vehicle_id` matches `activeVehicleId`. |
| `command_result` | `vehicle_id`, `command_id`, `status`; optional telemetry patches. |
| `vehicle_location` | `vehicle_id`, `lat`, `lng`, `updated_at`. |

Full examples: **`README.md`** → “WebSocket protocol (client)”.

**Backend → mobile:** push `vehicle_telemetry` / `command_result` / `vehicle_location` with the same **`vehicle_id`** string the user selected via NFC (e.g. `VH-001`) so the dashboard filters match.

---

## Static assets and Mia (avatar)

| Usage | URL pattern |
|-------|-------------|
| Door / camera stills | `{BACKEND}/static/{door}.jpeg` — `door` ∈ `normal`, `front-left`, `front-right`, `back-left`, `back-right`, `boot`, `engine` (`carDoorStaticImageUrl` in `lib/ota_config.dart`). |
| Mia / Mythos live | `{BACKEND}/avatar/live` — WebView + WebRTC (`lib/dashboard_security_avatar.dart`). |

The Mobility **phone** uses **`POST …/nfc/scan`** (§5) to authorize download. The **tablet/web** build calls **`GET /nfc/status`** or **`GET /api/nfc/status`** on startup for **`car_locked`** (lock overlay only), not scan routes. The NFC tag itself still only sets **`activeVehicleId`** inside the app on phones.

---

## NFC on the mobile app (Android / iOS)

### What the backend must do

- Accept **`POST /nfc/scan`** (or fallback path) with `{ "vehicle_id": "VH-001" }` for **phone** OTA authorization.
- Ensure **`vehicle_id`** in WS messages and update-check bodies matches the ids encoded on tags.
- Serve REST + WS + static + `/avatar/live` as above so OTA and dashboard work after the user selects a vehicle.

### What the mobile app does (no new HTTP routes)

1. **NDEF tag** is read in the foreground (`lib/nfc_host_io.dart`).
2. Parsed **`vehicle_id`** is passed to `dispatchNfcVehicleScanned` → `OtaAppController.setActiveVehicleFromNfc`.
3. **If** an update is queued (`AppStage.updateAvailable` + `pendingPackage`): the same NFC tap runs **`POST /nfc/scan`** and starts the download path on **phone** only.
4. **Else:** app opens the full-screen live vehicle view for that id.

### Tag payload formats (encode one of these on the tag)

| Format | Example |
|--------|---------|
| **Plain text** record | `VH-001` — must match `_looksLikeVehicleId`: e.g. `LETTER(S)-ALNUM` like `VH-001`, or a 4–24 alnum id. |
| **URI** record | Query: `?vehicle_id=VH-001` (also `vehicleId` or `vehicle`). Or last **path** segment that looks like a vehicle id, e.g. `https://example.com/vehicle/VH-001`. |
| **JSON** text | `{"vehicle_id":"VH-001"}` (also accepts `vehicleId` / `id` keys). |

**Platform:** NFC session uses ISO14443 + ISO18092 polling; tag must expose **NDEF** where possible.

**Web / desktop:** NFC host is a **stub** — no hardware path; OTA is driven by **`update_pending_approval`** → **`update_available`**, or **`update_available`** alone, plus **Direct install** on Update Available; **no** in-app **Check for updates** on tablet; **no** NFC scan HTTP (optional **`GET /nfc/status`** for lock UI).

---

## Quick checklist for backend engineers

- [ ] Implement at least one of **`/api/updates/check`**, **`/updates/check`**, **`/api/v1/updates/check`** with the POST body / response shape above.
- [ ] Serve **`GET`** firmware bytes at `download_url` with success `2xx`.
- [ ] **`POST /updates/report`** accepts the validation payload.
- [ ] Optional PQ: **`POST /updates/verify-pq`** if packages include PQ fields.
- [ ] **`GET /ws`** (or your chosen path) WebSocket with JSON messages using **`type`** as in `ota_service.dart`.
- [ ] Static **`/static/*.jpeg`** for door states used by the UI.
- [ ] **`/avatar/live`** if Mia is enabled.
- [ ] Use consistent **`vehicle_id`** strings across NFC tags and **`vehicle_*`** WebSocket messages.
- [ ] Implement at least one **`POST …/nfc/scan`** path (§5) so **phones** can authorize OTA before download; **web** clients use **`update_available`** / update check instead (see **`CAR_DASHBOARD_ENDPOINTS.md`**).

---

## Related project docs

- **`README.md`** — env vars, WebSocket examples, Mia web caveats.
- **`MOBILE_APP_ENDPOINTS.md`** — Mobility **Android/iOS** client endpoints + NFC.
- **`CAR_DASHBOARD_ENDPOINTS.md`** — separate **presenter web** dashboard mirroring the same backend.
- **`CAR_DASHBOARD_FRONTEND.md`** — Trustchain X presenter / car dashboard handoff (§§1–7).
