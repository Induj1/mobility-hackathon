from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import (
    Encoding, PublicFormat, PrivateFormat, NoEncryption,
    load_pem_private_key
)
import hashlib, base64, os

KEYS_DIR = "keys"

def load_or_generate_keys():
    os.makedirs(KEYS_DIR, exist_ok=True)
    priv_path = f"{KEYS_DIR}/private.key"
    pub_path  = f"{KEYS_DIR}/public.key"
    if os.path.exists(priv_path):
        with open(priv_path, "rb") as f:
            private_key = load_pem_private_key(f.read(), password=None)
        with open(pub_path, "r") as f:
            pub_hex = f.read().strip()
        print(f"[CRYPTO] Loaded existing keys.")
    else:
        private_key = Ed25519PrivateKey.generate()
        with open(priv_path, "wb") as f:
            f.write(private_key.private_bytes(Encoding.PEM, PrivateFormat.PKCS8, NoEncryption()))
        pub_hex = private_key.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw).hex()
        with open(pub_path, "w") as f:
            f.write(pub_hex)
        print(f"[CRYPTO] Keys generated.")
    print(f"[CRYPTO] Public key (hex) — paste into Flutter app:\n  {pub_hex}\n")
    return private_key, pub_hex

def sign_firmware(private_key: Ed25519PrivateKey, file_bytes: bytes) -> str:
    digest = hashlib.sha256(file_bytes).digest()
    return base64.b64encode(private_key.sign(digest)).decode()

def compute_sha256_hex(file_bytes: bytes) -> str:
    return hashlib.sha256(file_bytes).hexdigest()

def generate_rogue_signature(file_bytes: bytes) -> str:
    rogue_key = Ed25519PrivateKey.generate()
    digest = hashlib.sha256(file_bytes).digest()
    return base64.b64encode(rogue_key.sign(digest)).decode()
