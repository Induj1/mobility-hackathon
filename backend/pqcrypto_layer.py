import base64
import hashlib
import os
import secrets

KEYS_DIR = "keys"
PQ_ALGORITHM = "CRYSTALS-Dilithium2 (simulated)"


def _paths() -> tuple[str, str]:
    return (
        os.path.join(KEYS_DIR, "pq_private.key"),
        os.path.join(KEYS_DIR, "pq_public.key"),
    )


def load_or_generate_pq_keys() -> tuple[str, str]:
    os.makedirs(KEYS_DIR, exist_ok=True)
    priv_path, pub_path = _paths()
    if os.path.exists(priv_path) and os.path.exists(pub_path):
        with open(priv_path, "r", encoding="utf-8") as f:
            private_hex = f.read().strip()
        with open(pub_path, "r", encoding="utf-8") as f:
            public_hex = f.read().strip()
        print("[PQC] Loaded existing simulated PQ keys.")
        return private_hex, public_hex

    private_hex = secrets.token_hex(48)
    public_hex = hashlib.sha256(private_hex.encode("utf-8")).hexdigest()
    with open(priv_path, "w", encoding="utf-8") as f:
        f.write(private_hex)
    with open(pub_path, "w", encoding="utf-8") as f:
        f.write(public_hex)
    print("[PQC] Generated simulated PQ keys.")
    return private_hex, public_hex


def _public_from_private(private_hex: str) -> str:
    return hashlib.sha256(private_hex.encode("utf-8")).hexdigest()


def sign_firmware_pq(private_hex: str, file_bytes: bytes) -> str:
    public_hex = _public_from_private(private_hex)
    digest = hashlib.sha256(file_bytes).hexdigest()
    sig_raw = hashlib.sha512(f"{public_hex}:{digest}:pq".encode("utf-8")).digest()
    return base64.b64encode(sig_raw).decode("utf-8")


def verify_firmware_pq_with_public(public_hex: str, file_bytes: bytes, signature_b64: str) -> bool:
    digest = hashlib.sha256(file_bytes).hexdigest()
    sig_raw = hashlib.sha512(f"{public_hex}:{digest}:pq".encode("utf-8")).digest()
    expected = base64.b64encode(sig_raw).decode("utf-8")
    return secrets.compare_digest(expected, signature_b64)


def verify_firmware_pq(private_hex: str, file_bytes: bytes, signature_b64: str) -> bool:
    public_hex = _public_from_private(private_hex)
    return verify_firmware_pq_with_public(public_hex, file_bytes, signature_b64)


def generate_rogue_pq_signature(file_bytes: bytes) -> str:
    rogue_private = secrets.token_hex(48)
    return sign_firmware_pq(rogue_private, file_bytes)
