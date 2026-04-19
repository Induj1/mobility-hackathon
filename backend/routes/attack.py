from fastapi import APIRouter
from fastapi.responses import Response

from crypto import generate_rogue_signature
from models import AttackScenariosResponse, UpdateCheckRequest, UpdateCheckResponse
from packages import PACKAGES
from pqcrypto_layer import generate_rogue_pq_signature
from routes.updates import pkg_to_response

router = APIRouter(prefix="/attack")

SCENARIOS = [
    {
        "id": "tampered_firmware",
        "name": "Tampered Firmware",
        "description": "Binary modified after signing - SHA-256 hash mismatch",
        "endpoint": "/attack/check/tampered_firmware",
    },
    {
        "id": "rogue_signature",
        "name": "Rogue Server / Bad Signature",
        "description": "Package signed with unknown private key - Ed25519 signature invalid",
        "endpoint": "/attack/check/rogue_signature",
    },
    {
        "id": "downgrade_attack",
        "name": "Downgrade Attack",
        "description": "Attacker pushes older vulnerable firmware v0.9.0 - anti-rollback blocks it",
        "endpoint": "/attack/check/downgrade_attack",
    },
    {
        "id": "pq_signature_forged",
        "name": "Forged PQ Signature",
        "description": "Hash + Ed25519 pass but post-quantum signature is forged",
        "endpoint": "/attack/check/pq_signature_forged",
    },
]


@router.get("/scenarios", response_model=AttackScenariosResponse)
def get_scenarios():
    return AttackScenariosResponse(scenarios=SCENARIOS)


@router.post("/check/{scenario_id}", response_model=UpdateCheckResponse)
def trigger_attack(scenario_id: str, req: UpdateCheckRequest):
    _ = req
    handlers = {
        "tampered_firmware": _tampered_firmware,
        "rogue_signature": _rogue_signature,
        "downgrade_attack": _downgrade,
        "pq_signature_forged": _pq_signature_forged,
    }
    handler = handlers.get(scenario_id)
    if not handler:
        return UpdateCheckResponse(update_available=False, message="Unknown scenario")
    return handler()


@router.get("/download/tampered/{package_id}")
def download_tampered(package_id: str):
    pkg = PACKAGES.get(package_id) or PACKAGES["pkg-v2-legit"]
    tampered = bytearray(pkg["file_bytes"])
    tampered[200] = (tampered[200] + 0xFF) % 256
    tampered[201] = (tampered[201] + 0xAB) % 256
    tampered[202] = (tampered[202] + 0xCD) % 256
    return Response(content=bytes(tampered), media_type="application/octet-stream")


def _tampered_firmware() -> UpdateCheckResponse:
    pkg = PACKAGES["pkg-v2-legit"]
    p = pkg_to_response(pkg)
    p["download_url"] = f"/attack/download/tampered/{pkg['package_id']}"
    return UpdateCheckResponse(update_available=True, package=p, message="Update available")


def _rogue_signature() -> UpdateCheckResponse:
    pkg = PACKAGES["pkg-v2-legit"]
    p = pkg_to_response(pkg)
    p["signature_ed25519"] = generate_rogue_signature(pkg["file_bytes"])
    return UpdateCheckResponse(update_available=True, package=p, message="Update available")


def _downgrade() -> UpdateCheckResponse:
    pkg = PACKAGES["pkg-v09-old"]
    p = pkg_to_response(pkg)
    p["changelog"] = "Emergency rollback to previous stable version"
    return UpdateCheckResponse(update_available=True, package=p, message="Update available")


def _pq_signature_forged() -> UpdateCheckResponse:
    pkg = PACKAGES["pkg-v2-legit"]
    p = pkg_to_response(pkg)
    p["pq_signature"] = generate_rogue_pq_signature(pkg["file_bytes"])
    p["changelog"] = "Contains forged post-quantum signature"
    return UpdateCheckResponse(update_available=True, package=p, message="Update available")
