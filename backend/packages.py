import os
from crypto import sign_firmware, compute_sha256_hex
from pqcrypto_layer import sign_firmware_pq, PQ_ALGORITHM

FIRMWARE_DIR = "firmware"
PACKAGES: dict[str, dict] = {}

def generate_dummy_firmware(version: str, size_kb: int = 100) -> bytes:
    os.makedirs(FIRMWARE_DIR, exist_ok=True)
    path = f"{FIRMWARE_DIR}/v{version}.bin"
    if not os.path.exists(path):
        header = f"SECURE_FIRMWARE_VERSION={version}\nBUILD=2026-04-17\n".encode()
        padding = b'\xAB\xCD' * ((size_kb * 1024 - len(header)) // 2 + 1)
        content = (header + padding)[:size_kb * 1024]
        with open(path, "wb") as f:
            f.write(content)
    with open(path, "rb") as f:
        return f.read()

def init_packages(private_key, pq_private_hex: str, pq_public_hex: str):
    global PACKAGES

    v2_bytes = generate_dummy_firmware("2.0.0")
    PACKAGES["pkg-v2-legit"] = {
        "package_id": "pkg-v2-legit",
        "version": "2.0.0",
        "release_date": "2026-04-17T10:00:00Z",
        "file_bytes": v2_bytes,
        "file_hash_sha256": compute_sha256_hex(v2_bytes),
        "signature_ed25519": sign_firmware(private_key, v2_bytes),
        "pq_algorithm": PQ_ALGORITHM,
        "pq_public_key": pq_public_hex,
        "pq_signature": sign_firmware_pq(pq_private_hex, v2_bytes),
        "changelog": "Critical security patch + CAN bus performance improvements",
        "file_size_bytes": len(v2_bytes),
    }

    v09_bytes = generate_dummy_firmware("0.9.0")
    PACKAGES["pkg-v09-old"] = {
        "package_id": "pkg-v09-old",
        "version": "0.9.0",
        "release_date": "2025-01-01T00:00:00Z",
        "file_bytes": v09_bytes,
        "file_hash_sha256": compute_sha256_hex(v09_bytes),
        "signature_ed25519": sign_firmware(private_key, v09_bytes),
        "pq_algorithm": PQ_ALGORITHM,
        "pq_public_key": pq_public_hex,
        "pq_signature": sign_firmware_pq(pq_private_hex, v09_bytes),
        "changelog": "Old vulnerable firmware",
        "file_size_bytes": len(v09_bytes),
    }

    print(f"[PACKAGES] Initialized {len(PACKAGES)} firmware packages.")
