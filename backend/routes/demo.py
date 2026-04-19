from fastapi import APIRouter
from events import log_event, _events
from packages import PACKAGES
from crypto import generate_rogue_signature
from pqcrypto_layer import generate_rogue_pq_signature
from telemetry_state import patch_telemetry, get_telemetry
from ws_manager import manager
from intercept import is_intercepting, set_intercept
from nfc_state import set_pending, clear_pending
import threading, time, random

router = APIRouter(prefix="/demo")

_auto_running = False
_auto_thread  = None

SCENARIO_IDS = ["tampered_firmware", "rogue_signature", "downgrade_attack", "pq_signature_forged", "legitimate"]

@router.post("/simulate/{scenario_id}")
def simulate(scenario_id: str):
    payload = _build_payload(scenario_id)
    if payload is None:
        return {"error": "unknown scenario"}
    # Store as pending — NFC approval on mobile releases it to the tablet
    set_pending(payload)
    manager.broadcast_sync({
        "type": "update_pending_approval",
        "scenario_id": scenario_id,
        "package": payload.get("package"),
        "reset_version_to": payload.get("reset_version_to"),
    })
    print(f"[DEMO] Queued '{scenario_id}' — awaiting NFC approval. Clients: {len(manager.active)}")
    return {"queued": scenario_id, "awaiting_nfc": True, "clients": len(manager.active)}

@router.post("/auto/start")
def auto_start():
    global _auto_running, _auto_thread
    if _auto_running:
        return {"status": "already running"}
    _auto_running = True
    _auto_thread = threading.Thread(target=_auto_loop, daemon=True)
    _auto_thread.start()
    return {"status": "started"}

@router.post("/auto/stop")
def auto_stop():
    global _auto_running
    _auto_running = False
    return {"status": "stopped"}

@router.get("/auto/status")
def auto_status():
    return {"running": _auto_running, "connected_tablets": len(manager.active)}

@router.post("/clear")
def clear_events():
    _events.clear()
    return {"cleared": True}

@router.post("/intercept/on")
def intercept_on():
    set_intercept(True)
    return {"intercept": True}

@router.post("/intercept/off")
def intercept_off():
    set_intercept(False)
    return {"intercept": False}

@router.get("/intercept/status")
def intercept_status():
    return {"intercept": is_intercepting()}

VALID_DOORS = {"normal", "front-left", "front-right", "back-left", "back-right", "boot", "engine"}

@router.post("/car-door/{door}")
def car_door(door: str):
    if door not in VALID_DOORS:
        return {"error": "unknown door"}
    doors = {
        "front_left": "closed",
        "front_right": "closed",
        "rear_left": "closed",
        "rear_right": "closed",
        "trunk": "closed",
        "frunk": "closed",
        "hood": "closed",
    }
    if door == "front-left":
        doors["front_left"] = "open"
    elif door == "front-right":
        doors["front_right"] = "open"
    elif door == "back-left":
        doors["rear_left"] = "open"
    elif door == "back-right":
        doors["rear_right"] = "open"
    elif door == "boot":
        doors["trunk"] = "open"
    elif door == "engine":
        doors["hood"] = "open"
    patch_telemetry({"locks": {"doors": doors}})
    manager.broadcast_sync({"type": "car_door", "door": door})
    manager.broadcast_sync({
        "type": "vehicle_telemetry",
        "vehicle_id": "VH-001",
        "patch": {"locks": {"doors": get_telemetry()["locks"]["doors"]}},
    })
    print(f"[DEMO] Car door '{door}' broadcast to {len(manager.active)} tablet(s)")
    return {"door": door, "clients": len(manager.active)}

# ── payload builders ──────────────────────────────────────────────────────────

def _build_payload(scenario_id: str) -> dict | None:
    pkg = PACKAGES.get("pkg-v2-legit")

    # reset_version_to resets the tablet's currentVersion before validation,
    # ensuring the demo always starts from v1.0.0 regardless of prior runs.

    if scenario_id == "tampered_firmware":
        return {
            "type": "update_available",
            "scenario_id": scenario_id,
            "reset_version_to": "1.0.0",
            "package": {
                "package_id":        pkg["package_id"],
                "version":           pkg["version"],
                "release_date":      pkg["release_date"],
                "download_url":      f"/attack/download/tampered/{pkg['package_id']}",
                "file_hash_sha256":  pkg["file_hash_sha256"],
                "signature_ed25519": pkg["signature_ed25519"],
                "pq_algorithm":      pkg["pq_algorithm"],
                "pq_public_key":     pkg["pq_public_key"],
                "pq_signature":      pkg["pq_signature"],
                "changelog":         pkg["changelog"],
                "file_size_bytes":   pkg["file_size_bytes"],
            }
        }

    if scenario_id == "rogue_signature":
        return {
            "type": "update_available",
            "scenario_id": scenario_id,
            "reset_version_to": "1.0.0",
            "package": {
                "package_id":        pkg["package_id"],
                "version":           pkg["version"],
                "release_date":      pkg["release_date"],
                "download_url":      f"/updates/download/{pkg['package_id']}",
                "file_hash_sha256":  pkg["file_hash_sha256"],
                "signature_ed25519": generate_rogue_signature(pkg["file_bytes"]),
                "pq_algorithm":      pkg["pq_algorithm"],
                "pq_public_key":     pkg["pq_public_key"],
                "pq_signature":      pkg["pq_signature"],
                "changelog":         pkg["changelog"],
                "file_size_bytes":   pkg["file_size_bytes"],
            }
        }

    if scenario_id == "downgrade_attack":
        old = PACKAGES.get("pkg-v09-old")
        return {
            "type": "update_available",
            "scenario_id": scenario_id,
            "reset_version_to": "1.0.0",
            "package": {
                "package_id":        old["package_id"],
                "version":           old["version"],
                "release_date":      old["release_date"],
                "download_url":      f"/updates/download/{old['package_id']}",
                "file_hash_sha256":  old["file_hash_sha256"],
                "signature_ed25519": old["signature_ed25519"],
                "pq_algorithm":      old["pq_algorithm"],
                "pq_public_key":     old["pq_public_key"],
                "pq_signature":      old["pq_signature"],
                "changelog":         "Emergency rollback to previous stable version",
                "file_size_bytes":   old["file_size_bytes"],
            }
        }

    if scenario_id == "pq_signature_forged":
        return {
            "type": "update_available",
            "scenario_id": scenario_id,
            "reset_version_to": "1.0.0",
            "package": {
                "package_id":        pkg["package_id"],
                "version":           pkg["version"],
                "release_date":      pkg["release_date"],
                "download_url":      f"/updates/download/{pkg['package_id']}",
                "file_hash_sha256":  pkg["file_hash_sha256"],
                "signature_ed25519": pkg["signature_ed25519"],
                "pq_algorithm":      pkg["pq_algorithm"],
                "pq_public_key":     pkg["pq_public_key"],
                "pq_signature":      generate_rogue_pq_signature(pkg["file_bytes"]),
                "changelog":         "Contains forged post-quantum signature",
                "file_size_bytes":   pkg["file_size_bytes"],
            }
        }

    if scenario_id == "legitimate":
        return {
            "type": "update_available",
            "scenario_id": scenario_id,
            "reset_version_to": "1.0.0",
            "package": {
                "package_id":        pkg["package_id"],
                "version":           pkg["version"],
                "release_date":      pkg["release_date"],
                "download_url":      f"/updates/download/{pkg['package_id']}",
                "file_hash_sha256":  pkg["file_hash_sha256"],
                "signature_ed25519": pkg["signature_ed25519"],
                "pq_algorithm":      pkg["pq_algorithm"],
                "pq_public_key":     pkg["pq_public_key"],
                "pq_signature":      pkg["pq_signature"],
                "changelog":         pkg["changelog"],
                "file_size_bytes":   pkg["file_size_bytes"],
            }
        }

    return None

def _auto_loop():
    weights = [3, 3, 2, 2, 1]   # bias toward attacks
    while _auto_running:
        scenario = random.choices(SCENARIO_IDS, weights=weights, k=1)[0]
        payload = _build_payload(scenario)
        if payload:
            clear_pending()  # auto-fire bypasses NFC approval
            manager.broadcast_sync(payload)
            print(f"[AUTO] Pushed '{scenario}' (NFC bypassed)")
        time.sleep(random.uniform(2, 5))
