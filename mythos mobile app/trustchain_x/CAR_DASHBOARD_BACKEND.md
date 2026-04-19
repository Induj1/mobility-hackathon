# Car dashboard integration — **Backend** contract

Give this document to whoever implements the **API + WebSocket server** and the **car dashboard** so that **any action from the TRUSTCHAIN X mobile app** (or from the dashboard itself) updates **one shared vehicle state** and **every connected UI** (phone + dashboard) reflects it.

**Prerequisites:** [BACKEND.md](BACKEND.md) (vehicle-status, logs, `POST demo/car-door`, WebSocket `car_door`, static JPEGs), [backend1.md](backend1.md) (OEM REST + WS §8 + sensitive headers).

**Companion:** [CAR_DASHBOARD_FRONTEND.md](CAR_DASHBOARD_FRONTEND.md) (exact calls the Flutter app makes).

---

## 1. Golden rule: one source of truth

1. Keep **authoritative vehicle state** in one place (memory, Redis, or DB) keyed by `vehicle_id`.
2. **Every** mutating route (`POST …/commands`, `POST …/charge/limit`, door POST, simulator hooks, etc.) must:
   - Update that state **first**;
   - Return HTTP **200/202** with useful JSON;
   - **Broadcast** the delta to **all** WebSocket clients subscribed to `/ws` (phone + dashboard + other tablets).

If the dashboard maintains a **second copy** of state that is not updated from the same pipeline, it will **drift** from the phone.

---

## 2. WebSocket broadcast checklist (after each mutation)

After processing a successful command or simulator event, the server should send **one or more** of:

| Message | When |
|---------|------|
| `{ "type": "vehicle_telemetry", "vehicle_id": "…", "patch": { … } }` | Any field in `telemetry` changed (locks, climate, battery, online, …). `patch` uses **partial** objects; clients **merge** into existing telemetry. |
| `{ "type": "command_result", "vehicle_id": "…", "command_id": "…", "status": "succeeded" \| "failed" }` | Command finished (async worker done). Mobile shows “last command …”. |
| `{ "type": "vehicle_location", "vehicle_id": "…", "lat", "lng", "updated_at", … }` | Parked location changed. |
| `{ "type": "car_door", "door": "<id>" }` | Door / hood / boot visualization changed (existing TRUSTCHAIN contract — BACKEND.md §7). |

**Merge semantics for `vehicle_telemetry.patch` (recommended):**

- `patch.battery` — shallow merge into `telemetry.battery` (e.g. only `soc_percent` sent).
- `patch.climate`, `patch.locks`, `patch.location` — replace that subtree or shallow-merge; document your choice; mobile merges shallowly for battery and replaces subtrees when present.

**Ordering:** It is acceptable to send `command_result` after `vehicle_telemetry`; UIs should not assume order beyond “eventually consistent within ~1s” for demos.

---

## 3. HTTP handlers the dashboard must keep consistent with

### 3.1 OEM commands — `POST /vehicles/{vehicle_id}/commands`

- Body: `{ "type": "<canonical>", "payload": { … } }` — types table: **backend1.md §2.2**.
- Headers: honor **`X-Sensitive-Confirmed: true`** for demos (backend1.md §9); production should require **`X-Command-Token`** instead.
- After state mutation + persistence: **broadcast** `vehicle_telemetry` + `command_result`.

### 3.2 Charge limit — `POST /vehicles/{vehicle_id}/charge/limit`

- Body: `{ "limit_percent": 50..100 }`.
- Update `telemetry.battery.charge_limit_percent` (and related fields).
- Broadcast `vehicle_telemetry` patch including battery.

### 3.3 Session vehicle — `POST /session/vehicle`

- Updates which vehicle “session” commands target (if you use sessions).
- Broadcast optional `vehicle_telemetry` with `online` if you model connectivity.

### 3.4 GET surfaces (for polling dashboards)

Implement so that **after** a command, **polling** any of these returns the new truth:

- `GET …/vehicle-status` (+ optional embedded `telemetry` per backend1.md §1.1)
- `GET …/vehicles/{id}/snapshot`
- `GET …/vehicles/{id}/charge/session`
- `GET …/vehicles/{id}/climate`
- `GET …/vehicles/{id}/location`

The Flutter app calls these on every **`refresh()`** (~3s when live).

### 3.5 OTA / NFC-gated **“Check for updates”** — what the dashboard should use

NFC proof happens on the **phone**; the server learns when the phone calls:

1. **`POST /nfc/scan`** (with `{ "vehicle_id" }`) — handshake + vehicle snapshot (**BACKEND.md** §15.1).
2. **`POST …/updates/check`** (optional, Mobility-style body) — see `TrustchainApiService.triggerUpdateCheck`.

**Dashboard ↔ phone split (recommended product contract):**

| Client | HTTP | Role |
|--------|------|------|
| **Mobile** | **`POST /nfc/scan`** | Writes / authenticates the tap; returns full snapshot JSON. |
| **Web dashboard** | **`GET /nfc/scan`** (e.g. `?vehicle_id=…`, every ~2s) | **Read-only** poll of the same logical gate; after the phone’s `POST` succeeds, `GET` returns `status: ready` / `update_ready: true` / `ota` blob so the “Update Available” UI can auto-start (**BACKEND.md** §15.2). |

After **`POST …/updates/check`** (if used), the server must **merge** that state into what **`GET /nfc/scan`** returns **and** optionally broadcast WebSocket / vehicle-status (below).

**Also recommended (pick one or combine with `GET /nfc/scan`):**

| Mechanism | What to implement | Dashboard action |
|-----------|-------------------|-------------------|
| **`GET /nfc/scan`** | Shared read model updated when **`POST /nfc/scan`** / **`POST …/updates/check`** complete. | Poll `nfc/scan` then `api/nfc/scan` on **404** (same order idea as other routes). |
| **WebSocket** | Broadcast `{ "type": "update_available", "vehicle_id": "…", "package": { … } }` when OTA is queued or ready. | Subscribe to `wss://…/ws` for instant UI (mobile already handles this in `TrustchainController.onCarSocketJson`). |
| **Polling** | Extend **`GET …/vehicle-status/{id}`** or snapshot with an **`ota`** object. | Poll alongside or instead of `GET /nfc/scan` if you prefer one REST surface. |

If the dashboard polls **`GET /nfc/scan`** but the server **never** updates that resource after **`POST /nfc/scan`**, the UI will stay idle even though the phone succeeded.

**Checklist for backend:** on successful **`POST /nfc/scan`** (and **`POST …/updates/check`** if applicable), update **`GET /nfc/scan`** state **and** optionally emit **`update_available`** and/or vehicle GET fields.

---

## 4. Door presenter parity (existing product)

- **`POST /demo/car-door/{door}`** (and `api/` variant) should update door state and **broadcast** `{ "type": "car_door", "door": "…" }` to all `/ws` clients — see BACKEND.md §6.5–§7.
- Dashboard door UI and mobile **Live vehicle** card must both react to the **same** message.

---

## 5. Optional: `dashboard/api/events` for a timeline UI

If the car dashboard includes an **event log** rail:

- **`GET {base}dashboard/api/events`** — return a JSON array or `{ "items": [ … ] }` of recent events.
- Append on each OEM command at minimum:

```json
{
  "at": "2026-04-18T12:05:03.200Z",
  "kind": "oem.command",
  "vehicle_id": "VH-001",
  "command_id": "cmd_4024ed23",
  "type": "lock.set",
  "status": "succeeded"
}
```

The mobile app **does not** render this feed on Home today; see **`lib/screens/api_explorer_page.dart`** (optional dev route) — BACKEND.md §6.6.

---

## 6. Implementation checklist (backend engineer)

- [ ] **Single vehicle state store** per `vehicle_id`.
- [ ] **`POST …/commands`** updates state, returns `command_id`, completes async, emits **`command_result`** + **`vehicle_telemetry`** patch.
- [ ] **`POST …/charge/limit`** updates battery / limit fields + WS patch.
- [ ] **`GET vehicle-status`** (and/or snapshot) returns updated **`telemetry`** for poll-based clients.
- [ ] **`/ws`** broadcasts to **all** clients (no “mobile-only” filter).
- [ ] **`car_door`** messages still emitted for door POST / presenter actions.
- [ ] (Optional) **`dashboard/api/events`** records OEM + door + OTA events for dashboard timeline.
- [ ] After **`POST /nfc/scan`** and **`POST …/updates/check`** (when used), server updates **`GET /nfc/scan`** read-model so the **web dashboard** poll sees `ready` / `update_ready` / `ota`, and emits **`update_available`** and/or **`GET vehicle-status` / snapshot** fields so all UIs stay in sync.

---

## 7. Quick test script (demo QA)

1. Open **car dashboard** and **mobile app** on same `wss://…/ws`.
2. From phone: **AC on** → expect **`vehicle_telemetry`** patch with `climate.on: true` on dashboard within 1s; GET climate matches.
3. From phone: **Lock** → `telemetry.locks.locked: true` in patch or next poll.
4. From dashboard: trigger same command path (or your own admin button) → phone chips update on next poll or WS patch.

---

*End of backend handoff — pair with [CAR_DASHBOARD_FRONTEND.md](CAR_DASHBOARD_FRONTEND.md).*
