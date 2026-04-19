# Mobility Hackathon — Secure OTA & Trust Platform

This repository is a **multi-surface mobility security demo**: a **FastAPI** backend that simulates signed firmware distribution, multi-node ledger events, presenter-driven attacks, and **WebSocket** broadcasts; a **Flutter** in-vehicle infotainment client with a full OTA validation UI; and a second **Flutter** companion app focused on trust scoring, alerts, and NFC-gated flows. Together they illustrate **zero-trust style verification** (hash, signature, version policy) and **live fleet storytelling** for hackathons and workshops.

### In plain English — what we built

Modern cars are partly **computers on wheels**. They get **over-the-air (OTA) “updates”**—new software delivered from the internet—just like your phone. That is convenient, but it also means a **fake or tampered update** could, in the real world, cause serious harm if the vehicle blindly installed it.

**What we did** is build a **storytelling demo**, not a real car ECU: a **central server** pretends to be the manufacturer’s update system, and two **apps** pretend to be (1) the **screen inside the car** and (2) a **phone in the owner’s pocket**. You can run a **live presentation** where someone “sends” a good update and everyone sees a **happy path** (download, checks, success), then someone sends a **bad or sneaky update** and the same screens show a **blocked update** and **clear warnings**—so the audience understands *why* the vehicle refused to trust the file.

We also layered in **extras an audience can feel**: **door animations** on the car picture (someone “opens” a door from a demo console), **optional tap-your-phone NFC** so only the right vehicle context gets an install, a **trust score** and **activity-style log** on the companion app, and a **ledger-style** record on the server so “what happened” is not only on one screen. **Cryptography** in the project is **real math in a simplified pipeline** (fingerprints of files, digital signatures, version rules)—enough to show the *idea* that **the car checks the update instead of trusting whoever sent it**.

**Bottom line for a non-technical reader:** we built a **coherent mini platform** that shows, in one room, how **connected mobility** can still **default to “verify, then install”** instead of **“trust the network.”**

---

## What You Get

| Layer | Folder | Role |
|--------|--------|------|
| **API & dashboards** | `backend/` | FastAPI server: OTA packages, signing (Ed25519 + simulated PQ layer), blockchain-style ledgers, NFC endpoints, WebSocket hub, static car imagery, HTML dashboards (`/dashboard`, `/corporate`), OpenAPI at `/docs`. |
| **In-car infotainment** | `Car Dashboard/` | Flutter app: OTA pipeline UI, map/weather, apps tray, Mia/avatar WebView, car-door imagery synced over WebSocket, NFC on mobile builds. |
| **Companion / trust UX** | `mythos mobile app/trustchain_x/` | Flutter app (TRUSTCHAIN X): vehicle status, trust score, logs, alerts, NFC scan flow, car-door WebSocket, demo/mock fallbacks. |

All three targets share the same **REST + WebSocket + `/static`** contract patterns documented inside each subproject.

---

## Architecture (High Level)

```mermaid
flowchart LR
  subgraph clients [Clients]
    CD[Car Dashboard Flutter]
    TC[Trustchain X Flutter]
  end
  subgraph server [Backend FastAPI]
    API[REST APIs]
    WS[WebSocket /ws]
    ST[Static files /static]
    SIG[Signing & packages]
    BC[Ledger nodes]
  end
  CD --> API
  TC --> API
  CD --> WS
  TC --> WS
  CD --> ST
  TC --> ST
  SIG --> API
  BC --> API
```

Typical demo flow:

1. Run the backend and open the **attacker / corporate** web UIs linked from the backend README.
2. Connect **Car Dashboard** (tablet or web) and **Trustchain X** (phone) to the same base URL.
3. Trigger a **legitimate** or **malicious** update from the server; clients run **download → SHA-256 → signature → version** checks and render **success** or **threat** states.
4. Optional: drive **car door** and **telemetry** messages over WebSocket for a synchronized multi-device story.

---

## Prerequisites

- **Python 3.11+** (recommended) for the backend.
- **Flutter** with a Dart SDK compatible with each app’s `pubspec.yaml` (Car Dashboard currently targets **Dart ^3.11**).
- Network access for WebSocket, HTTP(S), map tiles (Car Dashboard), and optional OpenWeather if configured.

---

## Backend (`backend/`)

### Install

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

### Run

```powershell
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

### Important URLs

| Resource | URL |
|----------|-----|
| API root | `http://localhost:8000/` |
| OpenAPI | `http://localhost:8000/docs` |
| Health | `http://localhost:8000/health` |
| Security monitor | `http://localhost:8000/dashboard` |
| Corporate portal | `http://localhost:8000/corporate` |

On first startup the server **creates** `backend/keys/` (Ed25519 PEM + hex public, simulated PQ key files) if missing. The console prints the **public key hex** for pasting into Flutter constants where the apps verify firmware. **`backend/keys/` and `backend/ledger/*.json` are gitignored** so clones never ship private material or stale ledger state; ledgers reinitialize from code when absent.

See **`backend/README.md`** for a short reference.

---

## Car Dashboard — Infotainment (`Car Dashboard/`)

Flutter project for the **primary in-vehicle** experience: OTA stages, WebSocket listeners, optional weather and maps, NFC, and presenter-driven door imagery.

```powershell
cd "Car Dashboard"
flutter pub get
flutter run
```

**Configuration:** defaults and env merge order are described in **`Car Dashboard/README.md`**. Copy **`assets/env.example`** to **`assets/env`** for local API bases and keys (the project intentionally keeps `assets/env` usable for web bundling; do not commit real secrets there if the repository is public).

**Web:**

```powershell
flutter run -d chrome
```

Deep dives: **`CAR_DASHBOARD_ENDPOINTS.md`**, **`MOBILE_APP_ENDPOINTS.md`**, **`BACKEND_MOBILE_NFC.md`**, **`CAR_DASHBOARD_FRONTEND.md`**.

---

## Trustchain X — Companion (`mythos mobile app/trustchain_x/`)

Second Flutter client emphasizing **trust score**, **alerts**, **activity logs**, **NFC**, and resilient HTTP with route fallbacks.

```powershell
cd "mythos mobile app\trustchain_x"
flutter pub get
flutter run
```

**Mock / no-backend mode:**

```powershell
flutter run -d chrome --dart-define=TRUSTCHAIN_MOCK_API=true
```

Integration spec: **`mythos mobile app/trustchain_x/BACKEND.md`**. Feature narrative: **`mythos mobile app/trustchain_x/README.md`**.

---

## WebSocket Message Types (Shared Concepts)

Clients listen on **`/ws`** for JSON frames. Common `type` values include:

- **`update_available`** — queue firmware metadata for the OTA UI.
- **`update_pending_approval`** — tablet-style gating before install.
- **`car_door`** — switch vehicle imagery (`normal`, `front-left`, …).
- **`security_alert`** — PQ / forgery style demo messaging.
- **`vehicle_telemetry`**, **`vehicle_location`**, **`command_result`** — HUD and map enrichment.

Exact shapes and client handling are documented in **Car Dashboard** and **Trustchain X** README files.

---

## Security & Repository Hygiene

- **Never commit** `backend/keys/`, real **`.env`** files, keystores, or production API keys. The tracked **`Car Dashboard/assets/env`** is a **template-style** file (empty keys, placeholder URLs). Put real `OPENWEATHER_API_KEY` and tunnel URLs only in your local copy; if a real key was ever in this tree, **rotate it** at the provider.
- After cloning, run the backend once to generate keys, then **align** the Flutter `kPublicKeyHex` (or equivalent) with the server’s printed public key if you need end-to-end signature verification to succeed.
- Treat firmware binaries under `backend/firmware/` as **demo artifacts**, not production ECU images.
- This stack is a **simulator**: production OTA would add secure boot, attestation, staged rollouts, key rotation, and fleet policy beyond this repo.

---

## GitHub: Initialize and Push

This folder may not have been a Git repository yet. From the repository root:

```powershell
cd "c:\Users\induj\Downloads\mobility hackathon"
git init
git add .
git status
git commit -m "Initial commit: mobility secure OTA platform"
```

Create an **empty** repository on GitHub (no README/license if you want to avoid merge conflicts), then:

```powershell
git remote add origin https://github.com/<YOUR_USER>/<YOUR_REPO>.git
git branch -M main
git push -u origin main
```

If GitHub rejects a push because large build artifacts were ever committed in the past, remove them from history with `git filter-repo` or BFG, or delete the local `**/build/` folders before the first commit (the root `.gitignore` already excludes them going forward).

---

## Repository Layout

```
mobility hackathon/
├── .gitignore                 # Root ignores: secrets, Python/Flutter builds, keys, ledger JSON
├── README.md                  # This file
├── backend/                   # FastAPI secure OTA server
├── Car Dashboard/             # Flutter infotainment + OTA
└── mythos mobile app/
    └── trustchain_x/          # Flutter companion (TRUSTCHAIN X)
```

---

## Troubleshooting

| Symptom | What to check |
|---------|----------------|
| WebSocket shows offline on a phone | Tunnel URL changed or backend down; set `BACKEND_BASE_URL` / `WEBSOCKET_URL` in `assets/env` or `--dart-define` (Car Dashboard README). |
| Signature verification fails | Backend regenerated keys; update Flutter public key constant from server startup logs. |
| ngrok HTML in JSON responses | Use `ngrok-skip-browser-warning` headers where documented; prefer a stable HTTPS host for demos. |
| Weather card empty on web | Ensure `assets/env` exists with `OPENWEATHER_API_KEY` and do a full restart after asset changes. |

---

## License / Status

Subprojects set `publish_to: 'none'` where applicable. Use this codebase for **education and demos** unless you add an explicit license file for distribution.
