# Dashboard Tablet App Changes

This file is for the **dashboard Flutter tablet app**, including **Mobility** on **`flutter run -d chrome`** or **desktop** (non–Android/iOS) targets.

---

## 1) WebSocket events to handle

| Event type | Action |
|---|---|
| `vehicle_telemetry` | Merge `patch` into vehicle state (locks, climate, doors, etc.) |
| `update_pending_approval` | Navigate to **Awaiting NFC** screen (see §4) |
| `update_available` | Apply package → **Update Received** / download screen; **auto-start** download + validation on tablet |
| `nfc_scan` | `car_unlocked` → dismiss lock overlay; `update_approved` → no UI action (expect `update_available` next) |
| `car_door` | Update door UI / static hero |
| `command_result` | Acknowledge command; merge optional telemetry patches |
| `security_alert` | Show alert |

Optional fields: `vehicle_id` (filter like Mobility), `update_job_id` on `update_available` / `update_pending_approval` (merged into `FirmwarePackage.updateJobId` in this repo).

---

## 2) Car locked overlay

- On startup: **`GET /nfc/status`** (tries `/nfc/status`, then `/api/nfc/status`) → read **`car_locked`**.
- While **`car_locked == true`**: full-screen overlay — *“🔒 VEHICLE LOCKED — SCAN KEYCARD ON MOBILE APP TO UNLOCK”*.
- Dismiss when:
  - **`vehicle_telemetry`** `patch` includes **`locks.locked == false`**, or
  - **`nfc_scan`** with **`event` / `status` / `result`** == **`car_unlocked`**.

---

## 3) Update trigger (tablet passive)

- Tablet **does not** poll for OTA (no **Check for updates** button on web/desktop in this repo).
- **`update_available`** → show **Update Available** and **auto-start** download + validation.

---

## 4) Awaiting NFC Approval screen

When **`update_pending_approval`** arrives (tablet only):

- Navigate to **Awaiting NFC approval** (before download).
- Show **version**, **changelog**, **scenario** label from `scenario_name` / `scenario` / `scenario_id`.
- Show *“🔑 SCAN KEYCARD ON MOBILE APP TO APPROVE”* with pulsing border / key icon animation.
- When **`update_available`** arrives next, Mobility transitions to **Update Available** and starts download automatically.

---

## 5) No NFC *scan* from tablet

The tablet **never** calls **`POST …/nfc/scan`**. Only the **mobile app** does. Read-only **`GET /nfc/status`** is allowed for lock UI.

---

## 6) APIs used (Mobility tablet)

| Endpoint | Purpose |
|---|---|
| `GET /nfc/status` | Initial **`car_locked`** on startup |
| `GET /api/vehicles/{vehicle_id}/snapshot` | Optional full vehicle state (not wired in Mobility by default) |
| `wss://…/ws` | All real-time events |

---

## Earlier: “No NFC System” (POST/GET scan routes)

The tablet still **must not** call NFC **scan** endpoints:

- Do not call **`POST /nfc/scan`**, **`GET /nfc/scan`**, **`GET /api/nfc/scan`**, **`GET /api/v1/nfc/scan`**.

**Android/iOS** Mobility still uses **`POST …/nfc/scan`** for phone OTA authorization — see **`MOBILE_APP_ENDPOINTS.md`**.

---

## OTA state / REST (optional)

| Kind | Pattern |
|------|---------|
| Vehicle snapshot | `GET /api/vehicles/{vehicle_id}/snapshot` or `GET /api/vehicle-status/{vehicle_id}` |
| OTA check (phones / admin tools) | `POST /api/updates/check` → fallbacks |
| Report | `POST /api/updates/report` → fallbacks |

---

## Related documents

| File | Use |
|------|-----|
| **`BACKEND_MOBILE_NFC.md`** | Full REST + WebSocket notes + phone **`POST /nfc/scan`** |
| **`MOBILE_APP_ENDPOINTS.md`** | Mobility **Android/iOS** |
| **`CAR_DASHBOARD_FRONTEND.md`** | Trustchain X presenter handoff |

---

## Optional: short LLM prompt (copy-paste)

```
Mobility tablet (web/desktop): GET /nfc/status for car_locked overlay; WS update_pending_approval → awaiting NFC UI; WS update_available → auto OTA; WS nfc_scan car_unlocked dismisses overlay; WS vehicle_telemetry locks.locked false dismisses overlay. No POST /nfc/scan from tablet. See CAR_DASHBOARD_ENDPOINTS.md.
```
