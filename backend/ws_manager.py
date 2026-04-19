from fastapi import WebSocket
import asyncio

_loop: asyncio.AbstractEventLoop = None

def set_loop(loop: asyncio.AbstractEventLoop):
    global _loop
    _loop = loop

class ConnectionManager:
    def __init__(self):
        self.active: list[WebSocket] = []

    async def connect(self, ws: WebSocket):
        await ws.accept()
        self.active.append(ws)
        print(f"[WS] Tablet connected. Active connections: {len(self.active)}")

    def disconnect(self, ws: WebSocket):
        if ws in self.active:
            self.active.remove(ws)
        print(f"[WS] Tablet disconnected. Active connections: {len(self.active)}")

    async def broadcast(self, message: dict):
        dead = []
        for ws in self.active:
            try:
                await ws.send_json(message)
            except Exception:
                dead.append(ws)
        for ws in dead:
            self.disconnect(ws)

    def broadcast_sync(self, message: dict):
        """Call from non-async context (e.g. background thread)."""
        if _loop and self.active:
            asyncio.run_coroutine_threadsafe(self.broadcast(message), _loop)

manager = ConnectionManager()
