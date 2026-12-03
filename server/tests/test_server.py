"""Prueba el protocolo completo (emparejamiento + WebSocket) con una plataforma falsa."""
import importlib
from unittest import mock

import pytest
from fastapi.testclient import TestClient

from nexo_server.platforms.base import Platform


class FakePlatform(Platform):
    name = "fake"

    def __init__(self):
        self.volume, self.muted, self.calls = 50, False, []

    def get_volume(self):
        return self.volume

    def set_volume(self, level):
        self.volume = level

    def get_muted(self):
        return self.muted

    def set_muted(self, muted):
        self.muted = muted

    def media(self, command):
        self.calls.append(("media", command))

    def power(self, action):
        self.calls.append(("power", action))

    def open_target(self, target):
        self.calls.append(("open", target))

    def run_command(self, command):
        self.calls.append(("run", command))


@pytest.fixture
def server(monkeypatch):
    fake = FakePlatform()
    with mock.patch("nexo_server.platforms.get_platform", return_value=fake), \
         mock.patch("nexo_server.main.notify_pin"):
        import nexo_server.main as main

        main = importlib.reload(main)  # recrea auth/modules con la config aislada
        main.notify_pin = mock.MagicMock()
        main._last_pin_request = 0.0
        yield main, fake


def pair(client, main):
    assert client.post("/pair/request", json={"device": "test"}).status_code == 200
    pin = main.notify_pin.call_args.args[0]
    assert client.post("/pair", json={"pin": "000000" if pin != "000000" else "111111"}).status_code == 401
    res = client.post("/pair", json={"pin": pin, "device": "test"})
    assert res.status_code == 200
    return res.json()["token"]


def test_health(server):
    main, _ = server
    with TestClient(main.app) as client:
        body = client.get("/health").json()
    assert body["app"] == "nexo" and body["os"] in ("linux", "windows")


def test_ws_rejects_bad_token(server):
    main, _ = server
    with TestClient(main.app) as client, client.websocket_connect("/ws?token=nope") as ws:
        with pytest.raises(Exception):
            ws.receive_text()


def test_full_flow(server):
    main, fake = server
    with TestClient(main.app) as client:
        token = pair(client, main)
        with client.websocket_connect(f"/ws?token={token}") as ws:
            hello = ws.receive_json()
            assert hello["type"] == "hello"
            assert "set_volume" in hello["data"]["modules"]["system"]

            def call(module, action, params=None, rid=1):
                ws.send_json({"id": rid, "module": module, "action": action, "params": params or {}})
                while True:
                    msg = ws.receive_json()
                    if msg["type"] == "result" and msg["id"] == rid:
                        return msg

            assert call("system", "set_volume", {"level": 80})["data"]["volume"] == 80
            assert call("system", "volume_step", {"delta": 50})["data"]["volume"] == 100
            assert call("system", "toggle_mute")["data"]["muted"] is True
            call("system", "media", {"command": "next"})
            call("system", "power", {"action": "lock"})
            assert ("media", "next") in fake.calls and ("power", "lock") in fake.calls

            buttons = call("launcher", "list")["data"]["buttons"]
            assert any(b["id"] == "browser" for b in buttons)
            assert call("launcher", "run", {"id": "browser"})["ok"]
            assert ("open", "https://www.google.com") in fake.calls

            bad = call("launcher", "run", {"id": "no-existe"})
            assert bad["ok"] is False
            assert call("nada", "x")["ok"] is False
            assert call("system", "set_volume", {"wrong": 1})["ok"] is False


def test_launcher_filters_by_os(isolated_config):
    from nexo_server.modules import launcher

    isolated_config.mkdir(parents=True, exist_ok=True)
    (isolated_config / "config.yaml").write_text(
        "buttons:\n"
        "  - {id: a, name: Solo Windows, command: {windows: calc}}\n"
        "  - {id: b, name: Ambos, open: https://x.com}\n"
        "  - {id: c, name: Solo Linux, command: {linux: ls}}\n", "utf-8")
    with mock.patch.object(launcher, "OS_NAME", "linux"):
        ids = [b["id"] for b in launcher.LauncherModule(None)._buttons()]
    assert ids == ["b", "c"]
    with mock.patch.object(launcher, "OS_NAME", "windows"):
        ids = [b["id"] for b in launcher.LauncherModule(None)._buttons()]
    assert ids == ["a", "b"]


def test_pin_locks_after_too_many_attempts(isolated_config):
    from nexo_server.auth import MAX_PIN_ATTEMPTS, AuthStore

    isolated_config.mkdir(parents=True, exist_ok=True)
    store = AuthStore(isolated_config / "tokens.json")
    pin = store.new_pin()
    wrong = "000000" if pin != "000000" else "111111"
    for _ in range(MAX_PIN_ATTEMPTS):
        assert store.pair(wrong, "x") is None
    assert store.pair(pin, "x") is None  # el PIN quedó invalidado
