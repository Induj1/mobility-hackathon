import threading

_lock = threading.Lock()
_pending: dict | None = None


def set_pending(payload: dict):
    global _pending
    with _lock:
        _pending = payload


def get_pending() -> dict | None:
    with _lock:
        return _pending


def clear_pending():
    global _pending
    with _lock:
        _pending = None


def has_pending() -> bool:
    with _lock:
        return _pending is not None
