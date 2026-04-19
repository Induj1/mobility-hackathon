import hashlib
import json
import os
import threading
from datetime import datetime, timezone

NODES = ["node-alpha", "node-beta", "node-gamma"]
LEDGER_DIR = "ledger"

_lock = threading.RLock()
_ledgers: dict[str, list[dict]] = {}


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _ledger_path(node_id: str) -> str:
    return os.path.join(LEDGER_DIR, f"{node_id}.json")


def _block_hash(index: int, timestamp: str, prev_hash: str, event: dict) -> str:
    payload = {
        "index": index,
        "timestamp": timestamp,
        "prev_hash": prev_hash,
        "event": event,
    }
    raw = json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


def _genesis_block() -> dict:
    event = {
        "type": "GENESIS",
        "message": "TRUSTCHAIN-X ledger initialized",
    }
    timestamp = "2026-04-18T00:00:00+00:00"
    genesis = {
        "index": 0,
        "timestamp": timestamp,
        "event": event,
        "prev_hash": "0" * 64,
    }
    genesis["hash"] = _block_hash(
        genesis["index"], genesis["timestamp"], genesis["prev_hash"], genesis["event"]
    )
    return genesis


def _save_node(node_id: str):
    os.makedirs(LEDGER_DIR, exist_ok=True)
    with open(_ledger_path(node_id), "w", encoding="utf-8") as f:
        json.dump(_ledgers[node_id], f, indent=2)


def _load_node(node_id: str):
    path = _ledger_path(node_id)
    if os.path.exists(path):
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, list) and data:
            _ledgers[node_id] = data
            return
    _ledgers[node_id] = [_genesis_block()]
    _save_node(node_id)


def init_ledgers():
    with _lock:
        for node_id in NODES:
            _load_node(node_id)
    print(f"[BLOCKCHAIN] Ready with {len(NODES)} nodes.")


def append_event_block(event: dict) -> dict:
    with _lock:
        if not _ledgers:
            init_ledgers()
        source = _ledgers[NODES[0]]
        last = source[-1]
        block = {
            "index": last["index"] + 1,
            "timestamp": _utc_now_iso(),
            "event": event,
            "prev_hash": last["hash"],
        }
        block["hash"] = _block_hash(
            block["index"], block["timestamp"], block["prev_hash"], block["event"]
        )
        for node_id in NODES:
            _ledgers[node_id].append(dict(block))
            _save_node(node_id)
        return block


def get_chain(node_id: str) -> list[dict]:
    with _lock:
        return list(_ledgers.get(node_id, []))


def get_recent_blocks(limit: int = 50) -> list[dict]:
    with _lock:
        chain = _ledgers.get(NODES[0], [])
        items = [b for b in chain if b.get("index", 0) > 0]
        return list(reversed(items[-limit:]))


def verify_chain(node_id: str) -> dict:
    with _lock:
        chain = _ledgers.get(node_id, [])
        if not chain:
            return {"node_id": node_id, "valid": False, "error": "empty chain"}
        if chain[0].get("index") != 0:
            return {"node_id": node_id, "valid": False, "error": "missing genesis"}
        for i in range(1, len(chain)):
            prev = chain[i - 1]
            cur = chain[i]
            expected_hash = _block_hash(
                cur["index"], cur["timestamp"], cur["prev_hash"], cur["event"]
            )
            if cur.get("prev_hash") != prev.get("hash"):
                return {
                    "node_id": node_id,
                    "valid": False,
                    "error": f"broken link at index {cur.get('index')}",
                }
            if cur.get("hash") != expected_hash:
                return {
                    "node_id": node_id,
                    "valid": False,
                    "error": f"tampered block at index {cur.get('index')}",
                }
        return {
            "node_id": node_id,
            "valid": True,
            "height": len(chain) - 1,
            "tip_hash": chain[-1]["hash"],
        }


def verify_all() -> dict:
    with _lock:
        results = [verify_chain(node_id) for node_id in NODES]
    return {
        "all_valid": all(r.get("valid") for r in results),
        "nodes": results,
    }


def status() -> dict:
    with _lock:
        if not _ledgers:
            init_ledgers()
        tips = {}
        heights = {}
        for node_id in NODES:
            chain = _ledgers[node_id]
            tips[node_id] = chain[-1]["hash"]
            heights[node_id] = len(chain) - 1
        tip_values = list(tips.values())
        consensus = len(set(tip_values)) == 1
    return {
        "nodes": NODES,
        "heights": heights,
        "tips": tips,
        "consensus": consensus,
        "network_height": max(heights.values()) if heights else 0,
    }
