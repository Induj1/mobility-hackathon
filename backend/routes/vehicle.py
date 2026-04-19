from fastapi import APIRouter

from blockchain import get_recent_blocks
from events import get_events
from ota_state import get_ota_state
from telemetry_state import get_telemetry
from vehicle_state import get_state, simulate_attack, simulate_safe

router = APIRouter()


def _status_response(vehicle_id: str = None):
    s = get_state()
    if vehicle_id:
        s["vehicle_id"] = vehicle_id
    vid = s.get("vehicle_id", "VH-001")
    s["telemetry"] = get_telemetry()
    s["ota"] = get_ota_state(vid)
    return s


def _logs_response():
    logs = []
    for block in get_recent_blocks(50):
        e = block.get("event", {})
        if not e:
            continue
        result = e.get("result", "UNKNOWN")
        level = "success" if result == "PASS" else "error"
        if result == "INTERCEPTED":
            level = "warn"
        logs.append(
            {
                "message": f"[{result}] {e.get('scenario', 'unknown')} - {e.get('reason', '')} [ledger:{block.get('hash', '')[:10]}]",
                "timestamp": block.get("timestamp", e.get("timestamp")),
                "level": level,
            }
        )
    if logs:
        return {"logs": logs}

    # Fallback for old in-memory events if ledger has no data yet.
    events = get_events(50)
    for e in events:
        result = e.get("result", "UNKNOWN")
        level = "success" if result == "PASS" else "error"
        if result == "INTERCEPTED":
            level = "warn"
        logs.append(
            {
                "message": f"[{result}] {e.get('scenario', 'unknown')} - {e.get('reason', '')}",
                "timestamp": e.get("timestamp"),
                "level": level,
            }
        )
    return {"logs": logs}


def _alerts_response():
    events = get_events(20)
    alerts = []
    for e in events:
        if e["result"] not in ("BLOCKED", "INTERCEPTED"):
            continue
        severity = "threat" if e["result"] == "BLOCKED" else "critical"
        alerts.append(
            {
                "id": e["timestamp"],
                "title": f"{e['result']}: {e['scenario']}",
                "vehicle_id": e.get("device_id", "VH-001"),
                "timestamp": e["timestamp"],
                "severity": severity,
                "detail": e.get("reason", ""),
            }
        )
    return alerts


@router.get("/vehicle-status")
@router.get("/api/vehicle-status")
def vehicle_status():
    return _status_response()


@router.get("/vehicle-status/{vehicle_id}")
@router.get("/api/vehicle-status/{vehicle_id}")
@router.get("/api/v1/vehicle-status/{vehicle_id}")
def vehicle_status_by_id(vehicle_id: str):
    return _status_response(vehicle_id)


@router.get("/logs")
@router.get("/api/logs")
@router.get("/api/v1/logs")
def logs():
    return _logs_response()


@router.get("/alerts")
@router.get("/api/alerts")
def alerts():
    return _alerts_response()


@router.post("/simulate-attack/{vehicle_id}")
@router.post("/api/simulate-attack/{vehicle_id}")
def demo_simulate_attack(vehicle_id: str):
    simulate_attack(vehicle_id)
    return get_state()


@router.post("/simulate-safe-update/{vehicle_id}")
@router.post("/api/simulate-safe-update/{vehicle_id}")
def demo_simulate_safe(vehicle_id: str):
    simulate_safe(vehicle_id)
    return get_state()
