from collections import deque
from datetime import datetime, timezone
import threading
from blockchain import append_event_block

_events: deque = deque(maxlen=200)
_lock = threading.Lock()

def log_event(
    device_id: str,
    package_id: str,
    version: str,
    result,           # bool (True=PASS, False=BLOCKED) or string ("INTERCEPTED")
    reason: str = None,
    scenario: str = "legitimate",
):
    if isinstance(result, bool):
        result_str = "PASS" if result else "BLOCKED"
        default_reason = "Installed successfully" if result else "Attack detected"
    else:
        result_str = result
        default_reason = reason or result
    with _lock:
        event = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "device_id": device_id,
            "package_id": package_id,
            "version": version,
            "result": result_str,
            "reason": reason or default_reason,
            "scenario": scenario,
        }
        _events.appendleft(event)
    try:
        append_event_block(event)
    except Exception as e:
        print(f"[BLOCKCHAIN] Failed to append event block: {e}")

def log_oem_event(vehicle_id: str, command_id: str, cmd_type: str, status: str):
    with _lock:
        _events.appendleft({
            "timestamp":  datetime.now(timezone.utc).isoformat(),
            "kind":       "oem.command",
            "vehicle_id": vehicle_id,
            "command_id": command_id,
            "type":       cmd_type,
            "status":     status,
            # dashboard-compatible fields
            "device_id":  vehicle_id,
            "result":     "PASS" if status == "succeeded" else "BLOCKED",
            "reason":     f"{cmd_type} → {status}",
            "scenario":   "oem_command",
            "package_id": "",
            "version":    "",
        })


def get_events(limit: int = 100) -> list:
    with _lock:
        return list(_events)[:limit]

def get_stats() -> dict:
    with _lock:
        evts = list(_events)
    blocked   = sum(1 for e in evts if e["result"] == "BLOCKED")
    installed = sum(1 for e in evts if e["result"] == "PASS")
    return {"total": len(evts), "blocked": blocked, "installed": installed}
