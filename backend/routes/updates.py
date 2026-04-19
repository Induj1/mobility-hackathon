from fastapi import APIRouter, HTTPException
from fastapi.responses import Response
from pydantic import BaseModel
from models import UpdateCheckRequest, UpdateCheckResponse, InstallReportRequest
from packages import PACKAGES
from events import log_event
from vehicle_state import update_from_report
from ota_state import get_ota_state, mark_install_result, mark_no_update, mark_update_available
from pqcrypto_layer import verify_firmware_pq_with_public
from ws_manager import manager

router = APIRouter(prefix="/updates")

def version_tuple(v: str):
    return tuple(int(x) for x in v.split('.'))

def pkg_to_response(pkg: dict) -> dict:
    return {
        "package_id": pkg["package_id"],
        "version": pkg["version"],
        "release_date": pkg["release_date"],
        "download_url": f"/updates/download/{pkg['package_id']}",
        "file_hash_sha256": pkg["file_hash_sha256"],
        "signature_ed25519": pkg["signature_ed25519"],
        "pq_algorithm": pkg.get("pq_algorithm"),
        "pq_public_key": pkg.get("pq_public_key"),
        "pq_signature": pkg.get("pq_signature"),
        "changelog": pkg["changelog"],
        "file_size_bytes": pkg["file_size_bytes"],
    }

@router.post("/check", response_model=UpdateCheckResponse)
def check_for_update(req: UpdateCheckRequest):
    vehicle_id = req.vehicle_id or "VH-001"
    current = version_tuple(req.current_version)
    best = None
    for pkg in PACKAGES.values():
        if version_tuple(pkg["version"]) > current:
            if best is None or version_tuple(pkg["version"]) > version_tuple(best["version"]):
                best = pkg
    if best is None:
        mark_no_update(vehicle_id)
        return UpdateCheckResponse(update_available=False, message="Already up to date")
    package = pkg_to_response(best)
    ota = mark_update_available(vehicle_id, package)
    manager.broadcast_sync({
        "type": "update_available",
        "vehicle_id": vehicle_id,
        "scenario_id": "manual_check",
        "package": package,
        "update_job_id": ota.get("update_job_id"),
    })
    return UpdateCheckResponse(
        update_available=True,
        package=package,
        message="Update available"
    )

@router.get("/download/{package_id}")
def download_package(package_id: str):
    pkg = PACKAGES.get(package_id)
    if not pkg:
        raise HTTPException(status_code=404, detail="Package not found")
    return Response(
        content=pkg["file_bytes"],
        media_type="application/octet-stream",
        headers={"Content-Disposition": f"attachment; filename={package_id}.bin"}
    )

class PqVerifyRequest(BaseModel):
    package_id: str
    pq_public_key: str
    pq_signature: str


@router.post("/verify-pq")
def verify_pq(req: PqVerifyRequest):
    pkg = PACKAGES.get(req.package_id)
    if not pkg:
        raise HTTPException(status_code=404, detail="Package not found")
    trusted_public = pkg.get("pq_public_key", "")
    valid = verify_firmware_pq_with_public(trusted_public, pkg["file_bytes"], req.pq_signature)
    if req.pq_public_key and req.pq_public_key != trusted_public:
        valid = False
    return {"valid": valid}


@router.get("/status")
def update_status(vehicle_id: str = "VH-001"):
    return {"vehicle_id": vehicle_id, "ota": get_ota_state(vehicle_id)}


@router.post("/report")
def report_install(req: InstallReportRequest):
    vehicle_id = req.vehicle_id or "VH-001"
    log_event(
        device_id=req.device_id,
        package_id=req.package_id,
        version=req.package_version,
        result=req.installed,
        reason=req.validation_result.rejection_reason,
        scenario=req.scenario,
    )
    ota = mark_install_result(
        vehicle_id=vehicle_id,
        installed=req.installed,
        package_id=req.package_id,
        version=req.package_version,
        reason=req.validation_result.rejection_reason,
    )
    manager.broadcast_sync({
        "type": "vehicle_telemetry",
        "vehicle_id": vehicle_id,
        "patch": {"ota": ota},
    })
    update_from_report(req.installed, req.package_version, req.scenario)
    status = "INSTALLED" if req.installed else "REJECTED"
    print(f"[REPORT] [{status}] device={req.device_id} pkg={req.package_id} "
          f"pq_valid={req.validation_result.pq_signature_valid} "
          f"reason={req.validation_result.rejection_reason}")
    if not req.installed:
        manager.broadcast_sync({
            "type": "security_alert",
            "reason": req.validation_result.rejection_reason or "Security threat detected",
            "scenario": req.scenario,
        })
    return {"acknowledged": True}
