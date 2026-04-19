# TRUSTCHAIN X — OEM-class vehicle APIs (`backend1.md`)

This file is an **addendum** to **[BACKEND.md](BACKEND.md)**. It specifies optional **Tesla-style** backend capabilities: unified telemetry, async commands, charging, climate, parked location, multi-vehicle garage, push registration, extra WebSocket message types, and sensitive-command headers.

**Prerequisites (not repeated here):** base URL, ngrok / JSON headers, CORS, core `vehicle-status` fields, logs, WebSocket `car_door`, and static door JPEGs — all defined in **BACKEND.md**.

**Relationship to core status:** The `telemetry` and `command_queue` objects below are **additive**. Prefer extending the same JSON returned by `GET …/vehicle-status` (BACKEND.md §3) or expose the snapshot route in §1.2.

---

### Table of contents

| § | Topic |
|---|--------|
| 1 | Vehicle snapshot — unified telemetry |
| 2 | Vehicle commands — async lifecycle |
| 3 | Charging — dedicated routes |
| 4 | Climate — dedicated routes |
| 5 | Location — parked vehicle |
| 6 | Multi-vehicle garage |
| 7 | Push notifications — device registration |
| 8 | WebSocket — beyond `car_door` |
| 9 | Sensitive commands — step-up |
| 10 | Implementation checklist |

---

## 1. Vehicle snapshot — unified telemetry (optional)

**Purpose:** One read model for an OEM-style home screen: locks, climate, battery, location, and command queue state, **without** replacing zero-trust fields (`vehicle_id`, `status`, `current_version`, `trust_score`, `last_update` from BACKEND.md §3).

### 1.1 Recommended: extend `vehicle-status` JSON (additive)

Add **optional** top-level keys (older clients ignore unknown keys):

```json
{
  "vehicle_id": "VH-001",
  "status": "SECURE",
  "current_version": "1.0.0",
  "trust_score": 92,
  "last_update": "2026-04-18T12:00:00.000Z",
  "telemetry": {
    "online": true,
    "locks": {
      "locked": true,
      "doors": {
        "front_left": "closed",
        "front_right": "closed",
        "rear_left": "closed",
        "rear_right": "closed",
        "trunk": "closed",
        "frunk": "closed",
        "hood": "closed"
      }
    },
    "climate": {
      "on": false,
      "target_temp_c": 21.0,
      "inside_temp_c": 18.5,
      "defrost_front": false,
      "defrost_rear": false,
      "preconditioning": false
    },
    "battery": {
      "soc_percent": 78,
      "range_km": 312,
      "charging": true,
      "charge_limit_percent": 80,
      "charge_port_open": false,
      "session_power_kw": 11.0,
      "time_to_limit_min": 42
    },
    "location": {
      "lat": 37.4419,
      "lng": -122.1430,
      "label": "Palo Alto",
      "updated_at": "2026-04-18T11:58:00.000Z"
    },
    "odometer_km": 12450.3
  },
  "command_queue": {
    "pending": []
  }
}
```

| Path | Type | Notes |
|------|------|--------|
| `telemetry.online` | boolean | `false` → “asleep / offline” UI |
| `telemetry.locks.locked` | boolean | Global lock state |
| `telemetry.locks.doors.*` | string | Suggested: `closed`, `open`, `ajar`, `unknown` |
| `telemetry.climate.*` | mixed | Temperatures in **°C** |
| `telemetry.battery.*` | mixed | `time_to_limit_min` optional when not charging |
| `telemetry.location` | object | Omit if privacy / unknown |
| `command_queue.pending` | array | Optional; see §2 for command objects |

### 1.2 Alternative route: `GET /vehicles/{vehicle_id}/snapshot`

**Fallback order (recommended for new clients):**

1. `GET {base}api/vehicles/{vehicle_id}/snapshot`  
2. `GET {base}vehicles/{vehicle_id}/snapshot`  
3. `GET {base}api/v1/vehicles/{vehicle_id}/snapshot`

**Response:** same shape as §1.1 (`telemetry`, `command_queue`) **plus** all BACKEND.md §3 fields (`vehicle_id`, `status`, `current_version`, `trust_score`, `last_update`, optional `logs`).

**404:** client falls back to §3-only `vehicle-status` polling.

---

## 2. Vehicle commands — async lifecycle (optional)

**Purpose:** Lock, unlock, climate, trunk, charge limit, etc., with **pending → succeeded / failed** semantics for mobile networks.

### 2.1 Issue command — `POST /vehicles/{vehicle_id}/commands`

**Headers:** same JSON headers as BACKEND.md §2.1. Optional: §9 headers (`Idempotency-Key`, `X-Sensitive-Confirmed`, `X-Command-Token`).

**Body:**

```json
{
  "type": "door.actuate",
  "payload": { "door": "trunk", "open": true }
}
```

**Success:** `202 Accepted` or `200 OK` with:

```json
{
  "command_id": "cmd_8f3a2c1",
  "status": "pending",
  "vehicle_id": "VH-001",
  "type": "door.actuate",
  "created_at": "2026-04-18T12:05:01.000Z"
}
```

| Field | Notes |
|-------|--------|
| `command_id` | Stable id for polling / WebSocket |
| `status` | `pending`, `running`, `succeeded`, `failed`, `cancelled` |

**Path fallbacks:** `api/vehicles/{id}/commands`, `vehicles/{id}/commands`.

### 2.2 Canonical `type` values (implement subset as needed)

| `type` | `payload` | Effect |
|--------|-----------|--------|
| `lock.set` | `{ "locked": true \| false }` | Central lock / unlock |
| `door.actuate` | `{ "door": "trunk" \| "frunk" \| "hood" \| "front_left" \| …, "open": boolean }` | Align with BACKEND.md door ids where possible |
| `climate.set` | `{ "on": boolean, "target_temp_c"?: number, "defrost_front"?: boolean, "defrost_rear"?: boolean }` | Mirrors §4 |
| `charge.set_limit` | `{ "limit_percent": 80 }` | 50–100 |
| `charge.port` | `{ "open": boolean }` | Charge port |
| `charge.start` | `{}` or `{ "amps_max"?: number }` | Start if plugged |
| `charge.stop` | `{}` | Stop session |
| `horn.flash` | `{}` | Find car |
| `lights.flash` | `{}` | Flash headlights |

Unknown `type` → **400** with `{ "error": "unknown_command_type" }`.

### 2.3 Poll command status — `GET /vehicles/{vehicle_id}/commands/{command_id}`

**Response:**

```json
{
  "command_id": "cmd_8f3a2c1",
  "status": "succeeded",
  "type": "door.actuate",
  "vehicle_id": "VH-001",
  "created_at": "2026-04-18T12:05:01.000Z",
  "completed_at": "2026-04-18T12:05:03.200Z",
  "error": null
}
```

On failure: `status: "failed"` and `error` as string or `{ "code", "message" }`.

**Fallbacks:** `api/vehicles/{id}/commands/{command_id}`, `vehicles/{id}/commands/{command_id}`.

### 2.4 List recent commands — `GET /vehicles/{vehicle_id}/commands?limit=20`

Returns `{ "items": [ … ] }`.

---

## 3. Charging — dedicated routes (optional)

May be thin wrappers over `POST …/commands` (§2).

| Method | Path | Body | Notes |
|--------|------|------|--------|
| `GET` | `/vehicles/{id}/charge/session` | — | Session state |
| `POST` | `/vehicles/{id}/charge/limit` | `{ "limit_percent": 80 }` | 50–100 |
| `POST` | `/vehicles/{id}/charge/port` | `{ "open": true }` | |
| `POST` | `/vehicles/{id}/charge/start` | optional `{ "amps_max": 32 }` | |
| `POST` | `/vehicles/{id}/charge/stop` | `{}` | |

**Fallbacks:** `api/`, `api/v1/` prefixes per BACKEND.md conventions.

**`GET /vehicles/{id}/charge/session` example:**

```json
{
  "plugged": true,
  "charging": true,
  "soc_percent": 78,
  "limit_percent": 80,
  "power_kw": 11.0,
  "energy_kwh_this_session": 6.4,
  "time_to_limit_min": 42,
  "updated_at": "2026-04-18T12:06:00.000Z"
}
```

---

## 4. Climate — dedicated routes (optional)

| Method | Path | Body |
|--------|------|------|
| `GET` | `/vehicles/{id}/climate` | — |
| `POST` | `/vehicles/{id}/climate` | `{ "on": true, "target_temp_c": 22.0, "defrost_front": false, "defrost_rear": false, "preconditioning": true }` |

**`GET` response:** same shape as `telemetry.climate` in §1.1.

---

## 5. Location — parked vehicle (optional)

| Method | Path | Notes |
|--------|------|--------|
| `GET` | `/vehicles/{id}/location` | Last known parked position |

```json
{
  "lat": 37.4419,
  "lng": -122.1430,
  "label": "2nd St parking",
  "heading_deg": 90,
  "updated_at": "2026-04-18T10:00:00.000Z",
  "accuracy_m": 12
}
```

**Privacy:** **404** when sharing disabled.

---

## 6. Multi-vehicle garage (optional)

### 6.1 List vehicles — `GET /vehicles`

**Auth:** demo API key or OAuth2 / JWT (document your scheme).

**Response:**

```json
{
  "items": [
    { "vehicle_id": "VH-001", "display_name": "Model S", "role": "owner" },
    { "vehicle_id": "VH-002", "display_name": "Cybertruck demo", "role": "driver" }
  ]
}
```

### 6.2 Active vehicle session — `POST /session/vehicle`

**Body:** `{ "vehicle_id": "VH-001" }`

**Response:** `{ "ok": true, "vehicle_id": "VH-001" }` — session for subsequent commands. Stateless demos may pass `vehicle_id` on every request instead.

---

## 7. Push notifications — device registration (optional)

### 7.1 Register — `POST /devices/push/register`

```json
{
  "platform": "android",
  "token": "<fcm_token>",
  "vehicle_ids": ["VH-001"],
  "app_version": "1.0.0"
}
```

**Response:** `{ "device_id": "dev_…" }`

### 7.2 Unregister

`DELETE /devices/push/{device_id}` or `POST /devices/push/unregister` with token body.

### 7.3 FCM `data` event types (suggestion)

| `event_type` | When |
|--------------|------|
| `charge.complete` | Limit reached / post-charge unplug |
| `charge.started` | Drawing power |
| `climate.started` | Precondition on |
| `lock.state_changed` | Lock state change |
| `ota.blocked` | Verification failed |
| `ota.success` | Update installed |
| `security.threat` | Threat posture |

Include `vehicle_id` and deep-link fields. Server delivery via Firebase Admin or APNs — infrastructure-specific.

---

## 8. WebSocket — beyond car doors (optional)

**URL:** same as BACKEND.md §7 (`wss://…/ws`).

Additional **server → client** JSON messages:

### 8.1 Telemetry delta

```json
{
  "type": "vehicle_telemetry",
  "vehicle_id": "VH-001",
  "patch": {
    "battery": { "soc_percent": 79 }
  }
}
```

### 8.2 Command result

```json
{
  "type": "command_result",
  "vehicle_id": "VH-001",
  "command_id": "cmd_8f3a2c1",
  "status": "succeeded"
}
```

### 8.3 Location update

```json
{
  "type": "vehicle_location",
  "vehicle_id": "VH-001",
  "lat": 37.442,
  "lng": -122.143,
  "updated_at": "2026-04-18T12:10:00.000Z"
}
```

**Backward compatibility:** `{ "type": "car_door", "door": "…" }` remains required for the current Flutter door UI.

---

## 9. Sensitive commands — step-up (optional)

**Client:** after biometric / PIN, obtain a short-lived **command token** (your auth service).

**Headers on `POST …/commands`:**

| Header | Meaning |
|--------|--------|
| `X-Command-Token` | JWT authorizing sensitive `type` values |
| `Idempotency-Key` | UUID — idempotent retry returns same `command_id` |

**Simulator only:** `X-Sensitive-Confirmed: true` may bypass token for demos — **never in production**.

---

## 10. Implementation checklist

**Core (BACKEND.md)**  
- [ ] Vehicle status, logs, update check, alerts (optional), static JPEGs, WebSocket `car_door`, optional `demo/car-door`, NFC + simulate routes, ngrok + CORS  

**OEM-class (this file)**  
- [ ] §1 — Extend `vehicle-status` **or** `GET /vehicles/{id}/snapshot` with `telemetry` + `command_queue`  
- [ ] §2 — `POST …/commands`, `GET …/commands/{id}`, optional list  
- [ ] §3 — Charge session / limit / port / start / stop (or commands-only)  
- [ ] §4 — Climate GET/POST (or commands-only)  
- [ ] §5 — Parked location GET  
- [ ] §6 — `GET /vehicles` + optional `POST /session/vehicle`  
- [ ] §7 — Push register + FCM/APNs + event types  
- [ ] §8 — WebSocket: `vehicle_telemetry`, `command_result`, `vehicle_location`  
- [ ] §9 — Sensitive command + idempotency policy  

---

## Quick route list (concise)

| Method | Path |
|--------|------|
| `GET` | `/vehicles` |
| `POST` | `/session/vehicle` |
| `GET` | `/vehicles/{id}/snapshot` |
| `POST` | `/vehicles/{id}/commands` |
| `GET` | `/vehicles/{id}/commands/{command_id}` |
| `GET` | `/vehicles/{id}/commands?limit=20` |
| `GET` / `POST` | `/vehicles/{id}/charge/session`, `…/limit`, `…/port`, `…/start`, `…/stop` |
| `GET` / `POST` | `/vehicles/{id}/climate` |
| `GET` | `/vehicles/{id}/location` |
| `POST` | `/devices/push/register` |
| `DELETE` or `POST` | `/devices/push/...` unregister |

Prefix candidates: bare path, `api/…`, `api/v1/…` — match patterns in BACKEND.md.

---

**Car dashboard (presenter UI):** hand off **[CAR_DASHBOARD_FRONTEND.md](CAR_DASHBOARD_FRONTEND.md)** + **[CAR_DASHBOARD_BACKEND.md](CAR_DASHBOARD_BACKEND.md)** to the engineer wiring the tablet/web dashboard so it stays in sync with the mobile **Vehicle controls** card and WebSocket.

---

*Addendum — use with [BACKEND.md](BACKEND.md).*
