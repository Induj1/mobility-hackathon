import threading
import uuid
from datetime import datetime, timezone

_lock = threading.Lock()

_telemetry = {
    "online": True,
    "locks": {
        "locked": True,
        "doors": {
            "front_left":  "closed",
            "front_right": "closed",
            "rear_left":   "closed",
            "rear_right":  "closed",
            "trunk":       "closed",
            "frunk":       "closed",
            "hood":        "closed",
        },
    },
    "climate": {
        "on":              False,
        "target_temp_c":   21.0,
        "inside_temp_c":   18.5,
        "defrost_front":   False,
        "defrost_rear":    False,
        "preconditioning": False,
    },
    "battery": {
        "soc_percent":          78,
        "range_km":             312,
        "charging":             True,
        "charge_limit_percent": 80,
        "charge_port_open":     False,
        "session_power_kw":     11.0,
        "time_to_limit_min":    42,
    },
    "location": {
        "lat":        37.4419,
        "lng":        -122.1430,
        "label":      "Palo Alto",
        "heading_deg": 90,
        "accuracy_m":  12,
        "updated_at": "2026-04-18T11:58:00.000Z",
    },
    "odometer_km": 12450.3,
}

# command_id -> command dict
_commands: dict[str, dict] = {}

# registered push devices
_push_devices: dict[str, dict] = {}


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


# ── Telemetry ─────────────────────────────────────────────────────────────────

def get_telemetry() -> dict:
    with _lock:
        import copy
        return copy.deepcopy(_telemetry)


def patch_telemetry(patch: dict):
    """Deep-merge patch into _telemetry."""
    with _lock:
        _deep_merge(_telemetry, patch)


def _deep_merge(base: dict, patch: dict):
    for k, v in patch.items():
        if isinstance(v, dict) and isinstance(base.get(k), dict):
            _deep_merge(base[k], v)
        else:
            base[k] = v


# ── Commands ──────────────────────────────────────────────────────────────────

VALID_COMMAND_TYPES = {
    "lock.set", "door.actuate", "climate.set",
    "charge.set_limit", "charge.port", "charge.start", "charge.stop",
    "horn.flash", "lights.flash",
}


def create_command(vehicle_id: str, cmd_type: str, payload: dict) -> dict:
    cmd_id = "cmd_" + uuid.uuid4().hex[:8]
    cmd = {
        "command_id":   cmd_id,
        "vehicle_id":   vehicle_id,
        "type":         cmd_type,
        "payload":      payload,
        "status":       "pending",
        "created_at":   _now(),
        "completed_at": None,
        "error":        None,
    }
    with _lock:
        _commands[cmd_id] = cmd
    # Apply effect immediately (simulated instant execution)
    _apply_command(vehicle_id, cmd_type, payload, cmd_id)
    return cmd


def get_command(command_id: str) -> dict | None:
    with _lock:
        return dict(_commands[command_id]) if command_id in _commands else None


def list_commands(vehicle_id: str, limit: int = 20) -> list[dict]:
    with _lock:
        cmds = [dict(c) for c in _commands.values() if c["vehicle_id"] == vehicle_id]
    cmds.sort(key=lambda c: c["created_at"], reverse=True)
    return cmds[:limit]


def _apply_command(vehicle_id: str, cmd_type: str, payload: dict, cmd_id: str):
    """Simulate instant command execution and update telemetry."""
    with _lock:
        try:
            if cmd_type == "lock.set":
                _telemetry["locks"]["locked"] = payload.get("locked", True)
            elif cmd_type == "door.actuate":
                door = payload.get("door", "")
                state = "open" if payload.get("open") else "closed"
                if door in _telemetry["locks"]["doors"]:
                    _telemetry["locks"]["doors"][door] = state
            elif cmd_type == "climate.set":
                for k in ("on", "target_temp_c", "defrost_front", "defrost_rear", "preconditioning"):
                    if k in payload:
                        _telemetry["climate"][k] = payload[k]
            elif cmd_type == "charge.set_limit":
                _telemetry["battery"]["charge_limit_percent"] = payload.get("limit_percent", 80)
            elif cmd_type == "charge.port":
                _telemetry["battery"]["charge_port_open"] = payload.get("open", False)
            elif cmd_type == "charge.start":
                _telemetry["battery"]["charging"] = True
            elif cmd_type == "charge.stop":
                _telemetry["battery"]["charging"] = False
                _telemetry["battery"]["session_power_kw"] = 0.0
            _commands[cmd_id]["status"]       = "succeeded"
            _commands[cmd_id]["completed_at"] = _now()
        except Exception as e:
            _commands[cmd_id]["status"] = "failed"
            _commands[cmd_id]["error"]  = str(e)


# ── Push devices ──────────────────────────────────────────────────────────────

def register_device(platform: str, token: str, vehicle_ids: list, app_version: str = "") -> str:
    dev_id = "dev_" + uuid.uuid4().hex[:10]
    with _lock:
        _push_devices[dev_id] = {
            "device_id":   dev_id,
            "platform":    platform,
            "token":       token,
            "vehicle_ids": vehicle_ids,
            "app_version": app_version,
            "registered_at": _now(),
        }
    return dev_id


def unregister_device(device_id: str) -> bool:
    with _lock:
        return _push_devices.pop(device_id, None) is not None
