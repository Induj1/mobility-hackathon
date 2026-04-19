from datetime import datetime, timezone
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel
from typing import Optional
from vehicle_state import get_state
from ota_state import get_ota_state
from telemetry_state import (
    get_telemetry, patch_telemetry,
    create_command, get_command, list_commands, VALID_COMMAND_TYPES,
    register_device, unregister_device,
)
from ws_manager import manager
from events import log_oem_event

router = APIRouter()

VEHICLE_ID = "VH-001"


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _broadcast_telemetry(vehicle_id: str):
    manager.broadcast_sync({
        "type":       "vehicle_telemetry",
        "vehicle_id": vehicle_id,
        "patch":      get_telemetry(),
    })


def _snapshot(vehicle_id: str = VEHICLE_ID) -> dict:
    state = get_state()
    state["vehicle_id"] = vehicle_id
    state["telemetry"]  = get_telemetry()
    state["ota"] = get_ota_state(vehicle_id)
    state["command_queue"] = {"pending": [c for c in list_commands(vehicle_id) if c["status"] == "pending"]}
    return state


# ── §6 List vehicles ──────────────────────────────────────────────────────────

@router.get("/vehicles")
@router.get("/api/vehicles")
@router.get("/api/v1/vehicles")
def list_vehicles():
    return {"items": [{"vehicle_id": VEHICLE_ID, "display_name": "Mythos ECU-001", "role": "owner"}]}


# ── §6.2 Session ──────────────────────────────────────────────────────────────

class SessionBody(BaseModel):
    vehicle_id: str = VEHICLE_ID

@router.post("/session/vehicle")
@router.post("/api/session/vehicle")
def set_session(body: SessionBody):
    return {"ok": True, "vehicle_id": body.vehicle_id}


# ── §1.2 Snapshot ─────────────────────────────────────────────────────────────

@router.get("/vehicles/{vehicle_id}/snapshot")
@router.get("/api/vehicles/{vehicle_id}/snapshot")
@router.get("/api/v1/vehicles/{vehicle_id}/snapshot")
def snapshot(vehicle_id: str):
    return _snapshot(vehicle_id)


# ── §2 Commands ───────────────────────────────────────────────────────────────

class CommandBody(BaseModel):
    type: str
    payload: dict = {}

@router.post("/vehicles/{vehicle_id}/commands")
@router.post("/api/vehicles/{vehicle_id}/commands")
def issue_command(vehicle_id: str, body: CommandBody,
                  idempotency_key: Optional[str] = None):
    if body.type not in VALID_COMMAND_TYPES:
        raise HTTPException(status_code=400, detail={"error": "unknown_command_type"})
    cmd = create_command(vehicle_id, body.type, body.payload)
    manager.broadcast_sync({
        "type":       "command_result",
        "vehicle_id": vehicle_id,
        "command_id": cmd["command_id"],
        "status":     cmd["status"],
    })
    _broadcast_telemetry(vehicle_id)
    log_oem_event(vehicle_id, cmd["command_id"], cmd["type"], cmd["status"])
    return cmd


@router.get("/vehicles/{vehicle_id}/commands")
@router.get("/api/vehicles/{vehicle_id}/commands")
def get_commands(vehicle_id: str, limit: int = 20):
    return {"items": list_commands(vehicle_id, limit)}


@router.get("/vehicles/{vehicle_id}/commands/{command_id}")
@router.get("/api/vehicles/{vehicle_id}/commands/{command_id}")
def get_command_status(vehicle_id: str, command_id: str):
    cmd = get_command(command_id)
    if not cmd:
        raise HTTPException(status_code=404, detail="Command not found")
    return cmd


# ── §3 Charging ───────────────────────────────────────────────────────────────

@router.get("/vehicles/{vehicle_id}/charge/session")
@router.get("/api/vehicles/{vehicle_id}/charge/session")
@router.get("/api/v1/vehicles/{vehicle_id}/charge/session")
def charge_session(vehicle_id: str):
    t = get_telemetry()
    b = t["battery"]
    return {
        "plugged":                  b["charging"] or b["charge_port_open"],
        "charging":                 b["charging"],
        "soc_percent":              b["soc_percent"],
        "limit_percent":            b["charge_limit_percent"],
        "power_kw":                 b["session_power_kw"],
        "energy_kwh_this_session":  round(b["session_power_kw"] * 0.58, 2),
        "time_to_limit_min":        b.get("time_to_limit_min"),
        "updated_at":               _now(),
    }


class ChargeLimitBody(BaseModel):
    limit_percent: int

@router.post("/vehicles/{vehicle_id}/charge/limit")
@router.post("/api/vehicles/{vehicle_id}/charge/limit")
def set_charge_limit(vehicle_id: str, body: ChargeLimitBody):
    if not (50 <= body.limit_percent <= 100):
        raise HTTPException(status_code=400, detail="limit_percent must be 50–100")
    patch_telemetry({"battery": {"charge_limit_percent": body.limit_percent}})
    _broadcast_telemetry(vehicle_id)
    return {"ok": True, "limit_percent": body.limit_percent}


class ChargePortBody(BaseModel):
    open: bool

@router.post("/vehicles/{vehicle_id}/charge/port")
@router.post("/api/vehicles/{vehicle_id}/charge/port")
def charge_port(vehicle_id: str, body: ChargePortBody):
    patch_telemetry({"battery": {"charge_port_open": body.open}})
    _broadcast_telemetry(vehicle_id)
    return {"ok": True, "charge_port_open": body.open}


@router.post("/vehicles/{vehicle_id}/charge/start")
@router.post("/api/vehicles/{vehicle_id}/charge/start")
def charge_start(vehicle_id: str):
    patch_telemetry({"battery": {"charging": True, "session_power_kw": 11.0}})
    _broadcast_telemetry(vehicle_id)
    return {"ok": True}


@router.post("/vehicles/{vehicle_id}/charge/stop")
@router.post("/api/vehicles/{vehicle_id}/charge/stop")
def charge_stop(vehicle_id: str):
    patch_telemetry({"battery": {"charging": False, "session_power_kw": 0.0}})
    _broadcast_telemetry(vehicle_id)
    return {"ok": True}


# ── §4 Climate ────────────────────────────────────────────────────────────────

@router.get("/vehicles/{vehicle_id}/climate")
@router.get("/api/vehicles/{vehicle_id}/climate")
@router.get("/api/v1/vehicles/{vehicle_id}/climate")
def get_climate(vehicle_id: str):
    return get_telemetry()["climate"]


class ClimateBody(BaseModel):
    on: Optional[bool] = None
    target_temp_c: Optional[float] = None
    defrost_front: Optional[bool] = None
    defrost_rear: Optional[bool] = None
    preconditioning: Optional[bool] = None

@router.post("/vehicles/{vehicle_id}/climate")
@router.post("/api/vehicles/{vehicle_id}/climate")
def set_climate(vehicle_id: str, body: ClimateBody):
    patch = {k: v for k, v in body.model_dump().items() if v is not None}
    patch_telemetry({"climate": patch})
    _broadcast_telemetry(vehicle_id)
    return get_telemetry()["climate"]


# ── §5 Location ───────────────────────────────────────────────────────────────

@router.get("/vehicles/{vehicle_id}/location")
@router.get("/api/vehicles/{vehicle_id}/location")
@router.get("/api/v1/vehicles/{vehicle_id}/location")
def get_location(vehicle_id: str):
    return get_telemetry()["location"]


# ── §7 Push registration ──────────────────────────────────────────────────────

class PushRegisterBody(BaseModel):
    platform: str
    token: str
    vehicle_ids: list = [VEHICLE_ID]
    app_version: str = ""

@router.post("/devices/push/register")
@router.post("/api/devices/push/register")
def push_register(body: PushRegisterBody):
    dev_id = register_device(body.platform, body.token, body.vehicle_ids, body.app_version)
    return {"device_id": dev_id}


@router.delete("/devices/push/{device_id}")
@router.post("/devices/push/unregister")
@router.post("/api/devices/push/unregister")
def push_unregister(device_id: str = None, body: dict = None):
    did = device_id or (body or {}).get("device_id") or (body or {}).get("token", "")
    ok = unregister_device(did)
    return {"ok": ok}
