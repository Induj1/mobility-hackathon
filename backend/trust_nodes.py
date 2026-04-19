from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import (
    Encoding, PublicFormat, PrivateFormat, NoEncryption,
    load_pem_private_key
)
import hashlib, base64, os

KEYS_DIR = "keys"

NODES = [
    {"id": "node-alpha", "name": "Trust Node Alpha"},
    {"id": "node-beta",  "name": "Trust Node Beta"},
    {"id": "node-gamma", "name": "Trust Node Gamma"},
]

THRESHOLD = 2  # minimum valid signatures required

_node_keys: dict[str, tuple] = {}  # node_id -> (private_key, pub_hex)

def load_or_generate_node_keys():
    os.makedirs(KEYS_DIR, exist_ok=True)
    for node in NODES:
        nid = node["id"]
        priv_path = f"{KEYS_DIR}/{nid}.private.key"
        pub_path  = f"{KEYS_DIR}/{nid}.public.key"
        if os.path.exists(priv_path):
            with open(priv_path, "rb") as f:
                pk = load_pem_private_key(f.read(), password=None)
            with open(pub_path, "r") as f:
                pub_hex = f.read().strip()
        else:
            pk = Ed25519PrivateKey.generate()
            with open(priv_path, "wb") as f:
                f.write(pk.private_bytes(Encoding.PEM, PrivateFormat.PKCS8, NoEncryption()))
            pub_hex = pk.public_key().public_bytes(Encoding.Raw, PublicFormat.Raw).hex()
            with open(pub_path, "w") as f:
                f.write(pub_hex)
        _node_keys[nid] = (pk, pub_hex)
        print(f"[TRUST] {nid} public key: {pub_hex}")
    return _node_keys

def sign_with_node(node_id: str, file_bytes: bytes) -> str:
    pk, _ = _node_keys[node_id]
    digest = hashlib.sha256(file_bytes).digest()
    return base64.b64encode(pk.sign(digest)).decode()

def get_node_public_key(node_id: str) -> str:
    return _node_keys[node_id][1]

def get_all_node_ids() -> list[str]:
    return [n["id"] for n in NODES]

def get_all_node_public_keys() -> dict[str, str]:
    return {nid: pub_hex for nid, (_, pub_hex) in _node_keys.items()}

def generate_rogue_signature(file_bytes: bytes) -> str:
    rogue = Ed25519PrivateKey.generate()
    digest = hashlib.sha256(file_bytes).digest()
    return base64.b64encode(rogue.sign(digest)).decode()
