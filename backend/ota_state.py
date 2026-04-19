import threading
import uuid
from datetime import datetime, timezone

_lock = threading.RLock()
_states: dict[str, dict] = {}


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _default_state() -> dict:
    return {
        "status": "idle",          # idle | queued | installed | blocked
        "package_id": None,
        "version": None,
        "requested_at": None,
        "update_job_id": None,
        "rejection_reason": None,
    }


def get_ota_state(vehicle_id: str) -> dict:
    with _lock:
        if vehicle_id not in _states:
            _states[vehicle_id] = _default_state()
        return dict(_states[vehicle_id])


def mark_update_available(vehicle_id: str, package: dict) -> dict:
    with _lock:
        s = get_ota_state(vehicle_id)
        s["status"] = "queued"
        s["package_id"] = package.get("package_id")
        s["version"] = package.get("version")
        s["requested_at"] = _now()
        s["update_job_id"] = f"ota_{uuid.uuid4().hex[:10]}"
        s["rejection_reason"] = None
        _states[vehicle_id] = s
        return dict(s)


def mark_no_update(vehicle_id: str) -> dict:
    with _lock:
        s = get_ota_state(vehicle_id)
        s["status"] = "idle"
        s["package_id"] = None
        s["version"] = None
        s["requested_at"] = _now()
        s["update_job_id"] = None
        s["rejection_reason"] = None
        _states[vehicle_id] = s
        return dict(s)


def mark_install_result(vehicle_id: str, installed: bool, package_id: str, version: str, reason: str = None) -> dict:
    with _lock:
        s = get_ota_state(vehicle_id)
        s["status"] = "installed" if installed else "blocked"
        s["package_id"] = package_id
        s["version"] = version
        s["requested_at"] = _now()
        s["rejection_reason"] = reason
        _states[vehicle_id] = s
        return dict(s)
