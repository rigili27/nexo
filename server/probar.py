"""Cliente de prueba: se empareja con el agente y ejecuta algunas acciones.

Uso:  python probar.py [host] [--port 8765] [--todo]
Sin --todo solo lee el estado (no cambia nada en la PC).
Con --todo además mueve el mouse, abre el navegador y pausa/reanuda la música.
"""
import argparse
import asyncio
import json
import urllib.request

import websockets


def post(base: str, path: str, body: dict) -> dict:
    req = urllib.request.Request(base + path, json.dumps(body).encode(),
                                 {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=5) as res:
        return json.loads(res.read())


async def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("host", nargs="?", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--todo", action="store_true")
    args = ap.parse_args()
    base = f"http://{args.host}:{args.port}"

    with urllib.request.urlopen(base + "/health", timeout=5) as res:
        print("health:", json.loads(res.read()))
    post(base, "/pair/request", {"device": "probar.py"})
    pin = input("PIN que aparece en la PC: ")
    token = post(base, "/pair", {"pin": pin, "device": "probar.py"})["token"]
    print("emparejado ✔")

    async with websockets.connect(f"ws://{args.host}:{args.port}/ws?token={token}") as ws:
        n = 0

        async def call(module, action, **params):
            nonlocal n
            n += 1
            await ws.send(json.dumps({"id": n, "module": module, "action": action, "params": params}))
            while True:
                msg = json.loads(await ws.recv())
                if msg.get("type") == "result" and msg.get("id") == n:
                    print(f"{module}.{action}{params or ''} ->", msg.get("data") if msg["ok"] else "ERROR " + msg["error"])
                    return msg

        state = await call("system", "get_state")
        await call("launcher", "list")
        vol = state["data"]["volume"]
        if vol is not None:
            await call("system", "set_volume", level=vol)  # mismo valor: no cambia nada
        if args.todo:
            await call("input", "move", dx=40, dy=0)
            await call("input", "move", dx=-40, dy=0)
            await call("system", "media", command="play_pause")
            await asyncio.sleep(1)
            await call("system", "media", command="play_pause")
            await call("launcher", "run", id="browser")


if __name__ == "__main__":
    asyncio.run(main())
