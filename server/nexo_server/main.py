"""Agente Nexo: servidor FastAPI que recibe órdenes de la app por WebSocket."""
import asyncio
import ipaddress
import json
import logging
import shutil
import socket
import subprocess
import threading
import time
import uuid
from contextlib import asynccontextmanager

import psutil
from fastapi import FastAPI, HTTPException, WebSocket, WebSocketDisconnect
from pydantic import BaseModel, Field
from zeroconf import IPVersion, ServiceInfo
from zeroconf.asyncio import AsyncZeroconf

from . import __version__
from .auth import PIN_TTL_SECONDS, AuthStore
from .modules import ActionError, load_modules
from .paths import IS_WINDOWS, OS_NAME, config_dir
from .platforms import get_platform

log = logging.getLogger("nexo")

SERVICE_TYPE = "_nexo._tcp.local."
STATE_INTERVAL = 2.0
VIRTUAL_IFACES = ("lo", "docker", "br-", "veth", "virbr", "vmnet", "vboxnet", "tailscale", "zt")


class Settings:
    port = 8765
    name = socket.gethostname()


settings = Settings()


def machine_id() -> str:
    path = config_dir() / "machine_id"
    if not path.exists():
        path.write_text(uuid.uuid4().hex, "utf-8")
    return path.read_text("utf-8").strip()


def lan_addresses() -> list[str]:
    """IPv4 de las interfaces físicas (ignora Docker, VPNs, loopback)."""
    ips = []
    for iface, addrs in psutil.net_if_addrs().items():
        if iface.lower().startswith(VIRTUAL_IFACES):
            continue
        for addr in addrs:
            if addr.family == socket.AF_INET:
                ip = ipaddress.ip_address(addr.address)
                if ip.is_private and not ip.is_loopback and not ip.is_link_local:
                    ips.append(addr.address)
    return ips


def notify_pin(pin: str) -> None:
    """Muestra el PIN en la consola y como notificación de escritorio."""
    banner = f"\n  ==========  PIN de emparejamiento: {pin}  (vale {PIN_TTL_SECONDS}s)  ==========\n"
    log.info(banner)
    text = f"Ingresá este PIN en el teléfono: {pin}"
    try:
        if IS_WINDOWS:
            import ctypes

            flags = 0x40 | 0x10000 | 0x40000  # ICONINFORMATION | SETFOREGROUND | TOPMOST
            threading.Thread(
                target=ctypes.windll.user32.MessageBoxW, args=(0, text, "Nexo", flags), daemon=True
            ).start()
        elif shutil.which("notify-send"):
            subprocess.Popen(["notify-send", "-u", "critical", "-a", "Nexo", "Nexo", text])
    except Exception as exc:
        log.warning("No pude mostrar la notificación: %s", exc)


# ------------------------------------------------------------------ estado global
auth = AuthStore(config_dir() / "tokens.json")
platform = get_platform()
modules = load_modules(platform)
_last_pin_request = 0.0


@asynccontextmanager
async def lifespan(app: FastAPI):
    zc = AsyncZeroconf(ip_version=IPVersion.V4Only)
    ips = lan_addresses()
    info = ServiceInfo(
        SERVICE_TYPE,
        f"{settings.name}.{SERVICE_TYPE}",
        addresses=[socket.inet_aton(ip) for ip in ips],
        port=settings.port,
        properties={"id": machine_id(), "os": OS_NAME, "version": __version__, "name": settings.name},
        server=f"{socket.gethostname()}.local.",
    )
    try:
        await zc.async_register_service(info, allow_name_change=True)
        log.info("Anunciado por mDNS como '%s' en %s:%d", settings.name, ", ".join(ips), settings.port)
    except Exception as exc:
        log.warning("mDNS no disponible (%s); la app puede conectarse ingresando la IP", exc)
    yield
    try:
        await zc.async_unregister_service(info)
    finally:
        await zc.async_close()


app = FastAPI(title="Nexo", version=__version__, lifespan=lifespan)


# ------------------------------------------------------------------ REST
class PairRequest(BaseModel):
    device: str = Field(default="teléfono", max_length=64)


class PairConfirm(BaseModel):
    pin: str = Field(min_length=6, max_length=6)
    device: str = Field(default="teléfono", max_length=64)


@app.get("/health")
def health():
    return {"app": "nexo", "id": machine_id(), "name": settings.name, "os": OS_NAME,
            "version": __version__}


@app.post("/pair/request")
def pair_request(req: PairRequest):
    global _last_pin_request
    if time.time() - _last_pin_request < 3:
        raise HTTPException(429, "Esperá unos segundos antes de pedir otro PIN")
    _last_pin_request = time.time()
    log.info("'%s' pidió emparejarse", req.device)
    notify_pin(auth.new_pin())
    return {"expires_in": PIN_TTL_SECONDS}


@app.post("/pair")
def pair(req: PairConfirm):
    token = auth.pair(req.pin, req.device)
    if token is None:
        raise HTTPException(401, "PIN incorrecto o vencido")
    log.info("Dispositivo emparejado: %s", req.device)
    return {"token": token, "id": machine_id(), "name": settings.name, "os": OS_NAME}


# ------------------------------------------------------------------ WebSocket
async def dispatch(msg: dict):
    module = modules.get(msg.get("module", ""))
    if module is None:
        raise ActionError(f"módulo desconocido: {msg.get('module')}")
    params = msg.get("params") or {}
    if not isinstance(params, dict):
        raise ActionError("params debe ser un objeto")
    return await module.handle(str(msg.get("action", "")), params)


@app.websocket("/ws")
async def ws_endpoint(ws: WebSocket):
    await ws.accept()
    if not auth.is_valid(ws.query_params.get("token")):
        await ws.close(code=4401, reason="no autorizado")
        return

    send_lock = asyncio.Lock()

    async def send(payload: dict):
        async with send_lock:
            await ws.send_text(json.dumps(payload, ensure_ascii=False))

    async def push_state():
        while True:
            state = {}
            for name, module in modules.items():
                try:
                    data = await module.state()
                except Exception as exc:
                    log.debug("estado de %s falló: %s", name, exc)
                    continue
                if data:
                    state[name] = data
            await send({"type": "state", "data": state})
            await asyncio.sleep(STATE_INTERVAL)

    await send({"type": "hello", "data": {
        "id": machine_id(), "name": settings.name, "os": OS_NAME, "version": __version__,
        "modules": {n: m.actions for n, m in modules.items()},
    }})
    pusher = asyncio.create_task(push_state())
    client = f"{ws.client.host}" if ws.client else "?"
    log.info("App conectada desde %s", client)
    try:
        while True:
            raw = await ws.receive_text()
            try:
                msg = json.loads(raw)
            except ValueError:
                continue
            req_id = msg.get("id")
            try:
                data = await dispatch(msg)
                reply = {"type": "result", "id": req_id, "ok": True, "data": data}
            except ActionError as exc:
                reply = {"type": "result", "id": req_id, "ok": False, "error": str(exc)}
            except TypeError as exc:  # parámetros mal formados
                reply = {"type": "result", "id": req_id, "ok": False, "error": f"parámetros inválidos: {exc}"}
            except Exception as exc:
                log.exception("Error ejecutando %s.%s", msg.get("module"), msg.get("action"))
                reply = {"type": "result", "id": req_id, "ok": False, "error": str(exc)}
            if req_id is not None:  # sin id = "dispará y olvidate" (p.ej. mover el mouse)
                await send(reply)
    except WebSocketDisconnect:
        pass
    finally:
        pusher.cancel()
        log.info("App desconectada (%s)", client)
