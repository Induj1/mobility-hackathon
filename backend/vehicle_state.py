from datetime import datetime, timezone
import threading

_lock = threading.Lock()

_state = {
    "vehicle_id":       "VH-001",
    "status":           "SECURE",
    "current_version":  "1.0.0",
    "trust_score":      95,
    "last_update":      datetime.now(timezone.utc).isoformat(),
}

def get_state() -> dict:
    from telemetry_state import get_telemetry
    with _lock:
        s = dict(_state)
    s["telemetry"] = get_telemetry()
    s["command_queue"] = {"pending": []}
    return s

def update_from_report(installed: bool, version: str, scenario: str = ""):
    with _lock:
        _state["last_update"] = datetime.now(timezone.utc).isoformat()
        if installed:
            _state["status"]          = "SECURE"
            _state["current_version"] = version
            _state["trust_score"]     = min(100, _state["trust_score"] + 5)
        else:
            _state["status"]      = "THREAT"
            _state["trust_score"] = max(0, _state["trust_score"] - 20)

def simulate_attack(vehicle_id: str):
    with _lock:
        _state["status"]      = "THREAT"
        _state["trust_score"] = max(0, _state["trust_score"] - 30)
        _state["last_update"] = datetime.now(timezone.utc).isoformat()

def simulate_safe(vehicle_id: str):
    with _lock:
        _state["status"]      = "SECURE"
        _state["trust_score"] = 95
        _state["last_update"] = datetime.now(timezone.utc).isoformat()
