from fastapi import APIRouter
from nfc_state import get_pending, clear_pending, has_pending
from telemetry_state import patch_telemetry, get_telemetry
from ws_manager import manager

router = APIRouter(prefix="/nfc")
VEHICLE_ID = "VH-001"


@router.post("/scan")
@router.get("/scan")
def nfc_scan():
    # Priority 1: approve a pending OTA update
    pending = get_pending()
    if pending:
        clear_pending()
        manager.broadcast_sync({**pending, "type": "update_available"})
        manager.broadcast_sync({
            "type": "nfc_scan",
            "action": "update_approved",
            "vehicle_id": VEHICLE_ID,
            "scenario_id": pending.get("scenario_id"),
        })
        print(f"[NFC] Update approved: {pending.get('scenario_id')}")
        return {"action": "update_approved", "scenario_id": pending.get("scenario_id")}

    # Priority 2: unlock the car
    telemetry = get_telemetry()
    if telemetry["locks"]["locked"]:
        patch_telemetry({"locks": {"locked": False}})
        manager.broadcast_sync({
            "type": "vehicle_telemetry",
            "vehicle_id": VEHICLE_ID,
            "patch": get_telemetry(),
        })
        manager.broadcast_sync({
            "type": "nfc_scan",
            "action": "car_unlocked",
            "vehicle_id": VEHICLE_ID,
        })
        print("[NFC] Car unlocked")
        return {"action": "car_unlocked"}

    return {"action": "none"}


@router.get("/status")
def nfc_status():
    telemetry = get_telemetry()
    pending = get_pending()
    return {
        "car_locked": telemetry["locks"]["locked"],
        "pending_update": has_pending(),
        "pending_scenario": pending.get("scenario_id") if pending else None,
    }
