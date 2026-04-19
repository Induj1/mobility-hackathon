import asyncio
import dotenv; dotenv.load_dotenv()
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from crypto import load_or_generate_keys
from pqcrypto_layer import load_or_generate_pq_keys, PQ_ALGORITHM
from packages import init_packages
from blockchain import init_ledgers
from ws_manager import manager, set_loop
from routes.updates import router as updates_router
from routes.updates_alias import router as updates_alias_router
from routes.attack import router as attack_router
from routes.dashboard import router as dashboard_router
from routes.demo import router as demo_router
from routes.legitimate import router as corporate_router
from routes.vehicle import router as vehicle_router
from routes.blockchain import router as blockchain_router
from routes.crypto_status import router as crypto_router
from routes.avatar import router as avatar_router
from routes.vehicles import router as vehicles_router
from routes.nfc import router as nfc_router

app = FastAPI(title="Secure OTA Update Server")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

private_key, public_key_hex = load_or_generate_keys()
pq_private_hex, pq_public_hex = load_or_generate_pq_keys()
init_packages(private_key, pq_private_hex, pq_public_hex)
init_ledgers()

app.mount("/static", StaticFiles(directory="static"), name="static")

app.include_router(updates_router)
app.include_router(updates_alias_router)
app.include_router(attack_router)
app.include_router(dashboard_router)
app.include_router(demo_router)
app.include_router(corporate_router)
app.include_router(vehicle_router)
app.include_router(blockchain_router)
app.include_router(crypto_router)
app.include_router(avatar_router)
app.include_router(vehicles_router)
app.include_router(nfc_router)

@app.on_event("startup")
async def startup():
    set_loop(asyncio.get_event_loop())
    print("[SERVER] WebSocket push ready.")

@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    await manager.connect(websocket)
    try:
        while True:
            await websocket.receive_text()  # keep-alive ping from client
    except WebSocketDisconnect:
        manager.disconnect(websocket)

@app.get("/")
def root():
    return {
        "status": "OTA Update Server running",
        "public_key_hex": public_key_hex,
        "pq_public_key": pq_public_hex,
        "pq_algorithm": PQ_ALGORITHM,
        "connected_tablets": len(manager.active),
        "note": "Open /dashboard for live security monitor.",
    }

@app.get("/health")
def health():
    return {"status": "ok", "connected_tablets": len(manager.active)}
