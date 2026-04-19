# TRUSTCHAIN X — Backend integration guide

This document is for **engineers implementing or changing the API** that powers the **TRUSTCHAIN X** Flutter companion. It lists every **HTTP route**, **WebSocket** behavior, **static asset**, and **cross-origin (CORS)** requirement the mobile app relies on.

**Optional OEM-class APIs** (charging, climate, locks, telemetry snapshot, async commands, garage, push, extra WebSocket types): see **`backend1.md`** — addendum for backend teams; not yet required by the shipped Flutter client.

---

## 1. Base URLs (must stay in sync with the app)

The Flutter app reads:

| Constant | File | Example |
|----------|------|---------|
| HTTPS base for TRUSTCHAIN REST | `lib/core/constants.dart` → `kTrustchainBaseUrl` | `https://<your-host>` (**no trailing slash**) |
| HTTPS origin for car images | `lib/core/car_doors.dart` → `kBackendBaseUrl` (getter) | Same host, normalized |
| WebSocket URL | `lib/core/car_doors.dart` → `kWebSocketUrl` (getter) | `wss://<your-host>/ws` |

**Recommendation:** use one hostname (e.g. ngrok) for **REST + WebSocket + static** so the tablet simulator and phone stay aligned.

---

## 2. Ngrok & HTTP headers

### 2.1 All JSON REST requests from the app

Every `GET` / `POST` from `TrustchainApiService` sends:

| Header | Value |
|--------|--------|
| `Accept` | `application/json` |
| `Content-Type` | `application/json` |
| `ngrok-skip-browser-warning` | `true` |
| `User-Agent` | `TrustchainX/1.0` |

**Backend / ngrok:** allow these headers on **CORS preflight** if you serve **Flutter web** from another origin (see §8).

### 2.2 Car JPEG images (`Image.network`)

The app requests images with:

| Header | Value |
|--------|--------|
| `ngrok-skip-browser-warning` | `true` |

---

## 3. REST — vehicle status (required for live mode)

**Purpose:** Home dashboard — vehicle id, posture, firmware, trust score, last update.

The client tries these paths **in order** until one returns **not 404**:

1. `GET {base}api/vehicle-status`
2. `GET {base}vehicle-status`
3. `GET {base}api/v1/vehicle-status`

If `kApiPathPrefix` is set in the app (e.g. `api/`), it is prepended to each candidate.

### 3.1 Success response

- **Status:** `200`
- **Body:** JSON **object** (not an array).

### 3.2 Recommended JSON shape

```json
{
  "vehicle_id": "VH-001",
  "status": "SECURE",
  "current_version": "1.0.0",
  "trust_score": 92,
  "last_update": "2026-04-18T12:00:00.000Z"
}
```

| Field | Type | Notes |
|-------|------|--------|
| `vehicle_id` | string | Default in app if missing: `VH-001` |
| `status` | string | Case-insensitive. Supported: `SECURE`, `THREAT`, `THREAT_DETECTED`, `ATTACK`, `VERIFYING`, `PENDING`, else → unknown |
| `current_version` | string | Shown as firmware; aliases: `version` |
| `trust_score` | number | Clamped 0–100 in app |
| `last_update` | string (ISO-8601) optional | Aliases: `last_updated`, `updated_at` |

### 3.3 Zero-trust story (what the backend should drive)

For the **attack / defense demo**, the backend (or vehicle simulator) should:

- Move `status` to **`THREAT`** (or `THREAT_DETECTED` / `ATTACK`) when verification fails.
- Lower **`trust_score`** when integrity / signature / version checks fail.
- Optionally set **`last_update`** whenever state changes.

The app **does not** re-verify firmware locally; it **displays** whatever the API reports.

---

## 4. REST — logs / timeline (required for live mode)

**Purpose:** Activity tab — verification timeline.

The client tries:

1. `GET {base}api/logs`
2. `GET {base}logs`
3. `GET {base}api/v1/logs`

### 4.1 Accepted response bodies

**A) JSON array** — each item string or object:

```json
[
  "[12:01] Update requested",
  { "message": "Signature verification failed", "timestamp": "2026-04-18T12:03:00Z", "level": "error" }
]
```

**B) JSON object** with one of:

- `logs`
- `events`
- `timeline`

…each mapping to an **array** of strings or objects (same shape as above).

### 4.2 Object item fields (optional)

| Field | Purpose |
|-------|---------|
| `message` / `text` / `line` | Log text |
| `timestamp` / `time` / `at` | ISO string or epoch ms |
| `level` / `severity` | Influences icon; app also infers from words like “fail”, “blocked”, “success” |

### 4.3 Demo narrative

Append new lines when the simulator runs through: download → verify → success **or** failure → blocked. The mobile app polls every **~3 seconds** and re-sorts by time.

### 4.4 Ledger-backed log lines (optional)

When the backend writes security events to a simulated distributed ledger, each log `message` may end with a bracket suffix, for example:

```text
[BLOCKED] tampered_firmware - Hash mismatch [ledger:ab12cd34ef]
```

or

```text
…may be tampered [block:7a34f8c20e11]
```

The Flutter **Logs** tab parses **`[ledger:…]`** and **`[block:…]`** at the end of the line, shows the text without that suffix in the body, and renders a **tappable chip** that opens a detail dialog (full line + snippet).

---

## 4.5 REST — blockchain (optional)

**Purpose:** Logs tab **ledger health** chip + future deep integrations.

| Method | Path | App behavior |
|--------|------|----------------|
| `GET` | `{base}blockchain/status` | Parsed for `consensus` + optional `network_height` / `height`. **404** → chip “unavailable”. |
| `GET` | `{base}blockchain/verify` | Exposed on `TrustchainApiService.fetchBlockchainVerify()` — opaque JSON. |
| `GET` | `{base}blockchain/verify/{node_id}` | `fetchBlockchainVerifyNode(nodeId)`. |
| `GET` | `{base}blockchain/chain/{node_id}?limit=200` | `fetchBlockchainChain(nodeId, limit: 200)`. |
| `GET` | `{base}blockchain/recent?limit=25` | `fetchBlockchainRecent(limit: 25)`. |

**Ledger chip:** `consensus == true` → green **“Ledger Synced”**; `consensus == false` → red **“Ledger Diverged”**; missing endpoint or unknown shape → muted **“Ledger status unavailable”**. Demo / mock data uses **“Ledger Synced (demo)”**. Same consensus chip appears **compact** on **Home**.

---

## 4.6 REST — corporate logs (optional)

**Purpose:** **Corporate** segment on the Logs tab (same JSON log rows as vehicle feed, plus corporate metadata).

- **Route:** `GET {base}corporate/api/logs`
- **404:** Corporate segment is hidden; vehicle-only logs remain.
- **Example body:**

```json
{
  "logs": [
    {
      "timestamp": "2026-04-18T11:22:33.000000+00:00",
      "level": "error",
      "message": "[BLOCKED] tampered_firmware - Hash mismatch [block:7a34f8c20e11]"
    }
  ],
  "network_height": 12,
  "consensus": true
}
```

The app shows **network_height** and **consensus** under the segment control when the **Corporate** tab is selected.

---

## 4.7 REST — post-quantum crypto status (optional)

**Purpose:** Home + Logs badge **“PQC Enabled”** when the backend reports post-quantum readiness.

The client tries **`404` → next**:

1. `GET {base}crypto/pq/status`
2. `GET {base}api/crypto/pq/status`

**Body:** JSON object. The app reads boolean `enabled` (aliases: `pq_enabled`, `pqc_enabled`).

- **`enabled: true`** → cyan **“PQC Enabled”** chip on Home (compact row) and Logs (next to ledger chip).  
- Missing route, `enabled: false`, or unknown → chip hidden.

---

## 4.8 Blockchain details screen (optional routes)

**Purpose:** Full JSON for `recent`, `verify`, `chain`, and per-node verify — beyond the ledger consensus chip.

From **Logs** → **Blockchain details** opens `BlockchainDetailsPage`, which calls:

| Action | HTTP |
|--------|------|
| Recent | `GET {base}blockchain/recent?limit=…` |
| Verify | `GET {base}blockchain/verify` |
| Chain | `GET {base}blockchain/chain/{node_id}?limit=…` |
| Verify node | `GET {base}blockchain/verify/{node_id}` |

---

## 5. REST — alerts (optional)

**Purpose:** Alerts tab — server-owned notifications.

The client tries:

1. `GET {base}api/alerts`
2. `GET {base}alerts`
3. `GET {base}api/v1/alerts`

If **all** return **404**, the app treats alerts as **disabled** (no error).

### 5.1 Response shapes

- **JSON array** of alert objects, **or**
- **JSON object** with `alerts` or `items` → array.

### 5.2 Alert object fields

| Field | Type | Notes |
|-------|------|--------|
| `id` | string | Optional; generated if missing |
| `title` / `message` | string | Headline |
| `vehicle_id` / `vehicleId` | string | Default `VH-001` |
| `at` / `timestamp` / `created_at` | string or int | Time |
| `severity` / `level` | string | `threat`, `error`, `critical` → threat; `warn` → warning; `success` / `ok` → success; else info |
| `detail` | string | Optional body for detail sheet |

The app also **synthesizes** alerts from status transitions and “hot” log lines if the endpoint is absent.

---

## 6. REST — trigger update check

**Purpose:** Home → “Check for updates”.

For **each** candidate path (until one succeeds), the app tries **in order**:

1. `POST` JSON `{"vehicle_id":"<current vehicle>"}` (Home / NFC session; default `VH-001`).
2. If **422** / **415**: `POST` JSON `{"vehicleId":"<same>"}` (camelCase).
3. If still **422** / **415**: `POST` JSON `{}`.
4. If still **422** / **415**: `POST` `application/x-www-form-urlencoded` body `vehicle_id=<id>`.
5. If still **422** / **415**: `POST` with **no** `Content-Type` and **no** body.

Candidate paths:

1. `POST {base}api/updates/check`
2. `POST {base}updates/check`
3. `POST {base}api/v1/updates/check`
4. `POST {base}api/update/check`
5. `POST {base}update/check`

**Success:** any **2xx**. **404** on step 1 skips to the **next path**. If the route exists but every body shape returns **422**, the backend’s validation schema does not match any of the above — **adjust the server** (or tell the mobile team the exact JSON / form fields) so at least one shape succeeds.

**Troubleshooting 422:** Open the response body in DevTools (Network → failed request). FastAPI returns `detail` explaining missing or wrong fields (e.g. required `vin`, `ecu_id`, etc.).

**Backend should:** enqueue a check on the vehicle / simulator and optionally append log lines + bump `vehicle-status` on the next poll.

---

## 6.5 REST — demo car door (optional controller from mobile)

**Purpose:** Same door state as the presenter tablet, but triggered over **HTTP** from TRUSTCHAIN X (single-device demos or when only the phone is available).

**Canonical route:** `POST {base}demo/car-door/{door}`

The Flutter client also tries **`POST {base}api/demo/car-door/{door}`** if the first returns **404**.

### 6.5.1 Valid `{door}` path segments

| Value | Meaning |
|-------|--------|
| `normal` | All doors closed |
| `front-left` | Front left open |
| `front-right` | Front right open |
| `back-left` | Back left open |
| `back-right` | Back right open |
| `boot` | Trunk / boot open |
| `engine` | Hood open |

### 6.5.2 Success response

- **Status:** `200`
- **Body:**

```json
{ "door": "front-left", "clients": 1 }
```

| Field | Type | Notes |
|-------|------|--------|
| `door` | string | Echo of the door that was applied |
| `clients` | number | Optional; WebSocket subscribers notified (server-defined) |

### 6.5.3 Error response

Invalid door values should return a **4xx** with JSON such as:

```json
{ "error": "unknown door" }
```

The app surfaces the HTTP error and body in a **SnackBar** on failure.

### 6.5.4 UI

Home → **Live vehicle** card → **Door controls** strip (always visible under the image) → tap a door (POST `/demo/car-door/{door}`).

---

## 6.6 REST — dashboard feed (optional)

**Purpose:** Raw parity with the “hacker dashboard” if you expose these routes.

These paths are **not** prefixed with `kApiPathPrefix` in the app (always `{base}dashboard/api/...`).

| Method | Path | Client API |
|--------|------|------------|
| `GET` | `{base}dashboard/api/events` | `TrustchainApiService.fetchDashboardEvents()` |
| `GET` | `{base}dashboard/api/stats` | `TrustchainApiService.fetchDashboardStats()` |

- **404:** the Dart methods return **`null`** (no exception).
- **Other errors:** `TrustchainApiException`.

Response bodies are **opaque JSON** (array or object) — not rendered on the home screen in v1; call from your own code or future UI.

---

## 6.7 Mobile API reference (concise)

Base URL: `https://<your-host>`  
WebSocket URL: `wss://<your-host>/ws`

Use on **HTTP** requests (ngrok):

```http
ngrok-skip-browser-warning: true
```

### Car door control (controller)

- **`POST /demo/car-door/{door}`** — valid doors: `normal`, `front-left`, `front-right`, `back-left`, `back-right`, `boot`, `engine`
- Success: `{ "door": "front-left", "clients": 1 }`
- Invalid: `{ "error": "unknown door" }`

### Realtime (listener)

- **`GET /ws`** (WebSocket) — message: `{ "type": "car_door", "door": "front-left" }`

### Vehicle dashboard data

- `GET /api/vehicle-status` · `GET /vehicle-status`
- `GET /api/vehicle-status/{vehicle_id}` · `GET /vehicle-status/{vehicle_id}` · `GET /api/v1/vehicle-status/{vehicle_id}`
- Logs: `GET /api/logs` · `GET /logs` · `GET /api/v1/logs`
- Alerts: `GET /api/alerts` · `GET /alerts`

### Optional dashboard feed

- `GET /dashboard/api/events`
- `GET /dashboard/api/stats`

### OEM-class vehicle APIs (optional)

See **`backend1.md`** for routes, payloads, WebSocket extras, and checklist.

---

## 7. WebSocket — car doors (required for live door UI)

**URL:** `wss://<host>/ws` (must match `kWebSocketUrl` in the app.)

### 7.1 Server → client message

When the presenter opens/closes a door on the dashboard, broadcast **text JSON**:

```json
{ "type": "car_door", "door": "front-left" }
```

| `door` value | Meaning |
|--------------|--------|
| `normal` | All doors closed (reset) |
| `front-left` | Front left open |
| `front-right` | Front right open |
| `back-left` | Back left open |
| `back-right` | Back right open |
| `boot` | Trunk / boot open |
| `engine` | Hood open |

Unknown `door` values are **ignored** by the app.

### 7.2 Client → server

The app **listens** by default. Optionally it can **POST** `demo/car-door/{door}` (see §6.5) to broadcast the same door events as a separate presenter device.

### 7.3 Ngrok / handshake

- **Native (Android, iOS, desktop):** the app sends header `ngrok-skip-browser-warning: true` on the WebSocket upgrade (`IOWebSocketChannel`).
- **Flutter web:** the browser **cannot** set arbitrary WS headers; ensure ngrok / server accepts the connection without that header, or document a query-token workaround if you add one server-side.

### 7.4 Resilience

The app **reconnects after 3 seconds** on disconnect or error. The server should accept repeated connections from the same demo devices.

---

## 8. Static files — car images (required for door UI)

**URL pattern:**

```http
GET https://<host>/static/<door>.jpeg
```

Files that must exist (or be generated):

| File | `door` query |
|------|----------------|
| `normal.jpeg` | `normal` |
| `front-left.jpeg` | `front-left` |
| `front-right.jpeg` | `front-right` |
| `back-left.jpeg` | `back-left` |
| `back-right.jpeg` | `back-right` |
| `boot.jpeg` | `boot` |
| `engine.jpeg` | `engine` |

Serve with **correct MIME** (`image/jpeg`) and **CORS** if the app runs on **web** from another origin.

---

## 9. CORS (Flutter web)

If the Flutter app is hosted on a **different origin** than the API (e.g. `localhost` vs ngrok), responses must include appropriate **CORS** headers, for example:

- `Access-Control-Allow-Origin` — your dev origin or `*` for demos only  
- `Access-Control-Allow-Methods` — at least `GET, POST, OPTIONS`  
- `Access-Control-Allow-Headers` — must include:  
  `Accept`, `Content-Type`, `ngrok-skip-browser-warning`, `User-Agent`  
  (and any others you require)

Preflight **`OPTIONS`** must succeed for `POST /updates/check` and for `GET` with custom headers.

---

## 10. Security layers (backend / simulator responsibilities)

Align implementation with the product story:

| Layer | Backend / vehicle job | App job |
|-------|------------------------|--------|
| **Integrity (SHA-256)** | Compute / compare hash of payload | Show logs + status |
| **Authenticity (Ed25519)** | Verify signature | Show trust breakdown + score from API |
| **Version / anti-rollback** | Enforce minimum version rules | Display version + alerts |
| **Threat** | Set `status` + logs on failure | Threat UI, haptics, sound |

The mobile app is a **read-mostly dashboard** plus **update check** and **door mirror**; **cryptography runs on your side**.

---

## 11. Multi-device demo script (recommended)

1. **Baseline:** `GET vehicle-status` → `SECURE`, trust high; `GET logs` shows successful pipeline.  
2. **Good update:** optional log lines “verified”, “installed”.  
3. **Attack:** inject bad firmware path in simulator → verification fails → `status` → `THREAT`, `trust_score` drops, new **log** lines (blocked / failed / tamper).  
4. **Optional:** `POST updates/check` triggers a visible new segment in logs.  
5. **Doors:** presenter toggles doors → WebSocket `car_door` → mobile image updates within a second.

---

## 12. Implementation checklist

Copy into your server / simulator ticket:

- [ ] `GET` vehicle status (pick **one** canonical path; `api/vehicle-status` is tried first by the app)  
- [ ] `GET` logs (array or `{ "logs": [...] }`)  
- [ ] `POST` update check endpoint  
- [ ] Optional `GET` alerts (or rely on app-derived alerts only)  
- [ ] `GET` `/static/*.jpeg` for all seven door states  
- [ ] `WebSocket` `/ws` broadcasting `{ "type": "car_door", "door": "..." }`  
- [ ] Optional `POST` `demo/car-door/{door}` (controller parity with presenter)  
- [ ] Optional `GET` `dashboard/api/events` + `dashboard/api/stats` if you need raw dashboard feeds  
- [ ] Ngrok-friendly responses (or skip interstitial via headers)  
- [ ] CORS for Flutter **web** if applicable  
- [ ] Drive `status` / `trust_score` / logs for **attack vs secure** demo  
- [ ] `POST /nfc/scan` + `GET /vehicle-status/{id}` + simulate attack/safe endpoints (see §15–§17)  
- [ ] Optional ledger suffixes on log `message` values (`[ledger:…]` / `[block:…]`)  
- [ ] Optional `GET` `blockchain/status` (+ verify / chain / recent if you need them)  
- [ ] Optional `GET` `crypto/pq/status` (or `api/crypto/pq/status`) with `enabled: true` for **PQC Enabled** badge  
- [ ] Optional `GET` `corporate/api/logs` for the **Corporate** logs segment  
- [ ] Optional OEM-class APIs — **`backend1.md`**  

---

## 13. Changing hosts

When ngrok restarts, update **`lib/core/constants.dart` → `kTrustchainBaseUrl`** (no trailing slash).  
`kBackendBaseUrl` and `kWebSocketUrl` are **derived** from that constant in `lib/core/car_doors.dart`.

---

## 14. Reference — files in the Flutter repo

| Concern | File |
|---------|------|
| OEM-class vehicle APIs (addendum) | **`backend1.md`** (with this guide) |
| REST client, paths, headers | `lib/services/trustchain_api_service.dart` |
| Car door POST response model | `lib/models/car_door_command_result.dart` |
| Ledger suffix parsing | `lib/models/ledger_block_ref.dart`, `lib/models/log_entry.dart` |
| Blockchain / corporate payloads | `lib/models/blockchain_ledger_models.dart` |
| PQC status model | `lib/models/crypto_pq_models.dart` |
| Ledger + PQC chips (Home + Logs) | `lib/widgets/ledger_pqc_badges.dart` |
| Logs UI (corporate tab, block ref chips) | `lib/screens/logs_page.dart` |
| Blockchain JSON drill-down | `lib/screens/blockchain_details_page.dart` |
| API explorer (calls all optional routes) | `lib/screens/api_explorer_page.dart` |
| Polling, mock, offline fallback | `lib/providers/trustchain_controller.dart` |
| Vehicle JSON parsing | `lib/models/vehicle_status.dart` |
| Log parsing | `lib/models/log_entry.dart` |
| Alert parsing | `lib/models/security_alert.dart` |
| WebSocket + reconnect | `lib/providers/car_door_controller.dart` |
| WS connect (headers on IO) | `lib/services/car_socket_open_io.dart`, `car_socket_open_html.dart` |
| NFC scan + validation UI | `lib/screens/nfc_scan_screen.dart`, `nfc_validation_screen.dart`, `nfc_result_screen.dart` |
| NFC payload parsing | `lib/nfc/nfc_vehicle_id_parser.dart`, `nfc_ndef_reader.dart` |

---

## 15. NFC vehicle access (primary mobile flow)

The app reads an **NDEF** tag (text or JSON), extracts **`vehicle_id`**, then calls your API and opens a **result** screen. Tag content supported:

- JSON UTF-8: `{"vehicle_id":"VH-001"}`
- Plain text: `VH-001`

### 15.1 `POST /nfc/scan`

**Purpose:** Authenticate / register the tap and return the **full vehicle snapshot** the UI should show.

**Headers:** same as other JSON routes (`Content-Type: application/json`, `ngrok-skip-browser-warning: true`, …).

**Body:**

```json
{ "vehicle_id": "VH-001" }
```

**Success:** `200` with JSON body (object) containing at least:

| Field | Type | Required |
|-------|------|----------|
| `vehicle_id` | string | Yes |
| `status` | string | Yes (`SECURE`, `THREAT`, …) |
| `current_version` | string | Yes |
| `trust_score` | number | Yes |
| `last_update` | string (ISO) | Recommended |
| `logs` | array | Recommended (same element shapes as §4) |

**App path fallbacks (404 → next):** `nfc/scan`, `api/nfc/scan`.

### 15.2 `GET /nfc/scan` (dashboard / web — **read-only**, poll)

**Purpose:** Let a **car dashboard** (browser / TV) **poll** the same logical “NFC gate” the phone just hit with **`POST /nfc/scan`**, without repeating a tap. When the phone completes **`POST /nfc/scan`** (and optionally **`POST …/updates/check`**), the server updates **shared session state**; the dashboard reads it here.

**Who calls it:** web dashboard only (e.g. every **2s** on an “Update Available” screen). The Flutter phone app continues to use **`POST /nfc/scan`** only.

**Query (recommended):** `?vehicle_id=VH-001` so multiple vehicles do not collide.

**Success:** `200` with JSON, for example:

```json
{
  "vehicle_id": "VH-001",
  "status": "pending",
  "nfc_last_ok_at": "2026-04-17T10:00:05.000Z",
  "update_ready": false,
  "ota": {
    "phase": "idle",
    "package_id": null
  }
}
```

When the phone’s **`POST /nfc/scan`** (and your **`POST …/updates/check`** pipeline) has satisfied your policy, set fields the dashboard waits on, e.g.:

```json
{
  "vehicle_id": "VH-001",
  "status": "ready",
  "nfc_last_ok_at": "2026-04-17T10:00:06.000Z",
  "update_ready": true,
  "ota": {
    "phase": "ready_to_install",
    "package_id": "pkg_…",
    "version": "2.0.0"
  }
}
```

**Semantics:** `GET` must be **idempotent** and **must not** mutate the same way `POST` does (no duplicate logins from polling). **`404`** is acceptable when there is no session yet.

**App path fallbacks (404 → next):** same prefixes as `POST` — `nfc/scan`, `api/nfc/scan`.

---

## 16. Per-vehicle status polling (after NFC)

Once NFC succeeds, the app polls every **3 seconds**:

### `GET /vehicle-status/{vehicle_id}`

**Examples the client tries (in order):**

1. `api/vehicle-status/{vehicle_id}`  
2. `vehicle-status/{vehicle_id}`  
3. `api/v1/vehicle-status/{vehicle_id}`  

`{vehicle_id}` is **URL-encoded** (e.g. `VH-001`).

**Response:** same JSON object shape as §3 (global `GET` without id still supported for tablets that do not use NFC).

---

## 17. Demo control — simulate attack / safe update

Optional endpoints for the **Result** screen buttons (and multi-device demos):

### `POST /simulate-attack/{vehicle_id}`

**Effect (your implementation):** mark vehicle under attack, fail verification, append logs, lower trust, set `status` to `THREAT`, etc.

**App path fallbacks:** `simulate-attack/{id}`, `api/simulate-attack/{id}`.

### `POST /simulate-safe-update/{vehicle_id}`

**Effect:** restore secure posture, successful verification narrative, raise trust, set `status` to `SECURE`, etc.

**App path fallbacks:** `simulate-safe-update/{id}`, `api/simulate-safe-update/{id}`.

**Body:** empty JSON object `{}` is fine (client may send no body).

---

## 18. NFC + simulator checklist (add to §12)

- [ ] `POST /nfc/scan` returns combined `{ vehicle_id, status, current_version, trust_score, last_update?, logs? }`  
- [ ] `GET /nfc/scan` (or `GET api/nfc/scan`) exposes **read-only** NFC/OTA gate state for the **web dashboard** to poll after the phone `POST`s  
- [ ] `GET …/vehicle-status/{vehicle_id}` for post-NFC polling  
- [ ] `POST …/simulate-attack/{vehicle_id}` and `POST …/simulate-safe-update/{vehicle_id}` for demo buttons  
- [ ] Program NFC tags with JSON or plain `vehicle_id` for presenter flow  
- [ ] iOS: enable **Near Field Communication Tag Reading** capability + NDEF entitlement in Xcode (Info.plist already has usage string)  
- [ ] Android: NFC hardware optional (`required=false` in manifest)  

---

*End of backend guide — keep this file next to the Flutter project when sharing specs with the API team. **OEM-class vehicle APIs:** see **`backend1.md`**.*
