from fastapi import APIRouter

from pqcrypto_layer import PQ_ALGORITHM, load_or_generate_pq_keys

router = APIRouter(prefix="/crypto")


@router.get("/pq/status")
def pq_status():
    _, public_hex = load_or_generate_pq_keys()
    return {
        "enabled": True,
        "algorithm": PQ_ALGORITHM,
        "public_key_fingerprint": public_hex[:16],
    }


@router.get("/pq/public-key")
def pq_public_key():
    _, public_hex = load_or_generate_pq_keys()
    return {
        "algorithm": PQ_ALGORITHM,
        "public_key": public_hex,
    }
